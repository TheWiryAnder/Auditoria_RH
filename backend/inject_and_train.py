import hashlib
import os
import numpy as np
import pandas as pd
import psycopg2
from psycopg2.extras import execute_batch
from sklearn.ensemble import IsolationForest
from sklearn.preprocessing import StandardScaler

CSV_FILE = "planilla_pruebas.csv"
DB_CONFIG = {
    "dbname": "auditoria_rh_db",
    "user": "postgres",
    "password": "17082026",
    "host": "localhost",
    "port": "5432",
}

def calcular_hash_archivo(filepath: str) -> str:
    sha256 = hashlib.sha256()
    with open(filepath, "rb") as f:
        while chunk := f.read(8192):
            sha256.update(chunk)
    return sha256.hexdigest()

def inyectar_anomalias_controladas(df: pd.DataFrame) -> pd.DataFrame:
    df_mod = df.copy()
    if len(df_mod) > 0:
        df_mod.loc[0, "aporte_essalud"] = 15.00
        df_mod.loc[0, "colaborador"] = str(df_mod.loc[0, "colaborador"]) + " [AUDIT_TEST_ESSALUD]"
    if len(df_mod) > 1:
        df_mod.loc[1, "monto_horas_extras"] = 3450.00
        df_mod.loc[1, "total_ingresos"] = float(df_mod.loc[1, "haber_basico"]) + 3450.00
        df_mod.loc[1, "horas_extras_biometrico"] = 0.00
        df_mod.loc[1, "colaborador"] = str(df_mod.loc[1, "colaborador"]) + " [AUDIT_TEST_SOBRETIEMPO]"
    if len(df_mod) > 2:
        df_mod.loc[2, "bonificaciones"] = 14500.00
        df_mod.loc[2, "total_ingresos"] = float(df_mod.loc[2, "haber_basico"]) + 14500.00
        df_mod.loc[2, "colaborador"] = str(df_mod.loc[2, "colaborador"]) + " [AUDIT_TEST_OUTLIER_ML]"
    return df_mod

def entrenar_inferir_isolation_forest(df: pd.DataFrame) -> pd.DataFrame:
    features = ["haber_basico", "monto_horas_extras", "bonificaciones", "total_ingresos"]
    for col in features:
        df[col] = pd.to_numeric(df[col], errors="coerce").fillna(0.0)
    
    x_matrix = df[features].values
    scaler = StandardScaler()
    x_scaled = scaler.fit_transform(x_matrix)

    model = IsolationForest(n_estimators=100, contamination=0.05, random_state=42)
    model.fit(x_scaled)
    
    preds = model.predict(x_scaled)
    raw_scores = -model.score_samples(x_scaled)

    df["is_anomalous_ml"] = preds == -1
    df["ml_anomaly_score"] = np.round(raw_scores, 4)
    return df

def evaluar_infracciones_normativas(row) -> bool:
    rmv = float(row.get("rmv_vigente", 1025.00))
    base_asegurable = max(float(row.get("haber_basico", 0.0)), rmv)
    essalud_declarado = float(row.get("aporte_essalud", 0.0))

    if essalud_declarado < (base_asegurable * 0.09) - 0.50:
        return True
    if float(row.get("monto_horas_extras", 0.0)) > 0 and float(row.get("horas_extras_biometrico", 0.0)) == 0:
        return True
    return False

def persistir_en_base_datos(df: pd.DataFrame, sha256_hash: str):
    conn = psycopg2.connect(**DB_CONFIG)
    cur = conn.cursor()
    try:
        cur.execute("""
            INSERT INTO audits (audit_code, title, fiscal_year, audit_status)
            VALUES ('AUD-2026-I', 'Auditoría Piloto de Planillas', 2026, 'EXECUTION')
            ON CONFLICT (audit_code) DO UPDATE SET title = EXCLUDED.title RETURNING id;
        """)
        audit_id = cur.fetchone()[0]

        cur.execute("""
            INSERT INTO audit_evidence_files (audit_id, file_name, file_hash_sha256, total_records)
            VALUES (%s, %s, %s, %s) RETURNING id;
        """, (audit_id, CSV_FILE, sha256_hash, len(df)))
        evidence_file_id = cur.fetchone()[0]

        records = []
        for _, r in df.iterrows():
            infraction = evaluar_infracciones_normativas(r)
            records.append((
                evidence_file_id, audit_id, int(r.get("anio", 2026)), int(r.get("mes", 7)),
                str(r.get("dni", "00000000")), str(r.get("colaborador", "NO ESPECIFICADO")),
                str(r.get("regimen_laboral", "CAS")), str(r.get("cargo", "PERSONAL")),
                str(r.get("area", "RRHH")), float(r.get("haber_basico", 0.0)),
                float(r.get("monto_horas_extras", 0.0)), float(r.get("bonificaciones", 0.0)),
                float(r.get("total_ingresos", 0.0)), str(r.get("regimen_pension", "ONP")),
                float(r.get("descuento_pension", 0.0)), float(r.get("aporte_essalud", 0.0)),
                float(r.get("retencion_judicial", 0.0)), int(r.get("dias_vacaciones", 0)),
                int(r.get("dias_licencias", 0)), float(r.get("horas_extras_biometrico", 0.0)),
                float(r.get("rmv_vigente", 1025.00)), float(r.get("uit_vigente", 5150.00)),
                bool(r.get("is_anomalous_ml", False)), float(r.get("ml_anomaly_score", 0.0)), bool(infraction)
            ))

        query = """
            INSERT INTO payroll_evidences (
                evidence_file_id, audit_id, period_year, period_month, employee_dni, employee_fullname,
                employment_regime, job_position, department_area, base_salary, overtime_amount,
                bonuses_amount, total_gross_income, pension_system, pension_retention,
                essalud_contribution, judicial_withholding, vacation_days, license_days,
                biometric_overtime_hours, reference_rmv, reference_uit, is_anomalous_ml,
                ml_anomaly_score, has_normative_infraction
            ) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s);
        """
        execute_batch(cur, query, records)
        conn.commit()
        print("✔ Expediente creado exitosamente.")
        print(f"✔ Análisis completado: {len(records)} registros guardados en PostgreSQL.")
    except Exception as e:
        conn.rollback()
        print("❌ Error de inserción:", e)
    finally:
        cur.close()
        conn.close()

if __name__ == "__main__":
    if not os.path.exists(CSV_FILE):
        print(f"❌ Error: El archivo {CSV_FILE} no existe.")
    else:
        file_hash = calcular_hash_archivo(CSV_FILE)
        df_analyzed = entrenar_inferir_isolation_forest(inyectar_anomalias_controladas(pd.read_csv(CSV_FILE)))
        persistir_en_base_datos(df_analyzed, file_hash)
