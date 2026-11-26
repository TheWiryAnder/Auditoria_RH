import json
import urllib.parse
from datetime import datetime, timezone, timedelta
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, status, Request
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.config import settings
from app.core.security import verify_password, create_access_token
from app.models.auth_models import SystemUser, UserRoleMapping, RolePermission
from app.schemas.auth import (
    LoginRequest,
    TokenResponse,
    UserAuthResponse,
    PermissionSchema
)

router = APIRouter()

@router.post(
    "/login",
    response_model=TokenResponse,
    summary="Autenticación de auditores y administradores",
    description="Valida las credenciales del usuario (x-www-form-urlencoded o JSON), consulta sus roles y permisos en PostgreSQL, y retorna un JWT estructurado."
)
@router.post(
    "/api/v1/login",
    response_model=TokenResponse,
    include_in_schema=False
)
async def login(
    request: Request,
    db: Session = Depends(get_db)
) -> TokenResponse:
    """
    Endpoint de autenticación para la Plataforma de Auditoría de Sistemas (RRHH).
    Soporta credenciales vía application/x-www-form-urlencoded (OAuth2) y application/json.
    
    1. Extrae 'username' y 'password' según el Content-Type recibido.
    2. Busca al usuario en la base de datos por su username.
    3. Comprueba el estado de la cuenta (debe ser 'Activo').
    4. Valida la fecha de vigencia si está configurada.
    5. Verifica el hash bcrypt de la contraseña.
    6. Obtiene los roles y permisos asociados a través de las tablas RBAC.
    7. Genera y firma un JWT estructurado con claims de roles y permisos.
    """
    content_type = request.headers.get("content-type", "").lower()
    raw_body = await request.body()
    
    username: Optional[str] = None
    password: Optional[str] = None

    if "application/x-www-form-urlencoded" in content_type:
        parsed = urllib.parse.parse_qs(raw_body.decode("utf-8", errors="replace"))
        username_list = parsed.get("username")
        password_list = parsed.get("password")
        username = username_list[0] if username_list else None
        password = password_list[0] if password_list else None
    elif "application/json" in content_type:
        try:
            data = json.loads(raw_body)
            username = data.get("username")
            password = data.get("password")
        except Exception:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Formato JSON inválido."
            )
    else:
        # Intento fallback automático (JSON o x-www-form-urlencoded)
        try:
            data = json.loads(raw_body)
            username = data.get("username")
            password = data.get("password")
        except Exception:
            parsed = urllib.parse.parse_qs(raw_body.decode("utf-8", errors="replace"))
            username_list = parsed.get("username")
            password_list = parsed.get("password")
            username = username_list[0] if username_list else None
            password = password_list[0] if password_list else None

    if not username or not password:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Se requieren los campos 'username' y 'password'."
        )

    # 1. Buscar usuario en PostgreSQL usando SQLAlchemy 2.0 select()
    query = select(SystemUser).where(SystemUser.username == username)
    user = db.scalar(query)

    # Validación de existencia de usuario
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Credenciales de acceso incorrectas.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # 2. Validar estado de la cuenta
    if user.account_status and user.account_status.lower() != "activo":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Acceso denegado: La cuenta se encuentra en estado '{user.account_status}'. Contacte al administrador.",
        )

    # 3. Validar vigencia/expiración de la cuenta
    if user.expiration_date:
        now_utc = datetime.now(timezone.utc)
        exp_date = user.expiration_date
        # Asegurar comparación timezone-aware si es necesario
        if exp_date.tzinfo is None:
            exp_date = exp_date.replace(tzinfo=timezone.utc)
        if exp_date < now_utc:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Acceso denegado: La vigencia de la cuenta ha expirado.",
            )

    # 4. Validar contraseña con bcrypt
    if not verify_password(password, user.password_hash):
        # Opcional: Incrementar contador de intentos fallidos
        if user.failed_attempts is not None:
            user.failed_attempts += 1
            db.commit()
            
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Credenciales de acceso incorrectas.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    # Restablecer intentos fallidos tras login exitoso
    if user.failed_attempts and user.failed_attempts > 0:
        user.failed_attempts = 0
        db.commit()

    # 5. Obtener roles del usuario
    roles_list: List[str] = user.role_names

    # 6. Consultar permisos asociados a los roles del usuario
    permissions_query = (
        select(RolePermission)
        .join(UserRoleMapping, UserRoleMapping.role_name == RolePermission.role_name)
        .where(UserRoleMapping.user_id == user.id)
    )
    raw_permissions = db.scalars(permissions_query).all()

    # Consolidar y deduplicar permisos
    seen_permissions = set()
    permissions_schemas: List[PermissionSchema] = []
    jwt_permissions = []

    for perm in raw_permissions:
        perm_key = (perm.system_module, perm.authorized_action)
        if perm_key not in seen_permissions:
            seen_permissions.add(perm_key)
            perm_item = PermissionSchema(
                module=perm.system_module,
                action=perm.authorized_action
            )
            permissions_schemas.append(perm_item)
            jwt_permissions.append({
                "module": perm.system_module,
                "action": perm.authorized_action
            })

    # 7. Construir claims estructurados para el JWT
    token_claims = {
        "sub": user.username,
        "user_id": str(user.id),
        "roles": roles_list,
        "permissions": jwt_permissions,
    }

    # 8. Generar el JWT firmado
    expires_minutes = settings.ACCESS_TOKEN_EXPIRE_MINUTES
    access_token = create_access_token(
        data=token_claims,
        expires_delta=timedelta(minutes=expires_minutes)
    )

    # 9. Construir y retornar la respuesta estructurada
    return TokenResponse(
        access_token=access_token,
        token_type="bearer",
        expires_in=expires_minutes * 60,
        user=UserAuthResponse(
            id=user.id,
            username=user.username,
            account_status=user.account_status,
            roles=roles_list,
            permissions=permissions_schemas
        )
    )
