# Bootstrap de Terraform y estado remoto

Responsable: Integrante 2. Ejecuta el bootstrap: **el propietario de la suscripción** (JuanGH9523), una sola vez.

> **Estado actual:** el bootstrap ya está aplicado (13 recursos en `rg-cet-tfstate`, región `denmarkeast`). **No hay que repetirlo.** El propietario guarda una copia privada de su estado local fuera del repositorio. Esta guía sirve para entender el proceso y para reconstruirlo desde cero si alguna vez hiciera falta.

## 1. Qué es y por qué existe

Terraform guarda en un fichero de estado (`.tfstate`) qué recursos ha creado. En este proyecto el estado se guarda en una cuenta de Azure Storage, pero esa cuenta no puede crearla la misma configuración que la usa: Terraform necesita el backend **antes** de crear nada. Por eso hay dos configuraciones separadas:

| Carpeta | Qué crea | Estado | Quién lo aplica |
|---|---|---|---|
| `terraform/bootstrap/` | `rg-cet-tfstate`, cuenta `stcettfstate<sufijo>`, contenedor `tfstate`, identidad `id-cet-github` con 3 credenciales OIDC (`plan`, `production`, `destroy`) y sus permisos | Local (`terraform.tfstate`, fuera de Git) | El propietario, a mano, una vez |
| `terraform/` | Toda la infraestructura principal (`rg-cet-dev`) | Remoto: `tfstate/cet-dev.tfstate` | Solo GitHub Actions |

`terraform destroy` en `terraform/` no puede borrar el bootstrap porque:
1. está en otro estado (Terraform ni siquiera sabe que existe);
2. el grupo `rg-cet-tfstate` tiene un **lock `CanNotDelete`** (el rol Contributor del pipeline no puede quitarlo);
3. la cuenta y el contenedor tienen `prevent_destroy`;
4. `destroy.yml` comprueba que el plan no incluye nada de ese grupo.

## 2. Seguridad del estado

El estado contiene la contraseña de PostgreSQL en texto plano (la genera `random_password`). Por eso:

- `*.tfstate` y `*.tfstate.*` están en `.gitignore`.
- Contenedor `tfstate` **privado**; acceso público anónimo a blobs desactivado.
- **Claves de la cuenta desactivadas** (`shared_access_key_enabled = false`): solo se entra con Microsoft Entra ID y un rol de datos.
- TLS 1.2 mínimo y solo HTTPS.
- **Versionado** de blobs y papelera de 30 días: se puede recuperar una versión anterior del estado.
- Acceso:

| Quién | Rol | Ámbito |
|---|---|---|
| Identidad del pipeline `id-cet-github` | Storage Blob Data Contributor | contenedor `tfstate` |
| Propietario (quien ejecuta el bootstrap) | Storage Blob Data Contributor | contenedor `tfstate` |
| Otros miembros (`state_reader_principal_ids`) | Storage Blob Data Reader | contenedor `tfstate` |

**Bloqueo:** durante `plan` y `apply` el backend `azurerm` toma un *lease* sobre el blob del estado; si otro proceso lo intenta, espera o falla con `state blob is already locked`. Además, `deploy.yml` y `destroy.yml` comparten `concurrency: terraform-cet-dev`, así que GitHub nunca ejecuta dos a la vez.

## 3. Ejecutar el bootstrap (propietario, WSL o macOS)

Requisitos: Azure CLI, Terraform ≥ 1.6, rol **Owner** en la suscripción.

```bash
az login
az account set --subscription "<ID_SUSCRIPCION>"
az account show --query "{suscripcion:name, id:id, usuario:user.name}" -o table

cd terraform/bootstrap
cp terraform.tfvars.example terraform.tfvars
# Editar terraform.tfvars: subscription_id y, si se quiere, state_reader_principal_ids
# Object ID de un compañero invitado:
#   az ad user list --filter "startswith(mail,'correo')" --query "[].{n:displayName,id:id}" -o table

terraform init
terraform plan -out=bootstrap.tfplan
# -parallelism=1: Azure no admite crear credenciales federadas en paralelo
# sobre la misma identidad (error ConcurrentFederatedIdentityCredentialsWritesForSingleManagedIdentity).
terraform apply -parallelism=1 bootstrap.tfplan
terraform output
```

Equivalente en PowerShell (Windows sin WSL):

