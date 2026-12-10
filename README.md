# Cloud Execution Tracker

Proyecto final de **Infraestructuras y Servicios en la Nube** (UAX), modalidad sin ETL (apartado 2.7 del enunciado).

Es una aplicación Python, gestionada con uv, que en cada ejecución:

1. genera un identificador único (UUID) y la fecha y hora en UTC;
2. guarda un fichero JSON en **Azure Blob Storage**;
3. inserta una fila en la tabla `executions` de **Azure Database for PostgreSQL Flexible Server**.

Se ejecuta dentro de un contenedor Docker en una **máquina virtual Linux** de Azure. Toda la infraestructura está escrita en **Terraform** y se despliega con **GitHub Actions** cada vez que se fusiona un cambio en `main`.

| Integrante | Responsabilidad |
|---|---|
| Integrante 1 (JuanGH9523) | Red, VM, Blob Storage, PostgreSQL, Key Vault, identidad de la VM, cloud-init, `run-app.sh`, presupuesto |
| Integrante 2 (SANTIAGOGOMEZDIAZ) | Aplicación y uv, Docker, Container Registry, bootstrap y estado remoto, OIDC, workflows de GitHub Actions |

## Arquitectura

```
                 GitHub (repositorio público)
   PR ──► pull-request.yml: uv/ruff · docker build · fmt/validate/test · plan (environment "plan")
   main ─► deploy.yml:      checks ─► terraform apply ─► push imagen ─► Run Command en la VM
                │ OIDC (sin contraseñas)
                ▼
 ┌──────────────── Suscripción Azure for Students · denmarkeast ────────────────┐
 │ rg-cet-tfstate (bootstrap, nunca se destruye, lock CanNotDelete)             │
 │   ├─ stcettfstate…  └─ contenedor privado "tfstate"  (cet-dev.tfstate)       │
 │   └─ id-cet-github  (identidad del pipeline + 3 credenciales federadas)      │
 │                                                                               │
 │ rg-cet-dev (infraestructura principal: terraform apply / destroy)            │
 │   vnet-cet-dev ─ snet-app ─ nsg (solo 22/TCP desde allowed_ips)              │
 │        └─ vm-cet-dev (Ubuntu 24.04, B1ms, IP pública estática, identidad)    │
 │              │ docker run cet-tracker:<sha>                                   │
 │              ├─ AcrPull ───────────────► acrcetdev… (ACR Basic, sin admin)   │
 │              ├─ Key Vault Secrets User ► kv-cet-dev-… (secreto postgresql-password)
 │              ├─ Blob Data Contributor ─► stcloud… / contenedor "executions"  │
 │              └─ SSL (require) ─────────► psql-cet-dev-… / BD cloud_project   │
 │                                          (firewall: allowed_ips + IP de la VM)│
 │ Presupuesto mensual con alertas al 50/80/100 %                               │
 └───────────────────────────────────────────────────────────────────────────────┘
```

## Estructura del repositorio

```
app/                     Aplicación (app/main.py) — comando: uv run tracker
pyproject.toml, uv.lock  Proyecto uv (Python 3.13)
Dockerfile, .dockerignore
scripts/
  cloud-init.yaml.tftpl  Instala Docker, Azure CLI y psql en la VM
  run-app.sh             Lee el secreto de Key Vault, descarga la imagen y ejecuta el contenedor
terraform/
  bootstrap/             Estado remoto e identidad OIDC (se aplicó una sola vez, en local)
  modules/               network, storage, database, keyvault, compute, registry
  main.tf, registry.tf, roles.tf, budget.tf, variables.tf, outputs.tf, providers.tf
  backend.tf             Backend azurerm (Entra ID, sin claves)
  tests/                 Prueba de cableado entre módulos con providers simulados
.github/
  workflows/             pull-request.yml, deploy.yml, destroy.yml
  scripts/               Ejecución remota en la VM (Managed Run Command)
docs/                    Documentación detallada
```

## Requisitos (Windows con WSL o macOS)

Todos los comandos de este README son de bash. En Windows se ejecutan en **WSL 2 (Ubuntu)**.

