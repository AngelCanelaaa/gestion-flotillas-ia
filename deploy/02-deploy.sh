#!/usr/bin/env bash
# SCRUM-35, 36 y 37: construir imágenes, subirlas a Artifact Registry y desplegar en Cloud Run.
#
# Orden:
#   1. Construye y sube las imágenes (Cloud Build por defecto; Docker local en CI).
#   2. Corre las migraciones como Cloud Run Jobs.
#   3. Despliega identity-service y business-service como servicios PRIVADOS.
#   4. Despliega api-gateway como único servicio PÚBLICO y le da permiso de invocar a los otros.
#   5. (SCRUM-36) Despliega ai-service solo si existen su Dockerfile y el modelo .keras,
#      y el worker de Redis Streams si existen worker/Dockerfile y el secreto redis-url.
#
# Uso (requiere haber corrido 01-setup-gcp.sh una vez):
#   PROJECT_ID=mi-proyecto bash deploy/02-deploy.sh
#
# Variables opcionales:
#   TAG=abc123          etiqueta de las imágenes (por defecto, el commit actual)
#   BUILD_WITH=docker   construir con Docker local en vez de Cloud Build (lo usa GitHub Actions)
#   SERVICES="identity-service business-service api-gateway"   desplegar solo algunos
#   SKIP_MIGRATIONS=1   no correr migraciones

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

TAG="${TAG:-$(git rev-parse --short HEAD 2>/dev/null || date +%Y%m%d%H%M%S)}"
BUILD_WITH="${BUILD_WITH:-cloudbuild}"
SERVICES="${SERVICES:-${SVC_IDENTITY} ${SVC_BUSINESS} ${SVC_GATEWAY} ${SVC_AI} ${SVC_WORKER}}"

quiere() { [[ " $SERVICES " == *" $1 "* ]]; }
imagen() { echo "${REGISTRY}/$1:${TAG}"; }

# Configuración común de Django en la nube
DJANGO_ENV="DJANGO_DEBUG=False,DJANGO_ALLOWED_HOSTS=.run.app,DJANGO_CSRF_TRUSTED_ORIGINS=https://*.run.app"
DB_ENV="POSTGRES_USER=${SQL_USER},POSTGRES_HOST=/cloudsql/${SQL_CONNECTION},POSTGRES_PORT=5432"

IDENTITY_ENV="${DJANGO_ENV},${DB_ENV},POSTGRES_DB=${DB_IDENTITY}"
IDENTITY_SECRETS="POSTGRES_PASSWORD=${SECRET_DB_PASSWORD}:latest,DJANGO_SECRET_KEY=${SECRET_DJANGO_IDENTITY}:latest,JWT_SIGNING_KEY=${SECRET_JWT}:latest"

BUSINESS_ENV="${DJANGO_ENV},${DB_ENV},POSTGRES_DB=${DB_BUSINESS},MONGO_DB_NAME=${MONGO_DB_NAME}"
BUSINESS_SECRETS="POSTGRES_PASSWORD=${SECRET_DB_PASSWORD}:latest,DJANGO_SECRET_KEY=${SECRET_DJANGO_BUSINESS}:latest,JWT_SIGNING_KEY=${SECRET_JWT}:latest,MONGO_URI=${SECRET_MONGO_URI}:latest"
if existe gcloud secrets describe "$SECRET_SERVICE_TOKEN"; then
  BUSINESS_SECRETS="${BUSINESS_SECRETS},SERVICE_TOKEN=${SECRET_SERVICE_TOKEN}:latest"
fi

# ---------------------------------------------------------------------------
# 1. Construir y subir imágenes
# ---------------------------------------------------------------------------
construir() {  # servicio
  local svc="$1"
  log "Imagen ${svc} -> $(imagen "$svc")"
  if [[ "$BUILD_WITH" == docker ]]; then
    # linux/amd64: la arquitectura de Cloud Run (importa si se construye desde una Mac M).
    docker build --platform linux/amd64 -t "$(imagen "$svc")" "$svc"
    docker push "$(imagen "$svc")"
  else
    # timeout largo: la imagen de IA (TensorFlow) tarda varios minutos en construirse.
    gcloud builds submit "$svc" --tag "$(imagen "$svc")" --timeout=1800s --machine-type=e2-highcpu-8
  fi
}

