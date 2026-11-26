# Re-exportar PayrollEvidence desde analysis_models para mantener compatibilidad con código existente
from app.models.analysis_models import PayrollEvidence

__all__ = ["PayrollEvidence"]
