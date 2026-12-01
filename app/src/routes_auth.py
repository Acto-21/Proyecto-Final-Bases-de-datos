from fastapi import APIRouter, Depends, HTTPException

from src.database import execute, fetch_one
from src.schemas import LoginIn, RegistroIn
from src.security import create_token, current_user_id, hash_password, verify_password

router = APIRouter(prefix="/auth", tags=["Autenticación"])


@router.post("/registro", status_code=201, summary="Registrar usuario")
def registro(body: RegistroIn):
    # Si el email ya existe, MySQL lanza error 1062 y main.py lo convierte en HTTP 409
    uid = execute(
        "INSERT INTO usuario(nombre, email, password_hash) VALUES (%s, %s, %s)",
        (body.nombre, body.email.lower(), hash_password(body.password)),
    )
    return {"id_usuario": uid, "mensaje": "Usuario registrado"}


@router.post("/login", summary="Iniciar sesión (devuelve el token JWT)")
def login(body: LoginIn):
    u = fetch_one("SELECT id_usuario, nombre, password_hash FROM usuario WHERE email=%s",
                  (body.email.lower(),))
    if not u or not verify_password(body.password, u["password_hash"]):
        raise HTTPException(status_code=401, detail="Credenciales inválidas")
    return {"access_token": create_token(u["id_usuario"]), "token_type": "bearer",
            "id_usuario": u["id_usuario"], "nombre": u["nombre"]}


@router.get("/me", summary="Datos del usuario autenticado")
def me(uid: int = Depends(current_user_id)):
    return fetch_one("SELECT id_usuario, nombre, email, fecha_registro FROM usuario WHERE id_usuario=%s",
                     (uid,))