if [[ "$BUILD_WITH" == docker ]]; then
  gcloud auth configure-docker "${REGION}-docker.pkg.dev" --quiet
fi

# SCRUM-36: sin el modelo (.keras, versionado desde el PR #22) la imagen de IA no sirve.
AI_LISTO=0
[[ -f ai-service/Dockerfile && -f ai-service/model/modelo_fatiga.keras ]] && AI_LISTO=1

for svc in "$SVC_IDENTITY" "$SVC_BUSINESS" "$SVC_GATEWAY"; do
  quiere "$svc" && construir "$svc"
done
if quiere "$SVC_AI"; then
  if [[ "$AI_LISTO" == 1 ]]; then
    construir "$SVC_AI"
  else
    echo "(SCRUM-36) falta ai-service/Dockerfile o ai-service/model/modelo_fatiga.keras: se omite."
  fi
fi

WORKER_LISTO=0
[[ -f worker/Dockerfile ]] && existe gcloud secrets describe "$SECRET_REDIS_URL" && WORKER_LISTO=1
if quiere "$SVC_WORKER"; then
  if [[ "$WORKER_LISTO" == 1 ]]; then
    construir "$SVC_WORKER"
  else
    echo "(worker) falta worker/Dockerfile o el secreto ${SECRET_REDIS_URL}: se omite."
  fi
fi

# ---------------------------------------------------------------------------
# 2. Migraciones (Cloud Run Jobs: corren una vez y terminan)
# ---------------------------------------------------------------------------
migrar() {  # servicio cuenta env secretos
  local svc="$1"
  log "Migraciones de ${svc}"
  gcloud run jobs deploy "${svc}-migrate" \
    --image "$(imagen "$svc")" \
    --region "$REGION" \
    --service-account "$2" \
    --set-cloudsql-instances "$SQL_CONNECTION" \
    --set-env-vars "$3" \
    --set-secrets "$4" \
    --command python \
    --args manage.py,migrate,--noinput \
    --max-retries 0 \
    --execute-now \
    --wait
}

if [[ "${SKIP_MIGRATIONS:-0}" != 1 ]]; then
  quiere "$SVC_IDENTITY" && migrar "$SVC_IDENTITY" "$SA_IDENTITY" "$IDENTITY_ENV" "$IDENTITY_SECRETS"
  quiere "$SVC_BUSINESS" && migrar "$SVC_BUSINESS" "$SA_BUSINESS" "$BUSINESS_ENV" "$BUSINESS_SECRETS"
fi

# ---------------------------------------------------------------------------
# 3. Servicios internos (privados: solo el gateway puede llamarlos)
# ---------------------------------------------------------------------------
desplegar_privado() {  # servicio cuenta env secretos
  local svc="$1"
  log "Cloud Run (privado): ${svc}"
  gcloud run deploy "$svc" \
    --image "$(imagen "$svc")" \
    --region "$REGION" \
    --service-account "$2" \
    --add-cloudsql-instances "$SQL_CONNECTION" \
    --set-env-vars "$3" \
    --set-secrets "$4" \
    --no-allow-unauthenticated \
    --memory 512Mi --cpu 1 \
    --min-instances 0 --max-instances 3
}

quiere "$SVC_IDENTITY" && desplegar_privado "$SVC_IDENTITY" "$SA_IDENTITY" "$IDENTITY_ENV" "$IDENTITY_SECRETS"
quiere "$SVC_BUSINESS" && desplegar_privado "$SVC_BUSINESS" "$SA_BUSINESS" "$BUSINESS_ENV" "$BUSINESS_SECRETS"

# SCRUM-36: servicio de IA (FastAPI + TensorFlow). Necesita más memoria por el modelo.
if quiere "$SVC_AI" && [[ "$AI_LISTO" == 1 ]]; then
  log "Cloud Run (privado): ${SVC_AI}"
  AI_SECRETS=""
  existe gcloud secrets describe "$SECRET_REDIS_URL" && AI_SECRETS="REDIS_URL=${SECRET_REDIS_URL}:latest"
  gcloud run deploy "$SVC_AI" \
    --image "$(imagen "$SVC_AI")" \
    --region "$REGION" \
    --service-account "$SA_AI" \
    ${AI_SECRETS:+--set-secrets "$AI_SECRETS"} \
    --no-allow-unauthenticated \
    --memory 2Gi --cpu 2 \
    --min-instances 0 --max-instances 2
