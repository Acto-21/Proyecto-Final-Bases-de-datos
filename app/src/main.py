from pathlib import Path

import mysql.connector
from fastapi import FastAPI
from fastapi.responses import FileResponse, JSONResponse

from src import routes_auth, routes_torneos
from src.database import fetch_one

app = FastAPI(
    title="Plataforma de Torneos Eliminatorios",
    version="2.0.0",
    description="Torneos parametrizables por deporte (individual o por equipos). "
                "Toda la lógica de negocio vive en MySQL (procedimientos, funciones, triggers y vistas). "
                "La interfaz web en / cubre todas las operaciones de esta API.",
)

app.include_router(routes_auth.router)
app.include_router(routes_auth.usuarios)
app.include_router(routes_torneos.router)

STATIC = Path(__file__).parent / "static"


@app.get("/", include_in_schema=False)
def home():
    return FileResponse(STATIC / "index.html", headers={"Cache-Control": "no-store"})


@app.get("/health", tags=["Sistema"], summary="Verifica la conexión API ↔ MySQL")
def health():
    return {"api": "ok", "db": fetch_one("SELECT 1 AS ok")["ok"] == 1}


@app.exception_handler(mysql.connector.Error)
async def mysql_error_handler(request, exc: mysql.connector.Error):
    errno = getattr(exc, "errno", None)
    msg = getattr(exc, "msg", str(exc))
    if errno == 1644:                 # SIGNAL SQLSTATE '45000' -> regla de negocio
        return JSONResponse(status_code=400, content={"detail": msg})
    if errno == 1062:                 # clave duplicada
        return JSONResponse(status_code=409, content={"detail": "El registro ya existe (dato duplicado)"})
    if errno in (1451, 1452):         # integridad referencial
        return JSONResponse(status_code=409, content={"detail": "Violación de integridad referencial"})
    if errno == 3819:                 # CHECK violado
        return JSONResponse(status_code=400, content={"detail": "Un dato no cumple las restricciones (CHECK)"})
    return JSONResponse(status_code=500, content={"detail": "Error de base de datos", "errno": errno})