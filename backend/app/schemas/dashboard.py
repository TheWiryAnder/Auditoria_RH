from typing import List, Optional
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field


class DashboardKpis(BaseModel):
    """Indicadores Clave de Rendimiento (KPIs) para el Panel Ejecutivo."""
    total_exposure: float = Field(..., description="Suma de exposición financiera donde status != 'Solucionado'")
    active_findings: int = Field(..., description="Cantidad total de hallazgos activos")
    mitigation_rate: float = Field(..., description="Porcentaje de hallazgos mitigados o en proceso vs total")

    model_config = ConfigDict(from_attributes=True)


class TrendPeriodData(BaseModel):
    """Agrupación temporal (trimestral o mensual) de exposición y subsanación."""
    period: str = Field(..., description="Período temporal (ej. Q1, Q2, Q3, Q4 o Mes)")
    financial_exposure: float = Field(..., description="Monto total en riesgo en dicho período")
    solved_count: int = Field(..., description="Cantidad de hallazgos subsanados/solucionados")

    model_config = ConfigDict(from_attributes=True)


class RiskDistributionItem(BaseModel):
    """Distribución de riesgos por severidad para gráfico de dona."""
    level: str = Field(..., description="Nivel de riesgo: Crítico, Alto, Medio, Bajo")
    count: int = Field(..., description="Cantidad de hallazgos en este nivel")
    percentage: float = Field(..., description="Porcentaje respecto al total")

    model_config = ConfigDict(from_attributes=True)


class FindingTypeItem(BaseModel):
    """Distribución de origen del hallazgo (IA vs Leyes) para gráfico de barras."""
    type: str = Field(..., description="Origen: IA o Leyes")
    count: int = Field(..., description="Cantidad de hallazgos")

    model_config = ConfigDict(from_attributes=True)


class TopRiskItem(BaseModel):
    """Detalle del hallazgo activo de alto impacto para la tabla ejecutiva."""
    id: UUID
    finding_code: str = Field(..., description="Código de hallazgo, ej. HALL-2026-001")
    finding_type: str = Field(..., description="Tipo de hallazgo")
    employee_name: str = Field(..., description="Nombre del empleado evaluado")
    department_area: str = Field(..., description="Área o gerencia del empleado")
    detail: str = Field(..., description="Detalle del impacto o condición detectada")
    financial_exposure: float = Field(..., description="Monto en riesgo en soles (S/)")
    risk_level: str = Field(..., description="Nivel de riesgo (Crítico, Alto, Medio, Bajo)")
    status: str = Field(..., description="Estado actual del hallazgo")

    model_config = ConfigDict(from_attributes=True)


class ExecutiveDashboardResponse(BaseModel):
    """Respuesta completa del Dashboard Ejecutivo de Riesgos y Control Interno."""
    kpis: DashboardKpis
    trend_data: List[TrendPeriodData]
    risk_distribution: List[RiskDistributionItem]
    finding_types: List[FindingTypeItem]
    top_5_risks: List[TopRiskItem]

    model_config = ConfigDict(from_attributes=True)
