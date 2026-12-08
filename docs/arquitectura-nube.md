# Arquitectura final en la nube (SCRUM-40)

El diagrama está en formato Mermaid: GitHub lo dibuja solo al abrir este archivo y se puede
editar como texto. Para sacar una imagen (PNG/SVG) o pasarlo a draw.io, pégalo en
[mermaid.live](https://mermaid.live) o en draw.io con *Arrange → Insert → Advanced → Mermaid*.

```mermaid
flowchart LR
    subgraph Clientes
        WEB["Panel web / Postman<br/>(administrador)"]
        APP["App del conductor<br/>(cámara, cada 800 ms)"]
    end

    subgraph GH["GitHub"]
        REPO["Repo gestion-flotillas-ia"]
        GHA["GitHub Actions<br/>ci.yml · deploy.yml"]
    end

    subgraph GCP["Google Cloud · us-central1"]
        AR[("Artifact Registry<br/>imágenes Docker")]
        SM[["Secret Manager<br/>claves Django, JWT,<br/>BD, Mongo, Redis"]]

        subgraph RUN["Cloud Run"]
            GW["api-gateway<br/>PÚBLICO"]
            ID["identity-service<br/>privado"]
            BS["business-service<br/>privado"]
            AI["ai-service<br/>privado · SCRUM-36"]
            JOBS["Jobs de migración"]
        end

        SQL[("Cloud SQL · PostgreSQL 15<br/>identity_db · flotillas_db")]
    end

    subgraph EXT["Servicios gestionados externos"]
        MONGO[("MongoDB Atlas M0<br/>detecciones")]
        REDIS[("Redis Cloud / Upstash<br/>Redis Streams")]
    end

    WEB -- "HTTPS + JWT" --> GW
    APP -- "HTTPS + JWT" --> GW
    GW -- "/api/auth/*<br/>ID token" --> ID
    GW -- "/api/*<br/>ID token" --> BS
    GW -- "/api/ia/*<br/>ID token" --> AI

    ID --> SQL
    BS --> SQL
    JOBS --> SQL
    BS --> MONGO
    AI -- "XADD evento fatiga" --> REDIS
    REDIS -- "XREADGROUP (worker)" --> BS

    SM -. "secretos en variables de entorno" .-> RUN

    REPO --> GHA
    GHA -- "docker push" --> AR
    GHA -- "gcloud run deploy<br/>(Workload Identity)" --> RUN
    AR -. "imagen" .-> RUN
```

## Cómo leerlo

1. **Un solo punto de entrada.** Todo el tráfico de internet llega a `api-gateway`. Los demás
   servicios de Cloud Run son privados: Cloud Run rechaza (403) cualquier petición que no venga
   firmada por la cuenta de servicio del gateway.
2. **Dos capas de seguridad.** El ID token de Google (cabecera `X-Serverless-Authorization`)
   prueba que la petición viene del gateway; el JWT del usuario (cabecera `Authorization`)
   prueba quién es el usuario y su rol.
3. **Base de datos por servicio.** identity y business comparten la instancia de Cloud SQL pero
   cada uno tiene su propia base (`identity_db`, `flotillas_db`). Se conectan por el socket de
   Cloud SQL, sin IP pública abierta.
4. **Asíncrono IA → Negocio.** El servicio de IA publica episodios de fatiga en Redis Streams y
   el worker de business-service los consume para crear incidentes (Entregable 4).
5. **Sin secretos en el código.** Todas las contraseñas y claves salen de Secret Manager.
6. **Despliegue automático.** Un push a `main` dispara GitHub Actions, que construye las
   imágenes, las sube a Artifact Registry, corre migraciones y despliega en Cloud Run.

Detalle de cada pieza y cómo crearla: [infraestructura.md](infraestructura.md).
