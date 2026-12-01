from typing import Literal, Optional

from pydantic import BaseModel, Field


class RegistroIn(BaseModel):
    nombre: str = Field(min_length=2, max_length=80)
    email: str = Field(pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
    password: str = Field(min_length=6, max_length=100)


class LoginIn(BaseModel):
    email: str
    password: str


class TorneoIn(BaseModel):
    nombre: str = Field(min_length=3, max_length=100, examples=["Copa Interclases"])
    deporte: str = Field(min_length=2, max_length=60, examples=["Baloncesto"])
    modalidad: Literal["INDIVIDUAL", "EQUIPO"]
    max_participantes: Literal[8, 16, 32]
    puntos_victoria: int = Field(default=3, ge=0)
    puntos_empate: int = Field(default=1, ge=0)
    criterio_desempate: Literal["SORTEO", "PUNTOS_ACUMULADOS", "SEMILLA"] = "SORTEO"


class TorneoUpdate(BaseModel):
    nombre: str = Field(min_length=3, max_length=100)


class UnirseIn(BaseModel):
    nombre_equipo: Optional[str] = Field(default=None, max_length=80,
                                         description="Obligatorio solo en torneos por equipos")


class ResultadoIn(BaseModel):
    puntos1: int = Field(ge=0)
    puntos2: int = Field(ge=0)


class MiembroIn(BaseModel):
    email: str  