# CI/CD con GitHub Actions y autenticación OIDC

Responsable: Integrante 2.

## 1. Workflows

| Workflow | Disparador | Qué hace | ¿Toca Azure? |
|---|---|---|---|
| `pull-request.yml` | PR contra `main` | uv (`lock --check`, ruff, `--dry-run`), build de la imagen y prueba no root, `terraform fmt -check`, `validate` (raíz y bootstrap), `terraform test` (mocks), `terraform plan` | Solo lectura (`plan -lock=false`) |
| `deploy.yml` | push a `main` y manual | `checks` → `terraform apply` → build + push a ACR → espera a cloud-init → `run-app.sh` en la VM | Sí |
| `destroy.yml` | Solo manual | Confirmación escrita + aprobación del environment `destroy` → `plan -destroy` → comprobación → `apply` | Sí (solo `rg-cet-dev` y el presupuesto) |

### Orden del despliegue y primer despliegue

```
checks ──► terraform (apply) ──► image (push) ──► run (VM)
           crea ACR, VM, BD,     la imagen se      cloud-init terminado,
           KV y roles            publica en un     run-app.sh descarga
                                 ACR que ya existe  cet-tracker:<sha> y la ejecuta
```

- La VM se crea sin necesitar la imagen (cloud-init solo instala Docker y Azure CLI).
- La imagen se publica cuando el ACR ya existe.
- La aplicación se ejecuta cuando la imagen ya existe.

No hace falta `-target` ni pasos manuales, ni siquiera la primera vez.

**Propagación de RBAC:** `AcrPush` (pipeline) y `AcrPull` / `Key Vault Secrets User` (VM) se crean en el mismo `apply`. Un rol nuevo puede tardar unos minutos en ser efectivo, por eso:
- el push reintenta 12 veces cada 30 s;
- `run-app.sh` reintenta login, Key Vault y `docker pull`;
- el módulo `keyvault` espera 120 s antes de crear el secreto.

**Ejecución en la VM sin SSH:** el NSG solo permite el puerto 22 desde las IP del grupo, así que GitHub no puede entrar por SSH (y no debe). Se usa **Azure Managed Run Command**: la orden viaja por el plano de control de Azure y la ejecuta el agente de la VM como root. `.github/scripts/vm-run-command.sh` crea el run command, espera, lee `executionState` y `exitCode`, muestra la salida y **hace fallar el job si el código no es 0**. Después lo borra.

El script que se envía es `scripts/run-app.sh` (del Integrante 1), precedido de `export` con los valores no secretos sacados de `terraform output`. La contraseña de PostgreSQL **no pasa por GitHub**: `run-app.sh` la lee de Key Vault con la identidad de la VM.

### Etiquetas de la imagen

`<acr_login_server>/cet-tracker:<sha del commit>` (es la que se ejecuta) y `:latest` (solo como referencia).

## 2. Autenticación OIDC (sin contraseñas)

GitHub emite en cada job un token firmado que dice "soy el repo X, en el contexto Y". La identidad gestionada `id-cet-github` tiene **credenciales federadas** que confían solo en estos contextos:

| Credencial | Subject | Lo usa |
|---|---|---|
| `github-pull-request` | `repo:JuanGH9523/cloud-final-project:pull_request` | `pull-request.yml` (plan) |
| `github-environment-production` | `repo:JuanGH9523/cloud-final-project:environment:production` | `deploy.yml` |
| `github-environment-destroy` | `repo:JuanGH9523/cloud-final-project:environment:destroy` | `destroy.yml` |

Azure cambia ese token por uno de Entra ID de corta duración. No hay *client secret* que pueda filtrarse ni caducar. Un fork u otro repositorio no puede usarlo, y una rama cualquiera tampoco: solo los jobs con environment `production`/`destroy` o los PR.

- **Terraform** usa OIDC directamente (`ARM_USE_OIDC=true`, `ARM_CLIENT_ID`, `ARM_TENANT_ID`, `ARM_SUBSCRIPTION_ID`), tanto para el provider como para el backend.
- **Azure CLI** (push a ACR, Run Command) usa `azure/login@v3` con `client-id`, `tenant-id` y `subscription-id`.
- Todos los jobs que piden token declaran `permissions: id-token: write`; el resto del workflow solo `contents: read`.

## 3. Configurar GitHub

Ruta: repositorio → **Settings → Secrets and variables → Actions**.

### Variables (no son secretos: son identificadores)

| Nombre | Valor |
|---|---|
| `AZURE_CLIENT_ID` | `terraform -chdir=terraform/bootstrap output -raw github_client_id` |
| `AZURE_TENANT_ID` | `... output -raw tenant_id` |
| `AZURE_SUBSCRIPTION_ID` | `... output -raw subscription_id` |
| `TFSTATE_RESOURCE_GROUP` | `... output -raw tfstate_resource_group_name` |
| `TFSTATE_STORAGE_ACCOUNT` | `... output -raw tfstate_storage_account_name` |

### Secrets

| Nombre | Ejemplo | Motivo |
|---|---|---|
| `TF_VAR_ALLOWED_IPS` | `["81.0.0.10","90.0.0.20"]` | Lista JSON de IPv4 públicas del grupo, sin `/32`. Secreto porque el repo y sus logs son públicos |
| `TF_VAR_SSH_PUBLIC_KEY` | `ssh-ed25519 AAAA... juan` | Clave **pública** del propietario |
| `TF_VAR_ADDITIONAL_SSH_PUBLIC_KEYS` | `["ssh-ed25519 AAAA... santiago"]` | Opcional. Claves públicas del resto |
| `TF_VAR_BUDGET_EMAIL` | `correo@ejemplo.com` | Alertas de presupuesto |

