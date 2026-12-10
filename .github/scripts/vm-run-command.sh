#!/usr/bin/env bash
# Ejecuta un script dentro de la VM con Azure Managed Run Command y devuelve
# su codigo de salida real (az vm run-command invoke no lo proporciona).
#
# Uso:   vm-run-command.sh <nombre-run-command> <fichero-script>
# Entorno obligatorio: RESOURCE_GROUP, VM_NAME
# Entorno opcional:    RUN_TIMEOUT_SECONDS (por defecto 1200)
#
# No requiere SSH ni abrir puertos: la orden viaja por el plano de control de
# Azure (permiso Microsoft.Compute/virtualMachines/runCommands/*).

set -euo pipefail

name="${1:?Falta el nombre del run command}"
script_file="${2:?Falta el fichero del script}"
timeout_seconds="${RUN_TIMEOUT_SECONDS:-1200}"
: "${RESOURCE_GROUP:?Falta RESOURCE_GROUP}"
: "${VM_NAME:?Falta VM_NAME}"

cleanup() {
    # Borrar el run command para no acumular recursos ni salidas antiguas.
    az vm run-command delete \
        --resource-group "$RESOURCE_GROUP" \
        --vm-name "$VM_NAME" \
        --name "$name" \
        --yes --only-show-errors >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "Ejecutando '$name' en la VM $VM_NAME (timeout ${timeout_seconds}s)..."

# Envoltorio POSIX: Run Command puede lanzar el script con /bin/sh, pero los
# scripts del proyecto usan bash. Se envia en base64 (sin problemas de comillas)
# y se ejecuta explicitamente con bash, devolviendo su codigo de salida.
payload="$(base64 -w0 "$script_file")"
remote_script="$(cat <<EOS
#!/bin/sh
f="\$(mktemp /tmp/cet-run.XXXXXX)"
echo '$payload' | base64 -d > "\$f"
bash "\$f"
rc=\$?
rm -f "\$f"
exit \$rc
EOS
)"

# Si el script falla, "create" tambien puede devolver error; el resultado real
# se lee despues del instanceView.
set +e
az vm run-command create \
    --resource-group "$RESOURCE_GROUP" \
    --vm-name "$VM_NAME" \
    --name "$name" \
    --script "$remote_script" \
    --async-execution false \
    --timeout-in-seconds "$timeout_seconds" \
    --only-show-errors \
    --output none
create_rc=$?
set -e

view="$(az vm run-command show \
    --resource-group "$RESOURCE_GROUP" \
    --vm-name "$VM_NAME" \
    --name "$name" \
    --instance-view \
    --query instanceView \
    --output json)"

state="$(jq -r '.executionState // "Unknown"' <<<"$view")"
exit_code="$(jq -r '.exitCode // "null"' <<<"$view")"

echo "----- salida de la VM (ultimos 4 KB) -----"
jq -r '.output // ""' <<<"$view"
echo "----- errores de la VM (ultimos 4 KB) -----"
jq -r '.error // ""' <<<"$view"
echo "------------------------------------------"
echo "executionState=$state exitCode=$exit_code (az create rc=$create_rc)"

if [[ "$state" != "Succeeded" || "$exit_code" != "0" ]]; then
    echo "::error::La ejecucion remota '$name' ha fallado (estado=$state, exitCode=$exit_code)"
    if [[ "$exit_code" =~ ^[0-9]+$ && "$exit_code" != "0" ]]; then
        exit "$exit_code"
    fi
    exit 1
fi
