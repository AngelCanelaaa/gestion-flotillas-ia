# Evidencia de pruebas en la nube (SCRUM-39)

- **Fecha:** 7 de diciembre de 2026, 21:20 a 21:30 (hora del centro de México)
- **URL probada:** <https://api-gateway-866111945764.us-central1.run.app>
- **Versión desplegada:** commit `5d60cd2` de `feature/SCRUM-33-despliegue-gcp`
- **Proyecto de GCP:** `project-8dc9b090-8770-4312-9ad`, región `us-central1`

Todas las peticiones pasaron por el API Gateway, salvo el caso 10, que prueba justo lo contrario.

| # | Caso | Petición | Esperado | Obtenido | ✔ |
|---|---|---|---|---|---|
| 1 | El gateway está en línea | `GET /health` | 200 | 200 `{"status": "ok"}` | ✅ |
| 2 | Registro de administrador | `POST /api/auth/register/` | 201 | 201, usuario `demo_admin` con rol `administrador` | ✅ |
| 3 | Login | `POST /api/auth/login/` | 200 con `access` y `refresh` | 200 con los dos tokens | ✅ |
| 4 | Sin token se rechaza | `GET /api/vehiculos/` | 401 | 401 "Las credenciales de autenticación no se proveyeron." | ✅ |
| 5 | Alta de vehículo | `POST /api/vehiculos/` | 201 | 201, vehículo `JAL-34602` | ✅ |
| 6 | VIN inválido | `POST /api/vehiculos/` con VIN de 5 letras | 400 | 400 "El VIN debe tener exactamente 17 caracteres." | ✅ |
| 7 | Alta de chofer, ruta y viaje | `POST /api/choferes/`, `/api/rutas/`, `/api/viajes/` | 201 cada uno | 201, 201 y 201 (viaje Guadalajara → Jiquilpan) | ✅ |
| 8 | Alerta de fatiga | `POST /api/ia/predict` con foto de ojos cerrados | 200, `PELIGRO` | 200, `ojo_cerrado` 75 %, `nivel_alerta: PELIGRO`, 307 ms | ✅ |
| 9 | Incidente creado por el worker | `GET /api/incidentes/` | Aparece el `episodio_id` enviado | Incidente 1, `ojo_cerrado`, riesgo `critico`, creado 2 s después | ✅ |
| 10 | Servicios internos cerrados | `GET` directo a `business-service` | 403 | 403 Forbidden | ✅ |
| 11 | Despliegue automático | Push a `main` | Workflow en verde | Pendiente: faltan las variables de GitHub Actions | ⏳ |

Notas:

- Caso 8: la foto fue
  [Woman eyes closed sad.jpg](https://commons.wikimedia.org/wiki/File:Woman_eyes_closed_sad.jpg)
  de Wikimedia Commons, reducida a 300 px. Con una imagen sin cara la IA respondió `NORMAL`,
  como se espera.
- `GET /api/ia/` confirma que el modelo está cargado (`modelo_cargado: true`, exactitud de
  prueba 0.99).
- El worker arrancó, creó el grupo `worker_group` en `fatiga_stream` y pasó su prueba de salud
  en el puerto 8080 (registros de Cloud Run del servicio `worker`).
- Durante la prueba se encontró que Cloud Run reserva la ruta `/healthz` y responde 404 antes
  de llegar al contenedor; se agregó `/health` al gateway.
