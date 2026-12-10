#!/usr/bin/env bash
# Se ejecuta DENTRO de la VM: espera a que termine cloud-init y comprueba que
# Docker y Azure CLI estan listos antes de lanzar run-app.sh.
set -uo pipefail

echo "Esperando a que termine cloud-init..."
cloud-init status --wait --long
rc=$?
# 0 = correcto, 2 = terminado con avisos recuperables, 1 = error.
if [[ $rc -eq 1 ]]; then
    echo "ERROR: cloud-init ha terminado con errores" >&2
    exit 1
fi

for command in docker az; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "ERROR: $command no esta instalado" >&2
        exit 1
    fi
done

if ! docker info >/dev/null 2>&1; then
    echo "ERROR: el demonio de Docker no responde" >&2
    exit 1
fi

# La consulta JMESPath va entre comillas simples fuera de la cadena del echo:
# dentro de "..." las comillas escapadas llegaban literales a --query.
az_cli_version="$(az version --query '"azure-cli"' --output tsv 2>/dev/null || echo desconocida)"
echo "VM lista: $(docker --version) | Azure CLI ${az_cli_version}"
