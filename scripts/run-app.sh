#!/usr/bin/env bash

set -euo pipefail

echo "=== CLOUD EXECUTION TRACKER ==="

# Comprobar la configuracion necesaria
required_vars=(
    ACR_NAME
    ACR_LOGIN_SERVER
    IMAGE_NAME
    IMAGE_TAG
    KEY_VAULT_NAME
    POSTGRES_SECRET_NAME
    POSTGRES_HOST
    POSTGRES_DB
    POSTGRES_USER
    AZURE_STORAGE_ACCOUNT_URL
    AZURE_STORAGE_CONTAINER
)

for variable in "${required_vars[@]}"; do
    if [[ -z "${!variable:-}" ]]; then
        echo "ERROR: Falta la variable ${variable}" >&2
        exit 1
    fi

    export "$variable"
done

# Comprobar herramientas necesarias
for command in az docker; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "ERROR: No esta instalado $command" >&2
        exit 1
    fi
done

# Comprobar que Docker esta disponible
if ! docker info >/dev/null 2>&1; then
    echo "ERROR: Docker no esta disponible" >&2
    exit 1
fi

export POSTGRES_PORT="${POSTGRES_PORT:-5432}"
export POSTGRES_SSLMODE="require"

# Directorios temporales para las credenciales
TEMP_DIR="$(mktemp -d)"
chmod 700 "$TEMP_DIR"

export AZURE_CONFIG_DIR="$TEMP_DIR/azure"
export DOCKER_CONFIG="$TEMP_DIR/docker"

mkdir -p "$AZURE_CONFIG_DIR" "$DOCKER_CONFIG"

cleanup() {
    unset POSTGRES_PASSWORD
    rm -rf "$TEMP_DIR"
}

trap cleanup EXIT

# Reintentar operaciones ante errores temporales
retry() {
    local attempt

    for attempt in {1..12}; do
        if "$@"; then
            return 0
        fi

        echo "Reintentando operacion ($attempt/12)..." >&2
        sleep 15
    done

    return 1
}

# Autenticacion mediante identidad gestionada
echo "[1/5] Autenticando identidad gestionada..."

retry az login \
    --identity \
    --allow-no-subscriptions \
    --output none

# Autenticacion en Container Registry
echo "[2/5] Autenticando en Azure Container Registry..."

retry az acr login \
    --name "$ACR_NAME" \
    --output none

# Obtener la contrasena de PostgreSQL
echo "[3/5] Recuperando secreto desde Key Vault..."

POSTGRES_PASSWORD="$(retry az keyvault secret show \
    --vault-name "$KEY_VAULT_NAME" \
    --name "$POSTGRES_SECRET_NAME" \
    --query value \
    --output tsv)"

if [[ -z "$POSTGRES_PASSWORD" ]]; then
    echo "ERROR: No se ha recuperado el secreto" >&2
    exit 1
fi

export POSTGRES_PASSWORD

# Descargar la imagen
FULL_IMAGE="${ACR_LOGIN_SERVER}/${IMAGE_NAME}:${IMAGE_TAG}"

echo "[4/5] Descargando imagen Docker..."

retry docker pull "$FULL_IMAGE"

# Ejecutar la aplicacion
echo "[5/5] Ejecutando Cloud Execution Tracker..."

docker run --rm \
    --name cet-tracker \
    --env AZURE_STORAGE_ACCOUNT_URL \
    --env AZURE_STORAGE_CONTAINER \
    --env POSTGRES_HOST \
    --env POSTGRES_PORT \
    --env POSTGRES_DB \
    --env POSTGRES_USER \
    --env POSTGRES_PASSWORD \
    --env POSTGRES_SSLMODE \
    "$FULL_IMAGE"

echo "=== EJECUCION COMPLETADA CORRECTAMENTE ==="