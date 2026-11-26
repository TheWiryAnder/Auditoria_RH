from typing import Optional
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from jose import JWTError
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import decode_access_token
from app.models.auth_models import SystemUser

# Esquema de autenticación Bearer para cabeceras HTTP estándar (Authorization: Bearer <token>)
security_bearer = HTTPBearer(auto_error=False)

def get_current_user(
    auth_credentials: Optional[HTTPAuthorizationCredentials] = Depends(security_bearer),
    db: Session = Depends(get_db)
) -> SystemUser:
    """
    Dependencia de seguridad que valida el token JWT emitido en el login.
    Extrae las credenciales, verifica la firma criptográfica y obtiene el usuario
    activo desde la base de datos PostgreSQL.
    """
    if not auth_credentials or not auth_credentials.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de autenticación no proporcionado o inválido.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    token = auth_credentials.credentials
    try:
        payload = decode_access_token(token)
        username: Optional[str] = payload.get("sub")
        if not username:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Token de acceso inválido: no contiene información de identidad (sub).",
                headers={"WWW-Authenticate": "Bearer"},
            )
    except JWTError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de autenticación expirado o con firma digital inválida.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # Consultar usuario en PostgreSQL
    query = select(SystemUser).where(SystemUser.username == username)
    user = db.scalar(query)

    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="El usuario asociado a la sesión no existe en el sistema.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # Validar que la cuenta esté activa
    if user.account_status and user.account_status.lower() != "activo":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Acceso denegado: La cuenta del usuario se encuentra '{user.account_status}'.",
        )

    return user
