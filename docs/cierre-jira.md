# Comentarios para cerrar SCRUM-33 a 42 en Jira

Pega cada comentario en su tarjeta y muévela a **Done**. Todo está en el PR #21
(rama `feature/SCRUM-33-despliegue-gcp`, que ya incluye el PR #22).

**SCRUM-33 · Preparar el código para la nube**
Dockerfiles de producción (multi-etapa, gunicorn/uvicorn en `$PORT`), configuración por
variables de entorno y `DJANGO_ALLOWED_HOSTS` para `.run.app`. Ver `docs/infraestructura.md`,
sección 2.

**SCRUM-34 · Infraestructura base en GCP**
Con `deploy/01-setup-gcp.sh`: APIs, Artifact Registry `flotillas`, Cloud SQL PostgreSQL 15
(`flotillas-pg`, bases `identity_db` y `flotillas_db`), una cuenta de servicio por
microservicio y 8 secretos en Secret Manager (cada servicio lee solo los suyos). MongoDB en
Atlas M0 y Redis en Upstash, gratis.

**SCRUM-35 · Despliegue en Cloud Run**
Con `deploy/02-deploy.sh`: imágenes construidas con Cloud Build, migraciones como Cloud Run
Jobs y los servicios identity, business, ai-service, worker y api-gateway desplegados en
`us-central1`.

**SCRUM-36 · Servicio de IA y worker en la nube**
ai-service (FastAPI + TensorFlow, modelo `modelo_fatiga.keras`) privado con 2 GiB. Worker de
Redis Streams con 1 instancia siempre encendida; llama a business-service con ID token y
`X-Service-Token`. Probado: foto de ojos cerrados → `PELIGRO` → incidente creado.

**SCRUM-37 · API Gateway como único punto público**
Solo `api-gateway` acepta tráfico público. Los demás servicios son privados y solo la cuenta
del gateway (y la del worker para business) tiene `run.invoker`. Probado: llamada directa a
business-service → 403.

**SCRUM-38 · CI/CD con GitHub Actions**
`ci.yml` corre pruebas en cada PR (en verde). `deploy.yml` despliega al hacer push a `main`
usando Workload Identity Federation, sin llaves JSON (`deploy/03-setup-github-cicd.sh`, ya
ejecutado). Falta que Angel guarde las 4 variables del repo (ver `docs/demo-y-cierre.md`).

**SCRUM-39 · Validación en la nube**
10 de 11 casos en verde el 7/12/2026; el 11 (despliegue automático) depende de SCRUM-38.
Evidencia: `docs/evidencia-pruebas.md`. URL: https://api-gateway-866111945764.us-central1.run.app/api/

**SCRUM-40 · Diagrama de arquitectura final**
`docs/arquitectura-nube.md` (Mermaid; se puede exportar a PNG en mermaid.live).

**SCRUM-41 · Cierre del sprint**
Checklist en `docs/demo-y-cierre.md`. Alerta de presupuesto de 600 MXN al mes con avisos
al 50, 90 y 100 %.

**SCRUM-42 · Demostración en vivo**
Guion de 10 minutos, preguntas probables y plan B en `docs/demo-y-cierre.md`. Colección de
Postman en `docs/postman/`.
