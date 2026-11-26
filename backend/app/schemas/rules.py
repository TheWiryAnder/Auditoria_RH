from datetime import date
from typing import Optional
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field


class RuleBase(BaseModel):
    """Esquema base para reglas de auditoría parametrizables (Low-Code)."""
    rule_code: str = Field(..., description="Código único de la regla, ej. R-HR-005")
    rule_title: str = Field(..., description="Título descriptivo de la regla")
    legal_basis: str = Field(..., description="Sustento o base legal, ej. Ley N° 26790")
    rule_severity: Optional[str] = Field("Medio", description="Nivel de severidad: Crítico, Alto, Medio, Bajo")
    is_active: Optional[bool] = Field(True, description="Estado de la regla (activa/inactiva)")
    rule_type: Optional[str] = Field("Automatizada", description="Tipo de regla: Automatizada o Manual")
    target_variable: Optional[str] = Field(None, description="Variable evaluada: salario_base, horas_extras, essalud, retencion_judicial, etc.")
    logical_operator: Optional[str] = Field(None, description="Operador lógico: >, <, =, !=")
    limit_value: Optional[str] = Field(None, description="Valor límite o umbral de comparación")
    rule_version: Optional[str] = Field("v1.0", description="Versión de la regla, ej. v1.0")
    valid_from: Optional[date] = Field(None, description="Fecha inicio de vigencia")
    valid_to: Optional[date] = Field(None, description="Fecha fin de vigencia")


class RuleCreate(RuleBase):
    """Esquema para registrar una nueva regla parametrizada desde el formulario Low-Code."""
    pass


class RuleUpdate(BaseModel):
    """Esquema para actualizar parcialmente una regla existente."""
    rule_title: Optional[str] = None
    legal_basis: Optional[str] = None
    rule_severity: Optional[str] = None
    is_active: Optional[bool] = None
    rule_type: Optional[str] = None
    target_variable: Optional[str] = None
    logical_operator: Optional[str] = None
    limit_value: Optional[str] = None
    rule_version: Optional[str] = None
    valid_from: Optional[date] = None
    valid_to: Optional[date] = None


class RuleResponse(RuleBase):
    """
    Esquema de respuesta de regla de auditoría.
    Incluye la concatenación de la fórmula ejecutable calculada:
    Ej: IF [target_variable] operator limit_value -> ALERT
    """
    id: UUID
    executable_formula: Optional[str] = None

    model_config = ConfigDict(from_attributes=True)


# Alias para retrocompatibilidad
AuditRuleResponse = RuleResponse
AuditRuleCatalogResponse = RuleResponse
