"""Conexión a MySQL y utilidades de acceso. Toda la lógica de negocio vive en la BD (SQL)."""
import os
from contextlib import contextmanager

import mysql.connector

CONFIG = dict(
    host=os.getenv("DB_HOST", "db"),          # nombre del servicio en docker-compose
    port=int(os.getenv("DB_PORT", "3306")),
    user=os.getenv("DB_USER", "torneos_user"),
    password=os.getenv("DB_PASSWORD", "torneos_pass"),
    database=os.getenv("DB_NAME", "torneos_db"),
)


@contextmanager
def get_conn():
    conn = mysql.connector.connect(**CONFIG)
    try:
        yield conn
    finally:
        conn.close()


def fetch_all(sql: str, params: tuple = ()):
    with get_conn() as conn:
        cur = conn.cursor(dictionary=True)
        cur.execute(sql, params)
        rows = cur.fetchall()
        cur.close()
        return rows


def fetch_one(sql: str, params: tuple = ()):
    rows = fetch_all(sql, params)
    return rows[0] if rows else None


def execute(sql: str, params: tuple = ()) -> int:
    """INSERT/UPDATE/DELETE simples. Devuelve el último id insertado."""
    with get_conn() as conn:
        cur = conn.cursor()
        cur.execute(sql, params)
        conn.commit()
        last_id = cur.lastrowid
        cur.close()
        return last_id


def call_proc(name: str, args: list):
    """Llama un procedimiento almacenado. Para parámetros OUT pasa None; devuelve la lista de args."""
    with get_conn() as conn:
        cur = conn.cursor()
        try:
            result = cur.callproc(name, args)
            conn.commit()
        finally:
            cur.close()
        return result