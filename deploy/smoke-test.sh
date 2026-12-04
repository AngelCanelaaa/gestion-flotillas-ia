#!/usr/bin/env bash
# shellcheck disable=SC2015  # ok() nunca falla, así que "A && ok || fallo" es seguro
# SCRUM-39: prueba rápida del sistema desplegado, todo a través del API Gateway.
#
# Uso:
#   GATEWAY_URL=https://api-gateway-xxxx.run.app bash deploy/smoke-test.sh
#   GATEWAY_URL=http://localhost:8080 bash deploy/smoke-test.sh   # contra docker local
#
# Crea un usuario administrador de prueba (si no existe), hace login, verifica que
# sin token se rechace la petición y registra un vehículo.

set -euo pipefail
: "${GATEWAY_URL:?Define GATEWAY_URL}"
GATEWAY_URL="${GATEWAY_URL%/}"
USUARIO="${SMOKE_USER:-smoke_admin}"
PASSWORD="${SMOKE_PASSWORD:-Smoke#Flotilla2026}"
PLACA="SMK-$(date +%H%M%S)"
VIN="$(python3 -c 'import random,string;print("".join(random.choices(string.ascii_uppercase+string.digits,k=17)))')"

ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
fallo(){ printf '  \033[31m✘\033[0m %s\n' "$*"; exit 1; }
json() { python3 -c "import sys,json;print(json.load(sys.stdin)$1)"; }

echo "Probando ${GATEWAY_URL}"

curl -fsS "${GATEWAY_URL}/healthz" >/dev/null && ok "gateway responde /healthz" || fallo "gateway no responde"

curl -sS -o /dev/null -X POST "${GATEWAY_URL}/api/auth/register/" -H 'Content-Type: application/json' \
  -d "{\"username\":\"${USUARIO}\",\"email\":\"${USUARIO}@example.com\",\"password\":\"${PASSWORD}\",\"rol\":\"administrador\"}"
ok "registro de usuario (o ya existía)"

TOKEN="$(curl -fsS -X POST "${GATEWAY_URL}/api/auth/login/" -H 'Content-Type: application/json' \
  -d "{\"username\":\"${USUARIO}\",\"password\":\"${PASSWORD}\"}" | json '["access"]')" \
  && ok "login devuelve JWT" || fallo "login falló"

CODE="$(curl -sS -o /dev/null -w '%{http_code}' "${GATEWAY_URL}/api/vehiculos/")"
[[ "$CODE" == 401 ]] && ok "sin token -> 401" || fallo "sin token devolvió ${CODE} (se esperaba 401)"

ID="$(curl -fsS -X POST "${GATEWAY_URL}/api/vehiculos/" -H "Authorization: Bearer ${TOKEN}" -H 'Content-Type: application/json' \
  -d "{\"numero_serie\":\"${VIN}\",\"placa\":\"${PLACA}\",\"marca\":\"Prueba\",\"modelo\":\"Nube\",\"capacidad\":500,\"odometro_km\":0}" \
  | json '["id"]')" && ok "vehículo ${PLACA} creado (id ${ID})" || fallo "no se pudo crear el vehículo"

curl -fsS "${GATEWAY_URL}/api/vehiculos/${ID}/" -H "Authorization: Bearer ${TOKEN}" >/dev/null \
  && ok "vehículo consultado con JWT" || fallo "no se pudo consultar el vehículo"

echo "Todo bien ✅"