```powershell
az login
az account set --subscription "<ID_SUSCRIPCION>"
Set-Location terraform\bootstrap
Copy-Item terraform.tfvars.example terraform.tfvars
notepad terraform.tfvars
terraform init
terraform plan -out=bootstrap.tfplan
terraform apply -parallelism=1 bootstrap.tfplan
terraform output
```

Resultado esperado: `Apply complete! Resources: 13 added` y los outputs:

```
github_client_id             = "xxxxxxxx-..."
github_principal_id          = "xxxxxxxx-..."
subscription_id              = "xxxxxxxx-..."
tenant_id                    = "xxxxxxxx-..."
tfstate_container_name       = "tfstate"
tfstate_resource_group_name  = "rg-cet-tfstate"
tfstate_storage_account_name = "stcettfstateab12cd"
```

Después: copiar esos valores a GitHub (ver [cicd.md](cicd.md#3-configurar-github)) y guardar una copia de `terraform/bootstrap/terraform.tfstate` fuera del repositorio (no contiene contraseñas, solo identificadores).

### Sujeto OIDC con identificadores numéricos

Las credenciales federadas usan el formato **inmutable** del claim `sub` de GitHub, que incluye el identificador numérico del propietario y del repositorio:

```
repo:JuanGH9523@202001545/cloud-final-project@1491508386:environment:<plan|production|destroy>
```

Con este formato, si alguien borra el repositorio y crea otro con el mismo nombre (o renombra la cuenta), el nuevo repositorio **no** hereda el acceso a Azure, porque sus identificadores son distintos. El sujeto está escrito en `terraform/bootstrap/main.tf`. Si se cambia de repositorio, hay que actualizarlo con los IDs nuevos (`gh api repos/<owner>/<repo> --jq '.owner.id, .id'`) y reaplicar el bootstrap.

No existe credencial para `pull_request`: el plan de los PR se ejecuta en el environment `plan`, que exige aprobación manual. Así, abrir un PR no basta para obtener un token de Azure.

## 4. Usar el estado remoto en local (solo `plan`)

```bash
cd terraform
cp backend.hcl.example backend.hcl        # poner el nombre real de la cuenta
terraform init -backend-config=backend.hcl
terraform plan -lock=false                # nunca apply en local (norma del enunciado)
```

Notas:
- `plan` en local necesita las variables (`terraform.tfvars`) y permisos de lectura en Azure.
- Los recursos que usan la identidad de quien ejecuta Terraform (`Key Vault Secrets Officer` y `AcrPush`) aparecerán como "a reemplazar" en un plan local, porque tu usuario no es la identidad del pipeline. Es normal y no debe aplicarse.

## 5. Errores habituales

| Error | Causa | Solución |
|---|---|---|
| `AuthorizationFailed ... roleAssignments/write` en el bootstrap | No eres Owner | Ejecutarlo el propietario |
| `ConcurrentFederatedIdentityCredentialsWritesForSingleManagedIdentity` | Credenciales federadas creadas en paralelo | `terraform apply -parallelism=1` |
| `The role assignment condition is invalid` | La condición ABAC necesita GUID, no el ID completo del rol | Ya corregido con `basename(role.role_definition_id)` |
| `RequestDisallowedByPolicy` | Región no permitida en Azure for Students | Usar `denmarkeast` (o otra región permitida) |
| `StorageAccountAlreadyTaken` | Nombre global ocupado | `terraform apply -replace=random_string.suffix` genera otro sufijo |
| `403 AuthorizationPermissionMismatch` al hacer `terraform init` | Falta el rol de datos o aún no ha propagado | Esperar 5 min; comprobar `az role assignment list --scope <id contenedor>` |
| `state blob is already locked` | Otro plan/apply en curso o uno abortado | Esperar; si quedó colgado: `terraform force-unlock <LOCK_ID>` (solo si estás seguro de que nadie aplica) |
| `ScopeLocked` al modificar el bootstrap | El lock `CanNotDelete` | Para borrar algo del bootstrap a propósito, quitar antes el lock desde el portal (solo el Owner) |

## 6. Recuperación

- **Estado principal corrupto o borrado por error:** el versionado permite restaurar una versión anterior (Portal → cuenta → contenedor `tfstate` → `cet-dev.tfstate` → Versiones → *Promote*), o desde la papelera durante 30 días.
- **Estado local del bootstrap perdido:** los recursos siguen existiendo. Se recupera con `terraform import` de cada recurso (grupo, cuenta, contenedor, identidad, credenciales, roles) o, como último recurso, recreando el bootstrap y migrando el blob `cet-dev.tfstate` a la nueva cuenta.
