"""
Script utilitario para poblar los roles, permisos de los 10 módulos y un usuario inicial de prueba
para la Plataforma de Auditoría de Sistemas de la Municipalidad Distrital de Nueva Cajamarca.
"""
import uuid
from app.core.database import SessionLocal
from app.core.security import get_password_hash
from app.models.auth_models import SystemUser, UserRoleMapping, RolePermission

MODULES = [
    "1. Administración de auditorías",
    "2. Inventario del sistema",
    "3. Recolección de evidencias",
    "4. Análisis automático mediante IA",
    "5. Motor de reglas normativas",
    "6. Motor de detección de anomalías (Machine Learning)",
    "7. Evaluación inteligente de riesgos",
    "8. Gestión de hallazgos",
    "9. Panel de riesgo",
    "10. IA generativa para informes"
]

ACTIONS = ["CREATE", "READ", "UPDATE", "DELETE"]

def seed():
    db = SessionLocal()
    try:
        # 1. Crear permisos para Auditor_Lider (acceso completo a los 10 módulos)
        role_name = "Auditor_Lider"
        print(f"Configurando permisos para el rol: {role_name}...")
        
        for module in MODULES:
            for action in ACTIONS:
                exists = db.query(RolePermission).filter_by(
                    role_name=role_name,
                    system_module=module,
                    authorized_action=action
                ).first()
                if not exists:
                    db.add(RolePermission(
                        id=uuid.uuid4(),
                        role_name=role_name,
                        system_module=module,
                        authorized_action=action
                    ))

        # 2. Crear usuario inicial si no existe
        admin_username = "auditor.principal"
        admin_pass = "Auditoria2026*"
        
        user = db.query(SystemUser).filter_by(username=admin_username).first()
        if not user:
            print(f"Creando usuario inicial '{admin_username}'...")
            user_id = uuid.uuid4()
            user = SystemUser(
                id=user_id,
                username=admin_username,
                password_hash=get_password_hash(admin_pass),
                account_status="Activo"
            )
            db.add(user)
            db.flush()

            # Asignar rol
            mapping = UserRoleMapping(
                user_id=user.id,
                role_name=role_name
            )
            db.add(mapping)
            print(f"Usuario '{admin_username}' creado con éxito.")
            print(f"Credenciales -> Usuario: {admin_username} | Contraseña: {admin_pass}")
        else:
            print(f"El usuario '{admin_username}' ya existe.")

        db.commit()
        print("Población inicial completada con éxito.")

    except Exception as e:
        db.rollback()
        print(f"Error al poblar datos: {e}")
        raise
    finally:
        db.close()

if __name__ == "__main__":
    seed()
