"""Contraseñas y tokens JWT.
Formato del hash: salt$sha256(salt+password)  (compatible con el seed SQL).
En producción real se usaría bcrypt/argon2."""
import hashlib
import os
import secrets
import time

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

SECRET = os.getenv("JWT_SECRET", "dev-secret")
ALGORITHM = "HS256"
bearer = HTTPBearer()


def hash_password(password: str) -> str:
    salt = secrets.token_hex(8)
    return f"{salt}${hashlib.sha256((salt + password).encode()).hexdigest()}"


def verify_password(password: str, stored: str) -> bool:
    salt, digest = stored.split("$", 1)
    calc = hashlib.sha256((salt + password).encode()).hexdigest()
    return secrets.compare_digest(calc, digest)


def create_token(id_usuario: int) -> str:
    payload = {"sub": str(id_usuario), "exp": int(time.time()) + 8 * 3600}
    return jwt.encode(payload, SECRET, algorithm=ALGORITHM)


def current_user_id(cred: HTTPAuthorizationCredentials = Depends(bearer)) -> int:
    try:
        data = jwt.decode(cred.credentials, SECRET, algorithms=[ALGORITHM])
        return int(data["sub"])
    except Exception:
        raise HTTPException(status_code=401, detail="Token inválido o expirado")