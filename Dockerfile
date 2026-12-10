# syntax=docker/dockerfile:1

# Cloud Execution Tracker - imagen de la aplicacion
# Construccion en dos etapas:
#   1) builder: instala las dependencias exactas de uv.lock en un entorno virtual.
#   2) runtime: copia solo el entorno virtual a una imagen limpia, sin uv ni cache.

ARG PYTHON_IMAGE=python:3.13-slim-trixie
ARG UV_IMAGE=ghcr.io/astral-sh/uv:0.13.14

FROM ${UV_IMAGE} AS uv

# ---------------------------------------------------------------------------
FROM ${PYTHON_IMAGE} AS builder

COPY --from=uv /uv /usr/local/bin/uv

# Compilar a bytecode, copiar (no enlazar) ficheros y usar el Python de la imagen.
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/app/.venv

WORKDIR /app

# 1) Solo dependencias: esta capa se reutiliza mientras no cambie uv.lock.
COPY pyproject.toml uv.lock README.md ./
RUN uv sync --locked --no-dev --no-install-project

# 2) Codigo de la aplicacion. --no-editable copia el paquete dentro del venv.
COPY app ./app
RUN uv sync --locked --no-dev --no-editable

# ---------------------------------------------------------------------------
FROM ${PYTHON_IMAGE} AS runtime

LABEL org.opencontainers.image.title="cet-tracker" \
      org.opencontainers.image.description="Cloud Execution Tracker: JSON en Azure Blob Storage y fila en PostgreSQL" \
      org.opencontainers.image.source="https://github.com/JuanGH9523/cloud-final-project"

# Usuario sin privilegios con UID fijo.
RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

COPY --from=builder --chown=root:root /app/.venv /app/.venv

ENV PATH="/app/.venv/bin:${PATH}" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /app
USER 10001:10001

# Forma "exec": Python es el PID 1 y recibe directamente SIGTERM/SIGINT,
# y el codigo de salida del contenedor es el de la aplicacion.
ENTRYPOINT ["tracker"]
