from typing import List, Literal, Optional

from pydantic import BaseModel, Field

USERNAME_RE = r"^[A-Za-z0-9_.-]{3,30}$"
EMAIL_RE = r"^[^@\s]+@[^@\s]+\.[^@\s]+$"


class RegistroIn(BaseModel):
    nombre: str = Field(min_length=2, max_length=80)
    username: str = Field(pattern=USERNAME_RE, description="3-30 caracteres: letras, números, . _ -")
    email: str = Field(pattern=EMAIL_RE)
    password: str = Field(min_length=6, max_length=100)


class LoginIn(BaseModel):
    identificador: str = Field(description="Correo o nombre de usuario")
    password: str


class UsuarioUpdate(BaseModel):
    nombre: Optional[str] = Field(default=None, min_length=2, max_length=80)
    email: Optional[str] = Field(default=None, pattern=EMAIL_RE)
    password: Optional[str] = Field(default=None, min_length=6, max_length=100)


class TorneoIn(BaseModel):
    nombre: str = Field(min_length=3, max_length=100, examples=["Copa Interclases"])
    deporte: str = Field(min_length=2, max_length=60, examples=["Baloncesto"])
    modalidad: Literal["INDIVIDUAL", "EQUIPO"]
    max_participantes: Literal[8, 16, 32]
    max_integrantes: int = Field(default=1, ge=1, le=15,
                                 description="Máximo de integrantes por equipo (se ignora en INDIVIDUAL)")
    puntos_victoria: int = Field(default=3, ge=0)
    puntos_empate: int = Field(default=1, ge=0)
    criterio_desempate: Literal["SORTEO", "PUNTOS_ACUMULADOS", "SEMILLA"] = "SORTEO"


class TorneoUpdate(BaseModel):
    nombre: str = Field(min_length=3, max_length=100)


class UnirseIn(BaseModel):
    nombre_equipo: Optional[str] = Field(default=None, max_length=80,
                                         description="Obligatorio solo en torneos por equipos")
    integrantes: List[str] = Field(default_factory=list,
                                   description="Usuarios o correos de los integrantes (sin contarte a ti)")


class EquipoUpdate(BaseModel):
    nombre: str = Field(min_length=2, max_length=80)


class MiembroIn(BaseModel):
    identificador: Optional[str] = Field(default=None,
                                         description="Usuario o correo a agregar. Vacío = unirme yo mismo")


class ResultadoIn(BaseModel):
    puntos1: int = Field(ge=0)
    puntos2: int = Field(ge=0)