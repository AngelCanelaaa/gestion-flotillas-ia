import base64
import json
import os
import time
from datetime import datetime

import pymongo
import redis
import requests

# ============================================================
# Configuración
# ============================================================
REDIS_HOST = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", 6379))
MONGO_URI  = os.getenv("MONGO_URI", "mongodb://localhost:27017/")
MONGO_DB   = os.getenv("MONGO_DB", "flotillas_mongo_db") # Del docker-compose
DJANGO_URL = os.getenv("DJANGO_URL", "http://localhost:8000/api/incidentes/")

STREAM   = "fatiga_stream"
GROUP    = "worker_group"
CONSUMER = "worker-1"

# ============================================================
# Clientes
# ============================================================
r = redis.Redis(host=REDIS_HOST, port=REDIS_PORT, db=0, decode_responses=True)
mongo = pymongo.MongoClient(MONGO_URI)
db = mongo[MONGO_DB]
evidencias = db["evidencias_fatiga"] # Colección donde se guardarán las fotos

# Crear el Consumer Group (idempotente)
try:
    r.xgroup_create(STREAM, GROUP, id="0", mkstream=True)
    print(f"[init] Grupo '{GROUP}' creado en '{STREAM}'")
except redis.exceptions.ResponseError as exc:
    if "BUSYGROUP" not in str(exc):
        raise
    print(f"[init] Grupo '{GROUP}' ya existía")

# ============================================================
# Funciones
# ============================================================
def guardar_evidencia_mongo(evento: dict) -> str | None:
    img_b64 = evento.pop("imagen_b64", None)
    if not img_b64:
        return None

    img_bytes = base64.b64decode(img_b64)
    doc = {
        "episodio_id":  evento["episodio_id"],
        "tipo":         evento["tipo"],
        "chofer_id":    evento["chofer_id"],
        "viaje_id":     evento["viaje_id"],
        "detectado_en": evento["detectado_en"],
        "imagen":       img_bytes,
        "content_type": "image/jpeg",
        "created_at":   datetime.utcnow(),
    }
    result = evidencias.insert_one(doc)
    return str(result.inserted_id)

def crear_incidente_django(evento: dict):
    # Mapeamos los campos exactos que espera el IncidenteSerializer de Django
    payload = {
        "episodio_id":           evento["episodio_id"],
        "tipo":                  evento["tipo"],
        "nivel_riesgo":          evento["nivel_riesgo"],
        "duracion_episodio_seg": evento.get("duracion_episodio_seg"),
        "confianza_maxima":      evento.get("confianza_maxima"),
        "chofer":                evento.get("chofer_id"),
        "viaje":                 evento.get("viaje_id"),
        "detectado_en":          evento.get("detectado_en"),
    }
    resp = requests.post(DJANGO_URL, json=payload, timeout=10)
    if not resp.ok:
        print(f"[django] ERROR {resp.status_code}: {resp.text}")
    resp.raise_for_status()
    return resp.json()

def procesar(evento: dict) -> None:
    episodio_id = evento["episodio_id"]

    # SCRUM-31: Regla de los 8 segundos
    dur = float(evento.get("duracion_episodio_seg") or 0)
    if dur > 8:
        evento["nivel_riesgo"] = "critico"
        print(f"[SCRUM-31] {episodio_id} duró {dur}s → nivel_riesgo='critico'")

    # 1) Guardar en Mongo
    evidencia_id = guardar_evidencia_mongo(evento)
    print(f"[mongo] Evidencia guardada: {evidencia_id}")

    # 2) Crear incidente en Django
    try:
        incidente = crear_incidente_django(evento)
        print(f"[django] Incidente #{incidente.get('id')} creado (episodio {episodio_id})")
    except requests.exceptions.HTTPError as e:
         print(f"[django] Falló la creación del incidente. ¿Existen el chofer_id={evento.get('chofer_id')} y viaje_id={evento.get('viaje_id')} en Django?")

# ============================================================
# Loop principal
# ============================================================
def main():
    print(f"Worker escuchando '{STREAM}' (group={GROUP})...")
    while True:
        try:
            mensajes = r.xreadgroup(
                GROUP, CONSUMER, {STREAM: ">"}, count=1, block=5000
            )
            if not mensajes:
                continue
            for _stream, entradas in mensajes:
                for msg_id, campos in entradas:
                    try:
                        evento = json.loads(campos["data"])
                        procesar(evento)
                        r.xack(STREAM, GROUP, msg_id)
                    except Exception as exc:
                        print(f"[ERROR] msg {msg_id}: {exc}")
        except KeyboardInterrupt:
            print("Worker detenido.")
            break
        except Exception as exc:
            print(f"[ERROR loop] {exc}")
            time.sleep(2)

if __name__ == "__main__":
    main()