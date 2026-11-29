import os
from decimal import Decimal
from datetime import date, datetime
import psycopg
from psycopg.rows import dict_row
from dotenv import load_dotenv

load_dotenv()

DATABASES = { "catalogo": os.getenv("DB_CATALOGO_URL"),
             "compras": os.getenv("DB_COMPRAS_URL"),
             "inventarios": os.getenv("DB_INVENTARIOS_URL"),
             "ventas": os.getenv("DB_VENTAS_URL"),
             "identidad": os.getenv("DB_IDENTIDAD_URL"),
             "reportes": os.getenv("DB_REPORTES_URL"),
             }

def _serialize_row(row: dict) -> dict:
    clean = {}
    for k, v in row.items():
        if isinstance(v, Decimal):
            clean [k] = float(v)
        elif isinstance(v, (date, datetime)):
            clean[k] = v.isoformat()
        else:
            clean[k] = v
    return clean

def query_db(service: str, sql: str, params: tuple = None, fetch_one: bool = False):
    conn_str = DATABASES.get(service)
    if not conn_str:
        raise ValueError(f"Microservicio no configurado: {service}")

    is_write = sql.strip().upper().startswith(("INSERT", "UPDATE", "DELETE"))

    with psycopg.connect(conn_str, row_factory=dict_row) as conn:
        with conn.cursor() as cur:
            cur.execute(sql, params or ())
            if cur.description is None:
                conn.commit()
                return {"affected_rows": cur.rowcount}
            if fetch_one:
                row = cur.fetchone()
                if is_write:
                    conn.commit()
                return _serialize_row(row) if row else None
            rows = cur.fetchall()
            if is_write:
                conn.commit()
            return [_serialize_row(r) for r in rows]