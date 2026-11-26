from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.core.database import engine, Base
from app.api.endpoints import login
from app.api.endpoints import audits
from app.api.endpoints import inventory
from app.api.endpoints import evidences
from app.api.endpoints import analysis
from app.api.endpoints import rules
from app.api.endpoints import anomalies
from app.api.endpoints import risks
from app.api.endpoints import dashboard
from app.api.endpoints import findings
from app.api.endpoints import reports
import app.models.auth_models  # Registrar modelos ORM de seguridad
import app.models.audit_models  # Registrar modelos ORM de auditorías
import app.models.inventory_models  # Registrar modelos ORM de inventario TI
import app.models.evidence_models  # Registrar modelos ORM de evidencias y cadena de custodia
import app.models.analysis_models  # Registrar modelos ORM de análisis automático, catálogo de reglas y hallazgos/riesgos
import app.models.report_models  # Registrar modelos ORM de dictámenes generados con IA y changelogs (Módulo 10)
import app.models.security_audit_models  # Registrar modelos ORM de seguridad y trazabilidad
from dotenv import load_dotenv
import time

load_dotenv()


def _initialize_database(retries: int = 10, delay_seconds: int = 3) -> None:
    for attempt in range(1, retries + 1):
        try:
            Base.metadata.create_all(bind=engine)
            return
        except Exception as exc:
            print(f"[startup] PostgreSQL no disponible (intento {attempt}/{retries}): {exc}")
            if attempt == retries:
                raise
            time.sleep(delay_seconds)


# Inicializar los modelos en la base de datos (si hiciera falta alguna tabla nueva)
_initialize_database()

app = FastAPI(
    title="API - Auditoría RRHH IA",
    description="Backend de la Plataforma de Inteligencia Artificial para la Auditoría de Sistemas de la Municipalidad Distrital de Nueva Cajamarca.",
    version="1.0.0"
)

# Configuración de CORS: Permite que el frontend en Flutter (Web) haga peticiones al backend
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # En producción se cambia por el dominio real de la municipalidad
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Registro de routers de la API
app.include_router(login.router, prefix="/api/v1", tags=["Seguridad y Autenticación"])
app.include_router(audits.router, prefix="/api/v1/audits", tags=["Administración de Auditorías"])
app.include_router(inventory.router, prefix="/api/v1/inventory", tags=["Inventario del Sistema Auditado"])
app.include_router(evidences.router, prefix="/api/v1/evidences", tags=["Recolección de Evidencias Forenses"])
app.include_router(analysis.router, prefix="/api/v1/analysis", tags=["Análisis Automático mediante IA"])
app.include_router(rules.router, prefix="/api/v1/rules", tags=["Motor de Reglas de Auditoría"])
app.include_router(anomalies.router, prefix="/api/v1/anomalies", tags=["Motor de Detección de Anomalías (Isolation Forest)"])
app.include_router(risks.router, prefix="/api/v1/risks", tags=["Evaluación Inteligente de Riesgos (ISO 31000)"])
app.include_router(dashboard.router, prefix="/api/v1/dashboard", tags=["Panel de Riesgo (Dashboard Ejecutivo BI)"])
app.include_router(findings.router, prefix="/api/v1/findings", tags=["Gestión de Hallazgos y Workflow (Módulo 9)"])
app.include_router(reports.router, prefix="/api/v1/reports", tags=["Inteligencia Generativa para Informes (Módulo 10)"])

@app.get("/")
def health_check():
    return {
        "status": "success", 
        "message": "API de Auditoría RRHH operativa y conectada a PostgreSQL."
    }