fi

url_de() { gcloud run services describe "$1" --region "$REGION" --format='value(status.url)' 2>/dev/null || true; }

# Worker de Redis Streams: proceso que corre siempre (1 instancia, CPU sin pausas).
if quiere "$SVC_WORKER" && [[ "$WORKER_LISTO" == 1 ]]; then
  BUSINESS_URL_W="$(url_de "$SVC_BUSINESS")"
  gcloud run services add-iam-policy-binding "$SVC_BUSINESS" --region "$REGION" \
    --member="serviceAccount:${SA_WORKER}" --role="roles/run.invoker" >/dev/null
  log "Cloud Run (privado): ${SVC_WORKER}"
  gcloud run deploy "$SVC_WORKER" \
    --image "$(imagen "$SVC_WORKER")" \
    --region "$REGION" \
    --service-account "$SA_WORKER" \
    --set-env-vars "DJANGO_URL=${BUSINESS_URL_W}/api/incidentes/,WORKER_USE_ID_TOKEN=True,MONGO_DB=${MONGO_DB_NAME}" \
    --set-secrets "REDIS_URL=${SECRET_REDIS_URL}:latest,MONGO_URI=${SECRET_MONGO_URI}:latest,SERVICE_TOKEN=${SECRET_SERVICE_TOKEN}:latest" \
    --no-allow-unauthenticated \
    --no-cpu-throttling \
    --memory 512Mi --cpu 1 \
    --min-instances 1 --max-instances 1
fi

# ---------------------------------------------------------------------------
# 4. API Gateway (SCRUM-37): único punto de entrada público
# ---------------------------------------------------------------------------
if quiere "$SVC_GATEWAY"; then
  IDENTITY_URL="$(url_de "$SVC_IDENTITY")"
  BUSINESS_URL="$(url_de "$SVC_BUSINESS")"
  AI_URL="$(url_de "$SVC_AI")"
  if [[ -z "$IDENTITY_URL" || -z "$BUSINESS_URL" ]]; then
    echo "Primero despliega identity-service y business-service." >&2
    exit 1
  fi

  log "Permiso run.invoker para el gateway"
  for svc in "$SVC_IDENTITY" "$SVC_BUSINESS"; do
    gcloud run services add-iam-policy-binding "$svc" --region "$REGION" \
      --member="serviceAccount:${SA_GATEWAY}" --role="roles/run.invoker" >/dev/null
  done
  if [[ -n "$AI_URL" ]]; then
    gcloud run services add-iam-policy-binding "$SVC_AI" --region "$REGION" \
      --member="serviceAccount:${SA_GATEWAY}" --role="roles/run.invoker" >/dev/null
  fi

  log "Cloud Run (público): ${SVC_GATEWAY}"
  gcloud run deploy "$SVC_GATEWAY" \
    --image "$(imagen "$SVC_GATEWAY")" \
    --region "$REGION" \
    --service-account "$SA_GATEWAY" \
    --set-env-vars "DJANGO_DEBUG=False,DJANGO_ALLOWED_HOSTS=.run.app,GATEWAY_USE_ID_TOKEN=True,IDENTITY_SERVICE_URL=${IDENTITY_URL},BUSINESS_SERVICE_URL=${BUSINESS_URL},AI_SERVICE_URL=${AI_URL}" \
    --set-secrets "DJANGO_SECRET_KEY=${SECRET_DJANGO_GATEWAY}:latest" \
    --allow-unauthenticated \
    --memory 512Mi --cpu 1 \
    --min-instances 0 --max-instances 3

  GATEWAY_URL="$(url_de "$SVC_GATEWAY")"
  log "Prueba rápida"
  curl -fsS "${GATEWAY_URL}/healthz" && echo
  echo
  echo "API pública:  ${GATEWAY_URL}/api/"
  echo "Login:        POST ${GATEWAY_URL}/api/auth/login/"
  echo "Vehículos:    GET  ${GATEWAY_URL}/api/vehiculos/"
fi
