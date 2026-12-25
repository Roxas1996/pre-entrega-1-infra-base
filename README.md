# Pulso: infraestructura base e ingesta en tiempo real

Infraestructura como código con Terraform, desplegada en LocalStack. No requiere cuenta de AWS.

- **Pre-entrega 1:** VPC, IAM y backend remoto.
- **Pre-entrega 2:** ingesta en tiempo real con Kinesis Data Streams y Firehose hacia S3.

## Requisitos

- Docker Desktop con al menos 8 GB de RAM
- Terraform 1.5 o superior
- AWS CLI v2
- Python 3.10 o superior, `pip install terraform-local` y `pip install -r requirements.txt`
- Cuenta gratuita de LocalStack (plan Hobby)

Los comandos son para PowerShell.

## Estructura

```
environments/dev/    Llama a los módulos y configura el backend
modules/network/     VPC, subredes privadas, rutas y S3 Gateway Endpoint
modules/identity/    Roles y políticas IAM
modules/data_lake/   Bucket S3 del data lake
modules/kinesis/     Kinesis Data Stream, Firehose, permisos y alarmas
scripts/producer.py  Productor simulado en Python (boto3)
docker-compose.yml   LocalStack, PostgreSQL y Flink
PLAN_OUTPUT.md       Evidencia del despliegue de la Pre-entrega 1
```

## Convención de nombres

Los recursos usan el formato `pulso-<entorno>-<recurso>`. El prefijo se define en `environments/dev/main.tf` y se entrega a los módulos.

Ejemplos: `pulso-dev-vpc`, `pulso-dev-s3-endpoint`, `pulso-dev-processing-role`, `pulso-dev-ingesta-stream`, `pulso-dev-ingesta-firehose`.

Excepciones: el backend usa `tf-state-dev` y `tf-lock-dev`; el bucket de datos es `pulso-lakehouse-dev` y se define en `terraform.tfvars`.

## Por qué esta separación

- Los módulos separan responsabilidades: red (`network`), permisos (`identity`), almacenamiento (`data_lake`) e ingesta (`kinesis`).
- El bucket está en su propio módulo para que la ingesta se pueda cambiar sin tocar los datos.
- Cada entorno tiene sus valores y su state, y reutiliza los mismos módulos.
- Un único `main.tf` sería más difícil de revisar, mantener y repetir en `prod`.
- Se usa `providers.tf`, nombre habitual en Terraform, dentro de `environments/dev` porque desde ahí se ejecuta el entorno.

## 1. Levantar el entorno

Guardar token (nunca subir el token al repositorio) y abrir una terminal nueva:

```powershell
setx LOCALSTACK_AUTH_TOKEN "tu-token"
```

```powershell
docker compose up -d
curl.exe http://localhost:4566/_localstack/health
```

El puerto 4566 debe estar libre.

## 2. Crear el backend

```powershell
$env:AWS_ACCESS_KEY_ID="test"; $env:AWS_SECRET_ACCESS_KEY="test"; $env:AWS_DEFAULT_REGION="us-east-1"
aws --endpoint-url=http://localhost:4566 s3 mb s3://tf-state-dev
aws --endpoint-url=http://localhost:4566 s3api put-bucket-encryption --bucket tf-state-dev --server-side-encryption-configuration "Rules=[{ApplyServerSideEncryptionByDefault={SSEAlgorithm=AES256}}]"
aws --endpoint-url=http://localhost:4566 s3api put-bucket-versioning --bucket tf-state-dev --versioning-configuration Status=Enabled
aws --endpoint-url=http://localhost:4566 s3api put-public-access-block --bucket tf-state-dev --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
aws --endpoint-url=http://localhost:4566 dynamodb create-table --table-name tf-lock-dev --attribute-definitions "AttributeName=LockID,AttributeType=S" --key-schema "AttributeName=LockID,KeyType=HASH" --billing-mode PAY_PER_REQUEST
```

## 3. Desplegar

```powershell
cd environments\dev
tflocal init
tflocal validate
tflocal plan "-out=dev.tfplan"
tflocal apply dev.tfplan
```

Resultado esperado en un entorno vacío: 23 recursos creados.

## Recursos que se crean

| Módulo | Recursos |
|---|---|
| network | 1 VPC, 2 subredes privadas (us-east-1a y us-east-1b), 1 tabla de rutas, 2 asociaciones, 1 S3 Gateway Endpoint |
| identity | Rol de procesamiento y su política, rol de auditoría y su política |
| data_lake | Bucket `pulso-lakehouse-dev` con versionado, cifrado y bloqueo de acceso público |
| kinesis | 1 stream, 1 delivery stream de Firehose, rol y política de Firehose, log group, log stream y 2 alarmas |

Outputs: `vpc_id`, `private_subnet_ids`, `private_route_table_id`, `s3_endpoint_id`, `processing_role_arn`, `audit_role_arn`, `kinesis_stream_name`, `firehose_name`.

