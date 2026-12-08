# Infraestructura en Google Cloud (SCRUM-33 a 38)

Esta guía explica **qué** se despliega en Google Cloud, **por qué** se eligió cada pieza
y **cómo** reproducirlo paso a paso. Todo está automatizado en la carpeta [`deploy/`](../deploy);
los comandos de abajo son los mismos que corren los scripts.

El diagrama de la arquitectura está en [arquitectura-nube.md](arquitectura-nube.md).

## 1. Resumen

| Pieza | Servicio de GCP | Para qué |
|---|---|---|
| Imágenes Docker | **Artifact Registry** (`flotillas`) | Guardar las imágenes de cada microservicio |
| `api-gateway` | **Cloud Run** (público) | Único punto de entrada a internet |
| `identity-service` | **Cloud Run** (privado) | Registro, login y emisión de JWT |
| `business-service` | **Cloud Run** (privado) | Vehículos, choferes, rutas, viajes, incidentes |
| `ai-service` | **Cloud Run** (privado) | Detección de fatiga (SCRUM-36, cuando el código esté en `develop`) |
| Migraciones | **Cloud Run Jobs** | Corren `manage.py migrate` antes de cada despliegue |
| PostgreSQL | **Cloud SQL** (PostgreSQL 15, `db-f1-micro`) | Bases `identity_db` y `flotillas_db` |
| Contraseñas y claves | **Secret Manager** | Ningún secreto vive en el repo ni en `.env` |
| MongoDB | **MongoDB Atlas M0** (externo, gratis) | Detecciones de fatiga (documentos) |
| Redis Streams | **Redis Cloud / Upstash** (externo, gratis) | Mensajería IA → Negocio |
| CI/CD | **GitHub Actions** + Workload Identity Federation | Pruebas en cada PR y despliegue al hacer push a `main` |

> **¿Por qué Mongo y Redis fuera de GCP?** GCP no tiene un MongoDB administrado gratuito, y
> Memorystore (Redis) cuesta ~35 USD/mes y necesita una red VPC. Para un proyecto escolar,
> Atlas M0 y Redis Cloud/Upstash dan lo mismo gratis. Su URL de conexión se guarda en
> Secret Manager igual que cualquier otro secreto.

## 2. Cambios en el código para la nube (SCRUM-33)

- **Dockerfiles multi-stage**: la etapa `builder` instala las dependencias en un entorno
  virtual; la etapa final solo copia ese entorno y el código. Ya no se instalan `gcc` ni
  `libpq-dev` (no hacen falta con `psycopg2-binary`), así que las imágenes pesan menos.
- **gunicorn** reemplaza a `manage.py runserver` (que Django advierte que no es para producción).
  Escucha en `$PORT`, que es el puerto que Cloud Run le asigna.
- El contenedor corre con un **usuario sin privilegios** (`appuser`), no como root.
- **WhiteNoise** sirve los archivos estáticos del admin y de Swagger.
- `settings.py` ahora lee de variables de entorno, con los mismos valores de antes como
  respaldo, así que `docker compose up` sigue funcionando igual en local:

| Variable | Servicio | Valor en la nube |
|---|---|---|
| `DJANGO_SECRET_KEY` | los 3 | Secret Manager |
| `DJANGO_DEBUG` | los 3 | `False` |
| `DJANGO_ALLOWED_HOSTS` | los 3 | `.run.app` |
| `JWT_SIGNING_KEY` | identity, business | Secret Manager (**la misma** en ambos) |
| `POSTGRES_DB/USER/HOST/PORT` | identity, business | `POSTGRES_HOST=/cloudsql/<conexión>` (socket de Cloud SQL) |
| `POSTGRES_PASSWORD` | identity, business | Secret Manager |
| `MONGO_URI` | business | Secret Manager |
| `IDENTITY_SERVICE_URL`, `BUSINESS_SERVICE_URL`, `AI_SERVICE_URL` | gateway | URLs `https://…run.app` de cada servicio |
| `GATEWAY_USE_ID_TOKEN` | gateway | `True` |

> **Importante sobre JWT:** `identity-service` firma los tokens y `business-service` los
> valida. Por eso ambos deben usar la misma `JWT_SIGNING_KEY`. Antes funcionaba solo porque
> los dos `settings.py` tenían el mismo `SECRET_KEY` escrito a mano.

## 3. Requisitos previos

