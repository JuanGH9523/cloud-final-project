# Integración: contrato entre Integrante 1 e Integrante 2

## Nombres exactos

| Elemento | Valor |
|---|---|
| Módulo | `terraform/modules/registry` |
| Llamada al módulo | `terraform/registry.tf` → `module "registry"` (fichero propio; no se toca `main.tf`) |
| Nombre del ACR | `acr${replace(local.prefix, "-", "")}<8 aleatorios>` → `acrcetdevxxxxxxxx` |
| SKU / admin / modo de permisos | `Basic` / `admin_enabled = false` / `LegacyRegistryPermissions` (roles clásicos AcrPull/AcrPush) |
| Outputs del módulo | `acr_id`, `acr_name`, `acr_login_server` |
| Outputs raíz (en `registry.tf`) | `acr_id`, `acr_name`, `acr_login_server` |
| AcrPull | `module.compute.virtual_machine_principal_id`, dentro de `module.registry` |
| AcrPush | `data.azurerm_client_config.current.object_id` (la identidad del pipeline, igual criterio que `module.keyvault`) |
| Imagen | `cet-tracker` |
| Etiquetas | `<sha del commit>` (la que se ejecuta) y `latest` |
| Backend | `terraform/backend.tf`: contenedor `tfstate`, clave `cet-dev.tfstate`, Entra ID |
| Grupo del bootstrap | `rg-cet-tfstate` (denmarkeast) |
| Identidad del pipeline | `id-cet-github` |
| Comando de la app | `uv run tracker` (en la imagen: `ENTRYPOINT ["tracker"]`) |

## Outputs del Integrante 1 que usa el pipeline

`resource_group_name`, `virtual_machine_name`, `key_vault_name`, `postgresql_secret_name`, `postgresql_fqdn`, `postgresql_database_name`, `postgresql_admin_username`, `storage_account_url`, `storage_container_name`. Todos existen ya en `feature/infra`. Si se renombra alguno, `deploy.yml` falla en "Leer outputs de Terraform" con un mensaje claro.

## Cómo se ejecuta `scripts/run-app.sh`

`deploy.yml` (job `run`):
1. Run Command `wait-for-vm.sh`: `cloud-init status --wait` y comprobación de `docker`, `az` y `docker info`.
2. Genera un script que empieza con `export` de las 11 variables que pide `run-app.sh` (`IMAGE_TAG` = SHA del commit, `IMAGE_NAME=cet-tracker`) más `POSTGRES_PORT=5432`, seguido del contenido de `scripts/run-app.sh` **sin modificarlo**.
3. Lo envía con Managed Run Command y ejecuta con `bash`. Si `run-app.sh` o el contenedor devuelven un código distinto de 0, el job falla.

Simulación hecha (con `az` y `docker` falsos): el script generado ejecuta `run-app.sh` completo, el contenedor recibe `POSTGRES_PASSWORD`, `POSTGRES_PORT=5432`, `POSTGRES_SSLMODE=require` y la imagen `…/cet-tracker:<sha>`.

## Cambios en ficheros del Integrante 1

| Fichero | Cambio | Motivo |
|---|---|---|
| `.gitignore` | Añadida la línea `backend.hcl` | Configuración local del backend |

Ningún otro fichero suyo se ha modificado.

## Sugerencias para el Integrante 1 (no aplicadas)

1. `sensitive = true` en `allowed_ips` y `budget_email` (`terraform/variables.tf`): el repositorio es público y los logs de `plan` también.
2. `run-app.sh`: `docker run --name cet-tracker` falla si quedó un contenedor con ese nombre (por ejemplo, tras un reinicio a mitad de una ejecución). Se puede añadir `docker rm -f cet-tracker 2>/dev/null || true` antes, o quitar `--name`.
3. El contenedor `intermediate` no es necesario en la modalidad sin ETL (no molesta).

## Pendiente de probar en Azure (requiere el bootstrap del propietario)

- [ ] Bootstrap aplicado y variables y secretos de GitHub configurados.
- [ ] PR de prueba: `terraform-plan` en verde (valida OIDC y backend).
- [ ] Primer deploy: apply, push a ACR, run en la VM.
- [ ] Fichero en `executions` y fila en `executions` (evidencias).
- [ ] Segundo push: nueva ejecución sin sobrescribir.
- [ ] Destroy y nuevo deploy seguidos (Key Vault con nombre nuevo; el estado remoto sigue).