## Verificar

Volver a la raíz del proyecto (`cd ..\..`).

```powershell
aws --endpoint-url=http://localhost:4566 ec2 describe-vpc-endpoints --filters "Name=vpc-endpoint-state,Values=available"
```

```powershell
aws --endpoint-url=http://localhost:4566 cloudwatch describe-alarms --query "MetricAlarms[].[AlarmName,StateValue]" --output table
```

## Ingesta en tiempo real

### Flujo de datos

```
producer.py  -->  Kinesis Data Stream  -->  Firehose  -->  S3 (ingesta/)
                  2 shards, KMS             5 MB o 60 s
```

- **Shards:** se necesitan 2 MB/s de entrada y cada shard admite 1 MB/s (o 1.000 registros por segundo), por lo que se usan 2 en modo `PROVISIONED`.
- **Firehose:** entrega al juntar 5 MB o al pasar 60 segundos, lo que ocurra primero. Los registros con error van a `errores/`.
- **PartitionKey:** cada registro usa un UUID. Una clave fija enviaría todo a un solo shard (Hot Shard). Usar `user_id` mantendría el orden por usuario, con riesgo de saturar un shard si un usuario es muy activo.
- **Alarmas:** `ReadProvisionedThroughputExceeded` y `WriteProvisionedThroughputExceeded`. LocalStack no genera todas las métricas de Kinesis, por lo que la distribución se mide desde el productor.

### Enviar un evento de prueba

```powershell
aws --endpoint-url=http://localhost:4566 kinesis put-record --stream-name pulso-dev-ingesta-stream --partition-key user-1 --data "evento-de-prueba" --cli-binary-format raw-in-base64-out
```

### Enviar 100 eventos con Python

```powershell
python scripts\producer.py
```

Resultado obtenido (100 enviados, 0 fallidos):

| ShardId | Registros |
|---|---|
| shardId-000000000000 | 50 |
| shardId-000000000001 | 50 |

### Comprobar los archivos en S3

Esperar al menos 60 segundos:

```powershell
aws --endpoint-url=http://localhost:4566 s3 ls s3://pulso-lakehouse-dev/ingesta/ --recursive
```

Resultado obtenido:

```
2026-12-25 20:33:24       7431 ingesta/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/2026/12/25/23/pulso-dev-ingesta-firehose-2026-12-25-23-33-24-baf25381-d081-4dd2-8f15-d2c1c13f85f2
2026-12-25 20:33:24       7413 ingesta/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/2026/12/25/23/pulso-dev-ingesta-firehose-2026-12-25-23-33-24-befa188c-2cfd-4bfd-84a5-cda24bb89345
```

**Limitación de LocalStack:** la versión usada no reemplaza las expresiones `!{timestamp:...}` del prefijo; las deja como texto y agrega detrás la fecha (`2026/12/25/23/`). En AWS la ruta sería `ingesta/year=2026/month=12/day=25/`.

## Decisiones de seguridad

- Las subredes no tienen Internet Gateway, NAT ni IP pública.
- El rol de procesamiento solo permite `s3:ListBucket`, `s3:GetObject` y `s3:PutObject` sobre el prefijo `streaming/`.
- El S3 Endpoint solo permite esas acciones sobre el bucket de datos. Usa `Principal: "*"` porque AWS lo exige; el acceso lo limitan los roles IAM.
- El rol de auditoría es de solo lectura. Las acciones `ec2:Describe*` listadas usan `Resource: "*"` porque no admiten un recurso específico.
- El rol de Firehose solo lee el stream de ingesta, escribe en `ingesta/` y `errores/`, y escribe sus propios logs.
- El stream está cifrado con KMS usando la llave administrada por AWS (`alias/aws/kinesis`).
- El bucket del state y el del data lake tienen cifrado, versionado y bloqueo de acceso público.

## Reutilizar para otro entorno

Copiar `environments/dev` a `environments/prod` y cambiar los valores de `terraform.tfvars` y `backend.tf`. Los módulos no cambian.

## Limpieza

```powershell
cd environments\dev
tflocal destroy
cd ..\..
docker compose down
```

En `dev`, el bucket del data lake se elimina junto con sus archivos (`force_destroy`).

## Notas

- LocalStack Hobby no persiste datos: al reiniciarlo, repetir el paso 2 y usar `tflocal init -reconfigure`.
- LocalStack no exige los permisos IAM por defecto, así que las políticas no se comprueban al ejecutar.
- En un segundo `plan`, el S3 Endpoint puede aparecer con un cambio: LocalStack devuelve la política sin `Version`.
- `dynamodb_table` está marcado como obsoleto en Terraform; se usa porque la actividad pide locking con DynamoDB.
- `tflocal` muestra un aviso de obsolescencia; sigue funcionando.
