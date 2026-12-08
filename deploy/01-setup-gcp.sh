#!/usr/bin/env bash
# SCRUM-34: infraestructura base en Google Cloud.
#
# Crea (solo si no existen):
#   - APIs necesarias
#   - Repositorio de Artifact Registry para las imágenes Docker
#   - Instancia de Cloud SQL (PostgreSQL 15) con las bases identity_db y flotillas_db
#   - Cuentas de servicio por microservicio
#   - Secretos en Secret Manager (contraseñas y claves; nunca en el repo ni en .env)
#
# Uso (desde la raíz del repo, con gcloud autenticado: gcloud auth login):
#   PROJECT_ID=mi-proyecto bash deploy/01-setup-gcp.sh
#
# Se puede correr varias veces: lo que ya existe se salta.

set -euo pipefail
# Sin preguntas interactivas de gcloud (responde "sí" a habilitar APIs, etc.).
export CLOUDSDK_CORE_DISABLE_PROMPTS=1
cd "$(dirname "$0")/.."
source deploy/config.env

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
existe() { "$@" >/dev/null 2>&1; }

if [[ "$PROJECT_ID" == cambia-esto* ]]; then
  echo "Define PROJECT_ID (en deploy/config.env o como variable de entorno)." >&2
  exit 1
fi

gcloud config set project "$PROJECT_ID" >/dev/null

log "Habilitando APIs"
gcloud services enable \
  run.googleapis.com \
  artifactregistry.googleapis.com \
  cloudbuild.googleapis.com \
  sqladmin.googleapis.com \
  secretmanager.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com

log "Artifact Registry: ${AR_REPO}"
if ! existe gcloud artifacts repositories describe "$AR_REPO" --location "$REGION"; then
  gcloud artifacts repositories create "$AR_REPO" \
    --repository-format=docker \
    --location="$REGION" \
    --description="Imágenes Docker de Gestión de Flotillas con IA"
fi

log "Cuentas de servicio"
for sa in sa-identity sa-business sa-gateway sa-ai-service sa-worker; do
  if ! existe gcloud iam service-accounts describe "${sa}@${PROJECT_ID}.iam.gserviceaccount.com"; then
    gcloud iam service-accounts create "$sa" --display-name="Cloud Run ${sa#sa-}"
  fi
done

# ---------------------------------------------------------------------------
# Secretos
# ---------------------------------------------------------------------------
crear_secreto() {  # nombre valor
  local nombre="$1" valor="$2"
  if existe gcloud secrets describe "$nombre"; then
    echo "  - ${nombre}: ya existe (no se modifica)"
  else
    printf '%s' "$valor" | gcloud secrets create "$nombre" --replication-policy=automatic --data-file=-
    echo "  - ${nombre}: creado"
  fi
}
aleatorio() { python3 -c 'import secrets; print(secrets.token_urlsafe(48))'; }

log "Secret Manager"
crear_secreto "$SECRET_DB_PASSWORD"      "${DB_PASSWORD:-$(aleatorio)}"
crear_secreto "$SECRET_DJANGO_IDENTITY"  "$(aleatorio)"
crear_secreto "$SECRET_DJANGO_BUSINESS"  "$(aleatorio)"
crear_secreto "$SECRET_DJANGO_GATEWAY"   "$(aleatorio)"
crear_secreto "$SECRET_JWT"              "$(aleatorio)"
crear_secreto "$SECRET_SERVICE_TOKEN"    "$(aleatorio)"

# MongoDB y Redis no tienen versión gratuita dentro de GCP; se usan servicios
# externos (MongoDB Atlas M0 y Redis Cloud/Upstash). Ver docs/infraestructura.md.
if ! existe gcloud secrets describe "$SECRET_MONGO_URI"; then
  MONGO_URI="${MONGO_URI:-}"
  if [[ -z "$MONGO_URI" ]]; then
    read -r -s -p "Pega el MONGO_URI de MongoDB Atlas (mongodb+srv://...): " MONGO_URI; echo
  fi
  crear_secreto "$SECRET_MONGO_URI" "$MONGO_URI"