| Herramienta | Windows (WSL Ubuntu) | macOS (Homebrew) |
|---|---|---|
| WSL 2 | `wsl --install -d Ubuntu` (en PowerShell) | — |
| Git | `sudo apt install -y git` | `brew install git` |
| Azure CLI | `curl -sL https://aka.ms/InstallAzureCLIDeb \| sudo bash` | `brew install azure-cli` |
| Terraform ≥ 1.6 | [repositorio APT de HashiCorp](https://developer.hashicorp.com/terraform/install) | `brew tap hashicorp/tap && brew install hashicorp/tap/terraform` |
| uv | `curl -LsSf https://astral.sh/uv/install.sh \| sh` | `brew install uv` |
| Docker | Docker Desktop con integración WSL | Docker Desktop |
| GitHub CLI (opcional) | `sudo apt install -y gh` | `brew install gh` |

## Desplegar desde cero

> Norma del proyecto: **solo GitHub Actions aplica cambios** en la infraestructura principal. En local solo se ejecuta `terraform plan`.

### 1. Bootstrap (una sola vez, el propietario de la suscripción)

Crea la cuenta del estado remoto y la identidad del pipeline. Guía completa: [docs/bootstrap.md](docs/bootstrap.md).

```bash
az login
az account set --subscription "<ID_SUSCRIPCION>"
cd terraform/bootstrap
cp terraform.tfvars.example terraform.tfvars   # completar subscription_id
terraform init
terraform plan -out=bootstrap.tfplan
terraform apply -parallelism=1 bootstrap.tfplan
terraform output
```

En este proyecto **ya está hecho**. No se repite.

### 2. Configurar GitHub

Guía completa: [docs/cicd.md](docs/cicd.md#3-configurar-github).

- **Variables del repositorio:** `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `TFSTATE_RESOURCE_GROUP`, `TFSTATE_STORAGE_ACCOUNT` (salen de `terraform output` del bootstrap).
- **Environments:** `plan` (con aprobación), `production` (solo `main`) y `destroy` (con aprobación, solo `main`).
- **Secrets de cada environment:** `TF_VAR_ALLOWED_IPS`, `TF_VAR_SSH_PUBLIC_KEY`, `TF_VAR_ADDITIONAL_SSH_PUBLIC_KEYS`, `TF_VAR_BUDGET_EMAIL`.

No hay ninguna contraseña ni clave de Azure en GitHub. La contraseña de PostgreSQL la genera Terraform y se guarda en Key Vault.

### 3. Desplegar

1. Crear una rama, hacer el cambio y abrir un PR contra `main`.
2. Un revisor aprueba el environment `plan` y comprueba el `terraform plan` en el log.
3. Se aprueba y fusiona el PR.
4. `deploy.yml` se ejecuta solo:
   - `checks`: valida Python, imagen y Terraform;
   - `terraform`: `apply` con el estado remoto;
   - `image`: publica `cet-tracker:<sha>` y `:latest` en el ACR;
   - `run`: espera a cloud-init y ejecuta `run-app.sh` en la VM mediante Run Command. Si la aplicación falla, el pipeline falla.

### 4. Comprobar el resultado

El resumen del job `run` muestra el `execution_id` y el blob creado. Para verlo directamente se entra en la VM, que ya tiene permisos y herramientas, con la clave SSH (tu IP tiene que estar en `allowed_ips`):

```bash
cd terraform
terraform init -backend-config=backend.hcl          # ver backend.hcl.example
VM_IP=$(terraform output -raw virtual_machine_public_ip)
ssh azureuser@"$VM_IP"
```

Dentro de la VM:

```bash
az login --identity --allow-no-subscriptions --output none

# Ficheros JSON en Blob Storage
az storage blob list --auth-mode login --account-name <storage_account_name> \
  --container-name executions --query "[].{blob:name, fecha:properties.creationTime}" -o table

# Filas en PostgreSQL
export PGPASSWORD=$(az keyvault secret show --vault-name <key_vault_name> \
  --name postgresql-password --query value -o tsv)
psql "host=<postgresql_fqdn> port=5432 dbname=cloud_project user=cloudadmin sslmode=require" \
  -c "SELECT execution_id, executed_at, status, blob_name FROM executions ORDER BY executed_at DESC;"
unset PGPASSWORD
```

Para ejecutar la aplicación otra vez a mano: *Actions → Deploy → Run workflow*. Como el estado no cambia, el `apply` no hace nada, se publica la imagen y se lanza una ejecución nueva.

### 5. Destruir

*Actions → Destroy → Run workflow*. Hay que escribir `destroy-cet-dev` y un revisor tiene que aprobar el environment `destroy`. Se elimina `rg-cet-dev` y el presupuesto. El estado remoto (`rg-cet-tfstate`) **no se toca**. Una vez destruido, un nuevo `Deploy` lo reconstruye todo (el Key Vault sale con otro sufijo aleatorio por el borrado temporal de Azure).

PostgreSQL Flexible se puede detener entre sesiones de trabajo para ahorrar crédito (`az postgres flexible-server stop`). Azure lo vuelve a arrancar solo a los 7 días.

## Desarrollo local

```bash
uv sync                      # instala las dependencias exactas de uv.lock
uv run tracker --dry-run     # genera el JSON sin conectarse a Azure
uv run ruff check && uv run ruff format --check
docker build -t cet-tracker:local .
docker run --rm cet-tracker:local --dry-run

cd terraform
terraform fmt -check -recursive
terraform init -backend=false && terraform validate && terraform test
```

## Seguridad: quién accede a qué

| Secreto o recurso | Dónde está | Quién o qué accede |
|---|---|---|
| Contraseña de PostgreSQL | Key Vault (`postgresql-password`) y estado de Terraform | VM (Key Vault Secrets User) y pipeline (Key Vault Secrets Officer) |
| Estado de Terraform | Contenedor privado `tfstate`, sin claves de cuenta | Pipeline y propietario (Storage Blob Data Contributor) |
| Acceso del pipeline a Azure | Credenciales federadas OIDC (sin secretos) | Jobs de los environments `plan`, `production` y `destroy` de este repositorio |
| Imágenes | ACR sin usuario administrador | Pipeline (AcrPush) y VM (AcrPull) |
| Ficheros JSON | Contenedor `executions`, sin acceso anónimo ni claves | VM (Storage Blob Data Contributor) |
| SSH a la VM | NSG: puerto 22 solo desde `allowed_ips` | Miembros del grupo con su clave pública |
| IPs y correo del grupo | Secrets de GitHub; `sensitive` en Terraform | Pipeline |

Detalle de permisos del pipeline frente a los de la aplicación: [docs/cicd.md](docs/cicd.md#4-permisos-pipeline-frente-a-aplicación).

## Documentación

- [docs/bootstrap.md](docs/bootstrap.md): bootstrap, estado remoto, bloqueo y recuperación.
- [docs/cicd.md](docs/cicd.md): workflows, OIDC, configuración de GitHub, permisos y errores habituales.
- [docs/app-docker.md](docs/app-docker.md): aplicación, uv, Docker y pruebas.
- [docs/seguridad-integracion.md](docs/seguridad-integracion.md): correcciones de seguridad de la integración.
- [docs/integracion-integrante2.md](docs/integracion-integrante2.md): contrato entre módulos y estado de las pruebas.
