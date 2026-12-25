"""Productor simulado: envia eventos a Kinesis y cuenta cuantos caen en cada shard."""

import json
import os
import random
import uuid
from collections import Counter
from datetime import datetime, timezone

import boto3

ENDPOINT = os.getenv("AWS_ENDPOINT_URL", "http://localhost:4566")
STREAM = os.getenv("KINESIS_STREAM_NAME", "pulso-dev-ingesta-stream")
TOTAL = 100


def crear_cliente():
    """Unico lugar donde se configura la conexion con LocalStack."""
    return boto3.client(
        "kinesis",
        endpoint_url=ENDPOINT,
        region_name="us-east-1",
        aws_access_key_id="test",
        aws_secret_access_key="test",
    )


def crear_evento():
    """Simula lo que hizo un usuario en una tienda."""
    return {
        "event_id": str(uuid.uuid4()),
        "user_id": f"user-{random.randint(1, 500)}",
        "event_type": random.choice(["view", "click", "purchase"]),
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


def crear_registro(evento):
    """Formato que espera Kinesis. El salto de linea separa los eventos en S3."""
    return {
        "Data": (json.dumps(evento) + "\n").encode("utf-8"),
        "PartitionKey": evento["event_id"],
    }


def main():
    kinesis = crear_cliente()
    registros = [crear_registro(crear_evento()) for _ in range(TOTAL)]

    respuesta = kinesis.put_records(StreamName=STREAM, Records=registros)

    conteo = Counter(r["ShardId"] for r in respuesta["Records"] if "ShardId" in r)

    print(f"Stream: {STREAM}")
    print(f"Enviados: {TOTAL}  |  Fallidos: {respuesta['FailedRecordCount']}\n")
    print("| ShardId | Registros |")
    print("|---|---|")
    for shard_id, cantidad in sorted(conteo.items()):
        print(f"| {shard_id} | {cantidad} |")


if __name__ == "__main__":
    main()