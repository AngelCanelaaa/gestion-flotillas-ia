# syntax=docker/dockerfile:1
# Imagen de producción del servicio de IA (SCRUM-36).
# El modelo (model/modelo_fatiga.keras, ~30 MB) va dentro de la imagen.
# Se puede usar otro en tiempo de ejecución con la variable MODEL_PATH.

# ---------- Etapa 1: builder ----------
# linux/amd64: Cloud Run lo usa y tensorflow-cpu no compila en Mac M (ARM).
FROM --platform=linux/amd64 python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt .
RUN pip install -r requirements.txt

# ---------- Etapa 2: runtime ----------
FROM --platform=linux/amd64 python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    PORT=8000 \
    TF_CPP_MIN_LOG_LEVEL=2

# opencv-python-headless no necesita librerías gráficas del sistema (libGL, etc.).
RUN useradd --create-home --uid 1000 appuser

WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY --chown=appuser:appuser . .

USER appuser
EXPOSE 8000

# Cloud Run indica el puerto en $PORT. Un solo worker: el modelo ocupa mucha RAM.
CMD exec uvicorn main:app --host 0.0.0.0 --port ${PORT} --workers 1
