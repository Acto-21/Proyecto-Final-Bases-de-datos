from typing import Optional

from fastapi import APIRouter, Depends, HTTPException

from src.database import execute, fetch_all, fetch_one
from src.schemas import LoginIn, RegistroIn, UsuarioUpdate
from src.security import create_token, current_user_id, hash_password, verify_password

router = APIRouter(prefix="/auth", tags=["Autenticación"])
usuarios = APIRouter(prefix="/usuarios", tags=["Usuarios"])


# ------------------------------------------------------------------ Autenticación
@router.post("/registro", status_code=201, summary="Registrar usuario (devuelve el token)")
def registro(body: RegistroIn):
    email = body.email.lower()
    username = body.username.lower()
    if fetch_one("SELECT 1 AS x FROM usuario WHERE email=%s", (email,)):
        raise HTTPException(409, "Ya existe una cuenta con ese correo")
    if fetch_one("SELECT 1 AS x FROM usuario WHERE username=%s", (username,)):
        raise HTTPException(409, "Ese nombre de usuario ya está en uso")
    uid = execute(
        "INSERT INTO usuario(nombre, username, email, password_hash) VALUES (%s, %s, %s, %s)",
        (body.nombre, username, email, hash_password(body.password)),
    )
    return {"id_usuario": uid, "nombre": body.nombre, "username": username,
            "access_token": create_token(uid), "token_type": "bearer"}


@router.post("/login", summary="Iniciar sesión con correo o usuario")
def login(body: LoginIn):
    ident = body.identificador.strip().lower()
    u = fetch_one("""SELECT id_usuario, nombre, username, password_hash
                       FROM usuario WHERE email=%s OR username=%s""", (ident, ident))
    if not u or not verify_password(body.password, u["password_hash"]):
        raise HTTPException(401, "Usuario o contraseña incorrectos")
    return {"access_token": create_token(u["id_usuario"]), "token_type": "bearer",
            "id_usuario": u["id_usuario"], "nombre": u["nombre"], "username": u["username"]}


@router.get("/me", summary="Datos del usuario autenticado")
def me(uid: int = Depends(current_user_id)):
    u = fetch_one("""SELECT id_usuario, nombre, username, email, fecha_registro
                       FROM usuario WHERE id_usuario=%s""", (uid,))
    if not u:
        raise HTTPException(401, "La cuenta ya no existe")
    return u


# ------------------------------------------------------------------ CRUD de usuarios
@usuarios.get("", summary="Listar / buscar usuarios")
def listar_usuarios(q: Optional[str] = None, uid: int = Depends(current_user_id)):
    if q:
        like = f"%{q}%"
        return fetch_all("""SELECT id_usuario, nombre, username, fecha_registro FROM usuario
                             WHERE nombre LIKE %s OR username LIKE %s
                             ORDER BY id_usuario LIMIT 200""", (like, like))
    return fetch_all("""SELECT id_usuario, nombre, username, fecha_registro
                          FROM usuario ORDER BY id_usuario LIMIT 200""")


@usuarios.put("/me", summary="Actualizar mi perfil (nombre, correo o contraseña)")
def actualizar_perfil(body: UsuarioUpdate, uid: int = Depends(current_user_id)):
    campos, vals = [], []
    if body.nombre:
        campos.append("nombre=%s")
        vals.append(body.nombre)
    if body.email:
        email = body.email.lower()
        if fetch_one("SELECT 1 AS x FROM usuario WHERE email=%s AND id_usuario<>%s", (email, uid)):
            raise HTTPException(409, "Ese correo ya está en uso")
        campos.append("email=%s")
        vals.append(email)
    if body.password:
        campos.append("password_hash=%s")
        vals.append(hash_password(body.password))
    if not campos:
        raise HTTPException(400, "No enviaste ningún dato para actualizar")
    execute(f"UPDATE usuario SET {', '.join(campos)} WHERE id_usuario=%s", tuple(vals + [uid]))
    return {"mensaje": "Perfil actualizado"}


@usuarios.delete("/me", summary="Eliminar mi cuenta (solo si no tengo torneos ni participaciones)")
def eliminar_cuenta(uid: int = Depends(current_user_id)):
    r = fetch_one("""SELECT
        (SELECT COUNT(*) FROM torneo         WHERE id_creador=%s) +
        (SELECT COUNT(*) FROM participante   WHERE id_usuario=%s) +
        (SELECT COUNT(*) FROM equipo_miembro WHERE id_usuario=%s) +
        (SELECT COUNT(*) FROM equipo         WHERE id_capitan=%s) AS n""", (uid, uid, uid, uid))
    if int(r["n"]) > 0:
        raise HTTPException(409, "No puedes eliminar tu cuenta: tienes torneos, equipos o participaciones")
    execute("DELETE FROM usuario WHERE id_usuario=%s", (uid,))
    return {"mensaje": "Cuenta eliminada"}


@usuarios.get("/{id_usuario}", summary="Perfil público de un usuario")
def ver_usuario(id_usuario: int, uid: int = Depends(current_user_id)):
    u = fetch_one("""SELECT u.id_usuario, u.nombre, u.username, u.fecha_registro,
                            (SELECT COUNT(*) FROM torneo t WHERE t.id_creador = u.id_usuario) AS torneos_creados,
                            (SELECT COUNT(*) FROM vw_usuario_participante v
                              WHERE v.id_usuario = u.id_usuario) AS participaciones
                       FROM usuario u WHERE u.id_usuario=%s""", (id_usuario,))
    if not u:
        raise HTTPException(404, "Usuario no encontrado")
    return u