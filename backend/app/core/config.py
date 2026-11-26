from pydantic_settings import BaseSettings
import os
from dotenv import load_dotenv

load_dotenv()

class Settings(BaseSettings):
    PROJECT_NAME: str = "Plataforma IA de Auditoría RRHH - MDNC"
    VERSION: str = "1.0.0"
    API_V1_STR: str = "/api/v1"

    # Configuración de PostgreSQL
    DATABASE_URL: str = os.getenv("DATABASE_URL", "")
    DB_USER: str = os.getenv("DB_USER", "postgres")
    DB_PASSWORD: str = os.getenv("DB_PASSWORD", "17082026")
    DB_HOST: str = os.getenv("DB_HOST", "localhost")
    DB_PORT: str = os.getenv("DB_PORT", "5432")
    DB_NAME: str = os.getenv("DB_NAME", "auditoria_rh_db")

    # Seguridad y JSON Web Tokens (JWT)
    SECRET_KEY: str = os.getenv("SECRET_KEY", "b3a886f7b19cf1e4a3b8398e4d825c34e7cf4a956108b9821814e515d181057c")
    ALGORITHM: str = os.getenv("ALGORITHM", "HS256")
    ACCESS_TOKEN_EXPIRE_MINUTES: int = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "480"))  # 8 horas de jornada laboral

    @property
    def SQLALCHEMY_DATABASE_URI(self) -> str:
        if self.DATABASE_URL:
            if self.DATABASE_URL.startswith("postgres://"):
                return "postgresql+psycopg2://" + self.DATABASE_URL[len("postgres://"):]
            if self.DATABASE_URL.startswith("postgresql://"):
                return "postgresql+psycopg2://" + self.DATABASE_URL[len("postgresql://"):]
            return self.DATABASE_URL
        return f"postgresql+psycopg2://{self.DB_USER}:{self.DB_PASSWORD}@{self.DB_HOST}:{self.DB_PORT}/{self.DB_NAME}"

    class Config:
        env_file = ".env"
        extra = "allow"

settings = Settings()
