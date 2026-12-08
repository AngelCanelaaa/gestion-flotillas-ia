#!/usr/bin/env bash
# SCRUM-38: permite que GitHub Actions despliegue en GCP sin guardar llaves JSON.
#
# Usa Workload Identity Federation: GitHub presenta un token OIDC firmado y GCP
# lo cambia por credenciales temporales de la cuenta sa-github-deployer, pero
# solo si el token viene del repositorio GITHUB_REPO.
#
# Uso:
#   PROJECT_ID=mi-proyecto bash deploy/03-setup-github-cicd.sh
# Al final imprime los valores que hay que guardar en GitHub
# (Settings > Secrets and variables > Actions > Variables).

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
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
POOL="github-pool"
PROVIDER="github-provider"

log "Cuenta de servicio del pipeline"
if ! existe gcloud iam service-accounts describe "$SA_DEPLOYER"; then
  gcloud iam service-accounts create sa-github-deployer --display-name="GitHub Actions deployer"
fi

# Lo mínimo para: subir imágenes, desplegar Cloud Run (servicios y jobs),
# usar las cuentas de servicio de cada microservicio y leer el nombre de los secretos.
for role in roles/run.admin roles/artifactregistry.writer roles/iam.serviceAccountUser roles/secretmanager.viewer; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${SA_DEPLOYER}" --role="$role" --condition=None >/dev/null
done

log "Workload Identity Pool y Provider"
if ! existe gcloud iam workload-identity-pools describe "$POOL" --location=global; then
  gcloud iam workload-identity-pools create "$POOL" --location=global --display-name="GitHub Actions"
fi
if ! existe gcloud iam workload-identity-pools providers describe "$PROVIDER" --location=global --workload-identity-pool="$POOL"; then
  gcloud iam workload-identity-pools providers create-oidc "$PROVIDER" \
    --location=global \
    --workload-identity-pool="$POOL" \
    --display-name="GitHub" \
    --issuer-uri="https://token.actions.githubusercontent.com" \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref" \
    --attribute-condition="assertion.repository == '${GITHUB_REPO}'"
fi

gcloud iam service-accounts add-iam-policy-binding "$SA_DEPLOYER" \
  --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/attribute.repository/${GITHUB_REPO}" >/dev/null

log "Guarda estas variables en GitHub (Settings > Secrets and variables > Actions > Variables):"
echo "GCP_PROJECT_ID=${PROJECT_ID}"
echo "GCP_REGION=${REGION}"
echo "GCP_WIF_PROVIDER=projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/providers/${PROVIDER}"
echo "GCP_DEPLOYER_SA=${SA_DEPLOYER}"
