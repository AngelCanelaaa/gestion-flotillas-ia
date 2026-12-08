# Validación, cierre y demo (SCRUM-39, 41 y 42)

## SCRUM-39 · Validación en la nube

Hay dos formas de probar, y las dos pasan **solo por el API Gateway**:

1. **Script rápido** (login, 401 sin token, alta de vehículo):
   ```bash
   GATEWAY_URL=https://api-gateway-866111945764.us-central1.run.app bash deploy/smoke-test.sh
   ```
2. **Postman**: importa
   [`postman/flotillas-demo.postman_collection.json`](postman/flotillas-demo.postman_collection.json),
   cambia la variable `gateway_url` y corre la colección en orden (*Run collection*).
   Guarda las variables `token`, `vehiculo_id`, `chofer_id`, `ruta_id` y `viaje_id`
   automáticamente, así que cada petición usa lo que creó la anterior.

### Casos de prueba

Resultado de la corrida del 7 de diciembre de 2026: [evidencia-pruebas.md](evidencia-pruebas.md).
Para Jira, repite los casos en Postman y toma captura de pantalla.

| # | Caso | Petición | Resultado esperado | ✔ |
|---|---|---|---|---|
| 1 | El gateway está en línea | `GET /health` | 200 `{"status": "ok"}` | |
| 2 | Registro de administrador | `POST /api/auth/register/` | 201 (o 400 si ya existe) | |
| 3 | Login | `POST /api/auth/login/` | 200 con `access` y `refresh` | |
| 4 | Sin token se rechaza | `GET /api/vehiculos/` sin `Authorization` | 401 | |
| 5 | Alta de vehículo | `POST /api/vehiculos/` | 201 | |
| 6 | VIN inválido | `POST /api/vehiculos/` con `numero_serie` de 5 letras | 400 | |
| 7 | Alta de chofer, ruta y viaje | `POST /api/choferes/`, `/api/rutas/`, `/api/viajes/` | 201 cada uno | |
| 8 | Alerta de fatiga | `POST /api/ia/predict` con foto de ojos cerrados | 200, `nivel_alerta: PELIGRO` | |
| 9 | Incidente creado por el worker | `GET /api/incidentes/` (unos segundos después) | Aparece el incidente con el `episodio_id` enviado | |
| 10 | Servicios internos cerrados | `curl` directo a la URL de `business-service` | 403 Forbidden | |
| 11 | Despliegue automático | Push a `main` | GitHub Actions → *Deploy a Cloud Run* en verde | |

Para el caso 10:
```bash
curl -i "$(gcloud run services describe business-service --region us-central1 --format='value(status.url)')/api/vehiculos/"
```

Si la IA no está desplegada todavía, los casos 8 y 9 responden 503: anótalo como pendiente
de SCRUM-36.

## SCRUM-41 · Checklist de cierre

- [ ] PR #21 mergeado a `develop` (ya incluye el #22 de SCRUM-36).
- [ ] Angel (admin del repo) guarda las 4 variables de GitHub Actions de la sección 4.5 de
      [infraestructura.md](infraestructura.md). Los valores de este proyecto:
      `GCP_PROJECT_ID=project-8dc9b090-8770-4312-9ad`, `GCP_REGION=us-central1`,
      `GCP_WIF_PROVIDER=projects/866111945764/locations/global/workloadIdentityPools/github-pool/providers/github-provider`,
      `GCP_DEPLOYER_SA=sa-github-deployer@project-8dc9b090-8770-4312-9ad.iam.gserviceaccount.com`.
- [ ] `develop` mergeado a `main` (esto dispara el despliegue automático).
- [ ] GitHub Actions en verde: *CI* en el último PR y *Deploy a Cloud Run* en `main`.
- [x] Casos 1 a 10 probados en la nube ([evidencia](evidencia-pruebas.md)). Falta el 11 (CI/CD) y las capturas.
- [x] Diagrama de arquitectura actualizado ([arquitectura-nube.md](arquitectura-nube.md)).
- [x] URL pública del gateway anotada en el README.
- [ ] En Jira, SCRUM-33 a SCRUM-42 en **Done**, cada una con el enlace a su PR o evidencia.
- [ ] Retrospectiva del sprint registrada en Jira.
- [ ] Después de la calificación: apagar Cloud SQL y el worker para no gastar crédito
      (ver [infraestructura.md](infraestructura.md), sección 5).

## SCRUM-42 · Guion de la demostración en vivo (≈10 minutos)

**Antes de empezar** (15 minutos antes):
- Abre la URL del gateway una vez para que Cloud Run "despierte" (la primera petición tarda
  unos segundos porque escala desde cero).
- Ten abiertos: Postman con la colección, la consola de GCP en Cloud Run, el repo en GitHub
  (pestaña Actions) y una foto con ojos cerrados y otra con ojos abiertos.
- Corre `smoke-test.sh` para confirmar que todo responde.

| Min | Quién | Qué se muestra | Qué se dice |
|---|---|---|---|
| 0–1 | Angel | Diapositiva del problema | La fatiga causa accidentes; las flotillas no tienen alertas tempranas. |
| 1–3 | Isamar | Diagrama de arquitectura | Cinco piezas en Cloud Run; solo el gateway es público; secretos en Secret Manager; base en Cloud SQL. |
| 3–4 | Isamar | Consola de GCP → Cloud Run | Los servicios desplegados; `business-service` es privado (mostrar el 403 con `curl`). |
| 4–6 | Isamar | Postman: login → 401 sin token → crear vehículo, chofer y viaje | El JWT lo emite identity-service y lo valida business-service a través del gateway. |
| 6–8 | Katia | Postman: enviar foto de ojos cerrados → listar incidentes | La IA detecta fatiga, publica en Redis Streams y el worker crea el incidente sin bloquear la respuesta. |
| 8–9 | Isamar | GitHub → Actions | Un push a `main` corre pruebas, construye imágenes y despliega solo. |
| 9–10 | Angel | Jira con los sprints cerrados | Metodología Scrum, lo que aprendimos y trabajo futuro. |

**Si algo falla en vivo:**
- Petición lenta o 503 al inicio: es el arranque en frío; repetirla.
- La IA no detecta la cara: usar la foto de respaldo, o mostrar el incidente creado en el ensayo.
- Sin internet: mostrar las capturas de los casos de prueba.

**Preguntas que el profesor podría hacer:**
- *¿Por qué Cloud Run y no una máquina virtual?* Escala a cero (no cuesta cuando no se usa),
  despliegue por contenedor, HTTPS incluido y cada microservicio se despliega por separado.
- *¿Cómo protegen los servicios internos?* Son privados (`--no-allow-unauthenticated`); solo
  la cuenta de servicio del gateway tiene el rol `run.invoker`. Además, el JWT del usuario.
- *¿Dónde están las contraseñas?* En Secret Manager; cada servicio solo puede leer las suyas.
- *¿Por qué Mongo y Redis fuera de GCP?* No hay versiones gratuitas dentro de GCP; Atlas M0 y
  Upstash son gratis y se conectan igual con su URL guardada en Secret Manager.
- *¿Qué pasa si se cae Redis?* La IA sigue respondiendo al conductor; el evento no se publica y
  queda en el log.
