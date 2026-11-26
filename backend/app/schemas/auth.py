from pydantic import BaseModel, ConfigDict, Field
from typing import List, Optional
from uuid import UUID

class LoginRequest(BaseModel):
    """
    Esquema Pydantic para la recepción de credenciales de autenticación.
    """
    username: str = Field(..., min_length=3, max_length=50, description="Nombre de usuario del auditor o administrador")
    password: str = Field(..., min_length=4, max_length=128, description="Contraseña en texto claro a validar")

class PermissionSchema(BaseModel):
    """
    Esquema de detalle de permisos autorizados por módulo del sistema.
    """
    module: str = Field(..., description="Nombre del módulo del sistema de auditoría")
    action: Optional[str] = Field(None, description="Acción autorizada (READ, WRITE, EXECUTE, ALL)")

    model_config = ConfigDict(from_attributes=True)

class UserAuthResponse(BaseModel):
    """
    Datos resumidos del usuario autenticado devueltos en la respuesta de login.
    """
    id: UUID
    username: str
    account_status: Optional[str] = "Activo"
    roles: List[str] = Field(default_factory=list, description="Lista de roles asignados")
    permissions: List[PermissionSchema] = Field(default_factory=list, description="Lista consolidada de permisos")

    model_config = ConfigDict(from_attributes=True)

class TokenResponse(BaseModel):
    """
    Esquema de respuesta exitosa del endpoint de login con JWT estructurado.
    """
    access_token: str = Field(..., description="JWT firmado con HMAC-SHA256")
    token_type: str = Field(default="bearer", description="Tipo de token (Bearer)")
    expires_in: int = Field(..., description="Tiempo de expiración en segundos")
    user: UserAuthResponse = Field(..., description="Información del usuario y sus privilegios")

    model_config = ConfigDict(from_attributes=True)