fi
if ! existe gcloud secrets describe "$SECRET_REDIS_URL"; then
  REDIS_URL="${REDIS_URL:-}"
  if [[ -z "$REDIS_URL" ]]; then
    read -r -s -p "Pega el REDIS_URL (rediss://...) o deja vacío para hacerlo después: " REDIS_URL; echo
  fi
  if [[ -n "$REDIS_URL" ]]; then crear_secreto "$SECRET_REDIS_URL" "$REDIS_URL"; fi
fi

dar_acceso_secreto() {  # secreto cuenta
  gcloud secrets add-iam-policy-binding "$1" \
    --member="serviceAccount:$2" --role="roles/secretmanager.secretAccessor" >/dev/null
}
log "Permisos de lectura de secretos (cada servicio solo ve los suyos)"
for s in "$SECRET_DB_PASSWORD" "$SECRET_DJANGO_IDENTITY" "$SECRET_JWT"; do dar_acceso_secreto "$s" "$SA_IDENTITY"; done
for s in "$SECRET_DB_PASSWORD" "$SECRET_DJANGO_BUSINESS" "$SECRET_JWT" "$SECRET_MONGO_URI" "$SECRET_SERVICE_TOKEN"; do dar_acceso_secreto "$s" "$SA_BUSINESS"; done
for s in "$SECRET_MONGO_URI" "$SECRET_SERVICE_TOKEN"; do dar_acceso_secreto "$s" "$SA_WORKER"; done
dar_acceso_secreto "$SECRET_DJANGO_GATEWAY" "$SA_GATEWAY"
if existe gcloud secrets describe "$SECRET_REDIS_URL"; then
  dar_acceso_secreto "$SECRET_REDIS_URL" "$SA_WORKER"
  dar_acceso_secreto "$SECRET_REDIS_URL" "$SA_AI"
fi

# ---------------------------------------------------------------------------
# Cloud SQL
# ---------------------------------------------------------------------------
log "Cloud SQL: ${SQL_INSTANCE} (tarda ~10 minutos la primera vez)"
if ! existe gcloud sql instances describe "$SQL_INSTANCE"; then
  gcloud sql instances create "$SQL_INSTANCE" \
    --database-version=POSTGRES_15 \
    --edition=ENTERPRISE \
    --tier="$SQL_TIER" \
    --region="$REGION" \
    --storage-size=10GB \
    --storage-auto-increase
fi

for db in "$DB_IDENTITY" "$DB_BUSINESS"; do
  if ! existe gcloud sql databases describe "$db" --instance "$SQL_INSTANCE"; then
    gcloud sql databases create "$db" --instance "$SQL_INSTANCE"
  fi
done

DB_PASSWORD_ACTUAL="$(gcloud secrets versions access latest --secret "$SECRET_DB_PASSWORD")"
if ! gcloud sql users list --instance "$SQL_INSTANCE" --format='value(name)' | grep -qx "$SQL_USER"; then
  gcloud sql users create "$SQL_USER" --instance "$SQL_INSTANCE" --password "$DB_PASSWORD_ACTUAL"
fi

log "Permiso Cloud SQL Client para identity y business"
for sa in "$SA_IDENTITY" "$SA_BUSINESS"; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${sa}" --role="roles/cloudsql.client" --condition=None >/dev/null
done

# En proyectos nuevos, Cloud Build corre con la cuenta de servicio por defecto de
# Compute Engine, que no trae permisos para leer el código ni subir imágenes.
log "Permisos de Cloud Build (cuenta por defecto de Compute Engine)"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
SA_COMPUTE="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"
for role in roles/cloudbuild.builds.builder roles/artifactregistry.writer roles/logging.logWriter roles/storage.objectViewer; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${SA_COMPUTE}" --role="$role" --condition=None >/dev/null
done

log "Listo. Siguiente paso: bash deploy/02-deploy.sh"
echo "Conexión de Cloud SQL: ${SQL_CONNECTION}"
echo "Imágenes en:          ${REGISTRY}"