No hay ningún secreto de Azure ni la contraseña de PostgreSQL en GitHub.

Con GitHub CLI (desde la raíz del repo, en WSL/macOS):

```bash
B=terraform/bootstrap
gh variable set AZURE_CLIENT_ID        --body "$(terraform -chdir=$B output -raw github_client_id)"
gh variable set AZURE_TENANT_ID        --body "$(terraform -chdir=$B output -raw tenant_id)"
gh variable set AZURE_SUBSCRIPTION_ID  --body "$(terraform -chdir=$B output -raw subscription_id)"
gh variable set TFSTATE_RESOURCE_GROUP --body "$(terraform -chdir=$B output -raw tfstate_resource_group_name)"
gh variable set TFSTATE_STORAGE_ACCOUNT --body "$(terraform -chdir=$B output -raw tfstate_storage_account_name)"

gh secret set TF_VAR_ALLOWED_IPS    --body '["IP1","IP2"]'
gh secret set TF_VAR_SSH_PUBLIC_KEY < ~/.ssh/id_ed25519.pub
gh secret set TF_VAR_ADDITIONAL_SSH_PUBLIC_KEYS --body '["ssh-ed25519 AAAA... companero"]'
gh secret set TF_VAR_BUDGET_EMAIL   --body 'correo@ejemplo.com'
```

### Environments (Settings → Environments)

| Environment | Configuración |
|---|---|
| `production` | *Deployment branches and tags*: **Selected branches → `main`**. Sin revisores (el despliegue de la demo es automático) |
| `destroy` | *Required reviewers*: JuanGH9523 (y/o el compañero). *Deployment branches*: `main` |

Los nombres deben coincidir exactamente con las credenciales federadas (`production`, `destroy`).

## 4. Permisos: pipeline frente a aplicación

**Identidad del pipeline `id-cet-github`** (la crea el bootstrap):

| Rol | Ámbito | Para qué |
|---|---|---|
| Contributor | Suscripción | Crear/borrar `rg-cet-dev` y sus recursos, el presupuesto (nivel suscripción) y Run Command. No permite asignar roles ni quitar locks |
| Role Based Access Control Administrator **con condición ABAC** | Suscripción | Solo puede asignar/retirar: AcrPull, AcrPush, Storage Blob Data Contributor, Key Vault Secrets User, Key Vault Secrets Officer. No puede darse Owner |
| Storage Blob Data Contributor | Contenedor `tfstate` | Leer, escribir y bloquear el estado |
| AcrPush | ACR (lo asigna `modules/registry`) | Publicar la imagen |
| Key Vault Secrets Officer | Key Vault (lo asigna `modules/keyvault`) | Crear el secreto de PostgreSQL |

**Identidad de la VM** (SystemAssigned, la crea el Integrante 1). La usa la aplicación:

| Rol | Ámbito |
|---|---|
| AcrPull | ACR (asignado en `modules/registry`) |
| Storage Blob Data Contributor | Contenedor `executions` |
| Key Vault Secrets User | Key Vault |

La aplicación nunca recibe credenciales del pipeline, y el pipeline nunca recibe la contraseña de la base de datos.

## 5. Cómo evitar exponer secretos en los logs

- Los valores sensibles van en *secrets*, que GitHub enmascara (`***`).
- Ningún paso hace `set -x` ni imprime variables de entorno.
- La aplicación no registra la contraseña (`repr=False` en la configuración) y los errores de PostgreSQL no la incluyen.
- `run-app.sh` limpia `POSTGRES_PASSWORD` y usa un `AZURE_CONFIG_DIR` temporal.
- Recomendación pendiente para el Integrante 1: marcar `allowed_ips` y `budget_email` como `sensitive = true` en `terraform/variables.tf`. Así `terraform plan` tampoco los muestra en claro.

## 6. Errores habituales

| Error | Causa | Solución |
|---|---|---|
| `AADSTS70021: No matching federated identity record found` | El *subject* no coincide: falta `environment:` en el job, environment mal escrito o mayúsculas del repo | Revisar el nombre del environment y `github_repository` del bootstrap |
| `AADSTS700016` / `Login failed` en `azure/login` | Falta `AZURE_CLIENT_ID` o `id-token: write` | Revisar variables y `permissions` |
| `Error building ARM Config: ... OIDC` | Variables `ARM_*` vacías | Revisar Variables de GitHub |
| `AuthorizationFailed ... roleAssignments/write` con condición | Se intenta asignar un rol fuera de la lista ABAC | Añadirlo a `delegable_roles` del bootstrap y reaplicar el bootstrap |
| `unauthorized: authentication required` en el push | AcrPush recién asignado | Los reintentos lo resuelven en 1-5 min |
| Run Command `exitCode=1` en "Esperar a cloud-init" | cloud-init falló | Entrar por SSH y revisar `/var/log/cloud-init-output.log` |
| Run Command falla en `[3/5] Key Vault` | `Key Vault Secrets User` sin propagar | Relanzar el job `run` (*Re-run failed jobs*) |
| Job `terraform-plan` del PR falla en "Comprobar configuración" | Aún no se ha hecho el bootstrap o faltan variables | Completar la sección 3 |
