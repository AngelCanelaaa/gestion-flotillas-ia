# syntax=docker/dockerfile:1
# Imagen de producción de business-service (SCRUM-33).
# Etapa 1 instala las dependencias; etapa 2 solo copia lo necesario para correr.

# ---------- Etapa 1: builder ----------
FROM python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt .
RUN pip install -r requirements.txt

# ---------- Etapa 2: runtime ----------
FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    PORT=8000

# Usuario sin privilegios: el contenedor no corre como root.
RUN useradd --create-home --uid 1000 appuser
WORKDIR /app

COPY --from=builder /opt/venv /opt/venv
COPY --chown=appuser:appuser . .

# Archivos estáticos (admin y Swagger) servidos por WhiteNoise.
# Las variables de BD son de relleno: collectstatic no se conecta a la base.
RUN POSTGRES_USER=build POSTGRES_PASSWORD=build POSTGRES_HOST=localhost POSTGRES_PORT=5432 \
    python manage.py collectstatic --noinput \
 && chown -R appuser:appuser /app/staticfiles

USER appuser
EXPOSE 8000

# Cloud Run indica el puerto en $PORT. gunicorn reemplaza a "manage.py runserver".
CMD exec gunicorn core.wsgi:application \
    --bind 0.0.0.0:${PORT} \
    --workers ${GUNICORN_WORKERS:-2} \
    --threads ${GUNICORN_THREADS:-4} \
    --timeout ${GUNICORN_TIMEOUT:-60} \
    --access-logfile - \
    --error-logfile -