1. Una cuenta de Google Cloud con facturación activa (la prueba gratuita da 300 USD de crédito).
2. Un proyecto creado en la consola, por ejemplo `flotillas-ia-2026`.
3. [Google Cloud CLI](https://cloud.google.com/sdk/docs/install) instalado y autenticado:
   ```bash
   gcloud auth login
   gcloud config set project flotillas-ia-2026
   ```
4. Un cluster **M0 gratis** en [MongoDB Atlas](https://www.mongodb.com/cloud/atlas/register),
   con un usuario de base de datos y, en *Network Access*, la IP `0.0.0.0/0`
   (Cloud Run no tiene IP fija). Copia el *connection string* `mongodb+srv://…`.
5. (Para SCRUM-36) Una base Redis gratis en [Upstash](https://console.upstash.com) (la que usamos:
   región *GCP · Iowa us-central1*, plan *Free*) o en Redis Cloud. Copia la URL `rediss://…`.
   El plan gratis de Upstash da 500 mil comandos al mes; por eso el worker espera 30 s en cada
   lectura (`REDIS_BLOCK_MS`).

## 4. Paso a paso

Todos los comandos se corren desde la raíz del repositorio. En Windows, usa **Git Bash** o
**Cloud Shell** (la terminal que trae la consola de GCP, que ya tiene `gcloud`).

### 4.1 Infraestructura base (SCRUM-34)

```bash
PROJECT_ID=flotillas-ia-2026 bash deploy/01-setup-gcp.sh
```

El script:

1. Habilita las APIs: Cloud Run, Artifact Registry, Cloud Build, Cloud SQL Admin,
   Secret Manager e IAM.
2. Crea el repositorio Docker `flotillas` en Artifact Registry (`us-central1`).
3. Crea una cuenta de servicio por microservicio (`sa-identity`, `sa-business`,
   `sa-gateway`, `sa-ai-service`, `sa-worker`).
4. Crea los secretos en Secret Manager. Las claves de Django, la de JWT y la contraseña de
   la base se **generan al azar**; el `MONGO_URI` y el `REDIS_URL` te los pide en pantalla
   (no se ven al escribirlos).
5. Da a cada cuenta de servicio permiso de leer **solo sus** secretos.
6. Crea la instancia de Cloud SQL `flotillas-pg` (PostgreSQL 15, `db-f1-micro`, 10 GB),
   las bases `identity_db` y `flotillas_db`, y el usuario `flotillas_app`.
   Esto tarda unos 10 minutos.
7. Da el rol `Cloud SQL Client` a identity y business.

Se puede correr otra vez sin problema: lo que ya existe se salta.

**Equivalente en la consola web** (por si el profesor pide capturas):
- *Artifact Registry → Crear repositorio* → formato Docker, región `us-central1`.
- *SQL → Crear instancia → PostgreSQL* → edición Enterprise, versión 15, máquina
  *Shared core / db-f1-micro*. Luego en *Bases de datos* crea `identity_db` y `flotillas_db`,
  y en *Usuarios* crea `flotillas_app`.
- *Security → Secret Manager → Crear secreto* para cada uno de la tabla de la sección 2.

### 4.2 Desplegar en Cloud Run (SCRUM-35 y 37)

```bash
PROJECT_ID=flotillas-ia-2026 bash deploy/02-deploy.sh
```

El script:

1. Construye las imágenes con **Cloud Build** (no necesitas Docker instalado) y las sube a
   `us-central1-docker.pkg.dev/<proyecto>/flotillas/<servicio>:<commit>`.
2. Corre las migraciones de identity y business como **Cloud Run Jobs**
   (`identity-service-migrate`, `business-service-migrate`).
3. Despliega `identity-service` y `business-service` con `--no-allow-unauthenticated`:
   **nadie desde internet puede llamarlos directamente**.
4. Le da a `sa-gateway` el rol `Cloud Run Invoker` sobre esos dos servicios.
5. Despliega `api-gateway` con `--allow-unauthenticated` y le pasa las URLs de los otros
   servicios. Al final imprime la URL pública.

### 4.3 Cómo protege el API Gateway a los servicios internos (SCRUM-37)

```
Cliente ──HTTPS──▶ api-gateway (público)
                     │  Authorization: Bearer <JWT del usuario>      (se reenvía tal cual)
                     │  X-Serverless-Authorization: Bearer <ID token de sa-gateway>
                     ▼
               identity-service / business-service (privados)
```

- Cloud Run revisa `X-Serverless-Authorization`: solo deja pasar peticiones firmadas por una
  cuenta con permiso `run.invoker`, o sea, el gateway.
- La cabecera `Authorization` queda libre para el JWT del usuario, que business-service sigue
  validando igual que en local.
- Si alguien intenta abrir la URL de `business-service` directo, recibe **403 Forbidden**.

Se reutiliza el gateway en Python/Django que ya estaba programado (SCRUM-24). La alternativa
sería el producto *API Gateway* de Google (configuración OpenAPI), pero duplicaría el
enrutamiento que ya hace nuestro gateway.

### 4.4 Validar (SCRUM-39)

```bash
GATEWAY_URL=https://api-gateway-xxxxx-uc.a.run.app bash deploy/smoke-test.sh
```

Registra un usuario administrador de prueba, hace login, comprueba que sin token responde 401
y crea un vehículo. También funciona en local contra `http://localhost:8080`.

Comprobar que los servicios internos están cerrados:

```bash
curl -i "$(gcloud run services describe business-service --region us-central1 --format='value(status.url)')/api/vehiculos/"
# HTTP/2 403
```

### 4.5 CI/CD con GitHub Actions (SCRUM-38)

Hay dos workflows en `.github/workflows/`:

| Workflow | Cuándo corre | Qué hace |
|---|---|---|
| `ci.yml` | PR hacia `develop`/`main`, push a `develop` | Pruebas de Django con PostgreSQL, `makemigrations --check` y construcción de las imágenes |
| `deploy.yml` | Push a `main` (o manual) | Construye, sube y despliega todo con `deploy/02-deploy.sh` |

Para activar el despliegue automático (una sola vez):

```bash
PROJECT_ID=flotillas-ia-2026 bash deploy/03-setup-github-cicd.sh
```

Configura **Workload Identity Federation**: GitHub se identifica con un token temporal y no hay
que guardar ninguna llave JSON en GitHub. Solo acepta tokens del repositorio
`AngelCanelaaa/gestion-flotillas-ia`. Al final imprime cuatro valores que se guardan en
GitHub → *Settings → Secrets and variables → Actions → Variables*:
`GCP_PROJECT_ID`, `GCP_REGION`, `GCP_WIF_PROVIDER`, `GCP_DEPLOYER_SA`.

Mientras esas variables no existan, `deploy.yml` se salta solo (no marca error).

### 4.6 Servicio de IA y worker (SCRUM-36)

El código para la nube del servicio de IA y del worker va en el PR #22
(`feature/SCRUM-36-ia-cloud-run`): Redis por `REDIS_URL`, puerto `$PORT`, rutas bajo
`/api/ia/`, worker en su propia carpeta `worker/` y token de servicio para crear incidentes.

Lo que hacen los scripts:

| Pieza | Cuándo se despliega | Cómo |
|---|---|---|
| `ai-service` | Si existen `ai-service/Dockerfile` **y** `ai-service/model/modelo_fatiga.keras` | Privado, 2 GiB de RAM, lee `redis-url` |
| `worker` | Si existen `worker/Dockerfile` **y** el secreto `redis-url` | Privado, 1 instancia siempre encendida (`--min-instances 1 --no-cpu-throttling`) |

- El modelo `ai-service/model/modelo_fatiga.keras` (30 MB) está versionado en git desde el
  PR #22, así que la imagen de IA se construye sin pasos manuales.
- El worker llama a business-service (privado) con un ID token de Google, y además manda
  `X-Service-Token` con el secreto `service-token`. Así `IncidenteViewSet` ya no necesita
  `AllowAny`.
- El gateway enruta `/api/ia/...` al servicio de IA. Si no está desplegado, responde 503.
- Costo: el worker siempre encendido usa más que la capa gratis de Cloud Run
  (unos 10 a 15 USD al mes, cubiertos por el crédito de prueba). Si no se está usando, se
  puede apagar con `gcloud run services update worker --min-instances 0 --region us-central1`.

## 5. Costos estimados

| Recurso | Costo aproximado |
|---|---|
| Cloud Run (escala a 0 cuando no se usa) | Dentro de la capa gratuita |
| Artifact Registry | 0.5 GB gratis; después ~0.10 USD/GB al mes |
| Cloud SQL `db-f1-micro` | ~9 a 10 USD/mes (cubierto por el crédito de prueba) |
| Secret Manager | Prácticamente 0 |
| MongoDB Atlas M0, Redis Cloud/Upstash | Gratis |

Para no gastar crédito cuando no se use: `gcloud sql instances patch flotillas-pg --activation-policy=NEVER`
(y `ALWAYS` para volver a encenderla).

## 6. Problemas comunes

| Síntoma | Causa probable |
|---|---|
| `PERMISSION_DENIED` al construir con Cloud Build | La cuenta de Cloud Build no puede escribir en Artifact Registry. Dale `roles/artifactregistry.writer` a `<número>-compute@developer.gserviceaccount.com`. |
| Login funciona pero `/api/vehiculos/` da 401 con token | `JWT_SIGNING_KEY` distinta entre identity y business. |
| 400 Bad Request en todas las rutas | `DJANGO_ALLOWED_HOSTS` no incluye el dominio (por defecto `.run.app`). |
| El gateway responde 403 al llamar a un servicio | Falta el rol `run.invoker` para `sa-gateway` en ese servicio. |
| `could not connect to server` en el job de migraciones | Falta `--set-cloudsql-instances` o el rol `Cloud SQL Client`. |
| `/healthz` responde 404 con una página de Google | Cloud Run reserva esa ruta. Usa `/health`. |
