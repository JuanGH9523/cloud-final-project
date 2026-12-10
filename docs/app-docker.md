# Aplicación Python (uv) y Docker

Responsable: Integrante 2.

## 1. Qué hace la aplicación

`app/main.py`. En cada ejecución:

1. Genera `execution_id` (UUID v4) y `executed_at` (fecha y hora actual en UTC, ISO 8601).
2. Crea un JSON con `execution_id`, `executed_at`, `status`, `application`, `version`, `hostname` y `blob_name`.
3. Lo sube al contenedor `executions` como `AAAA/MM/DD/<marca-de-tiempo>_<uuid>.json`, con `overwrite=False`, así que nunca pisa una ejecución anterior. La autenticación usa la **identidad gestionada de la VM** (`ManagedIdentityCredential`), sin claves.
4. Se conecta a PostgreSQL con `sslmode=require` y, dentro de una transacción, hace `CREATE TABLE IF NOT EXISTS` (protegido con un *advisory lock* por si hay dos ejecuciones a la vez) y el `INSERT`.
5. Escribe un log claro y termina con un código de salida.

Tabla `executions`:

| Columna | Tipo | Nota |
|---|---|---|
| `execution_id` | `UUID PRIMARY KEY` | |
| `executed_at` | `TIMESTAMPTZ NOT NULL` | En lugar de `timestamp`, que es un nombre de tipo en PostgreSQL |
| `status` | `TEXT NOT NULL` | `success` |
| `blob_name` | `TEXT NOT NULL UNIQUE` | Enlaza la fila con su fichero en Blob |
| `application` | `TEXT NOT NULL` | `cloud-execution-tracker` |
| `hostname` | `TEXT` | Id del contenedor que la ejecutó |

Variables de entorno (las 8 acordadas):

| Variable | Ejemplo |
|---|---|
| `AZURE_STORAGE_ACCOUNT_URL` | `https://stcloudxxxx.blob.core.windows.net/` |
| `AZURE_STORAGE_CONTAINER` | `executions` |
| `POSTGRES_HOST` | `psql-cet-dev-xxxx.postgres.database.azure.com` |
| `POSTGRES_PORT` | `5432` |
| `POSTGRES_DB` | `cloud_project` |
| `POSTGRES_USER` | `cloudadmin` |
| `POSTGRES_PASSWORD` | la pone `run-app.sh` desde Key Vault |
| `POSTGRES_SSLMODE` | `require` (solo se aceptan `require`, `verify-ca` y `verify-full`) |

Opcionales: `AZURE_AUTH_MODE=cli` (pruebas locales con `az login`, fuera del contenedor) y `AZURE_CLIENT_ID` (solo para identidades asignadas por el usuario).

Códigos de salida: `0` correcto · `2` configuración · `3` Blob Storage · `4` PostgreSQL · `1` inesperado · `130` Ctrl+C · `143` SIGTERM.

Si el blob se sube pero la inserción falla, la aplicación lo indica en el log y sale con `4`. La siguiente ejecución genera un UUID nuevo, así que no hay conflictos.

## 2. Proyecto uv

- `pyproject.toml`: dependencias `azure-identity`, `azure-storage-blob` y `psycopg[binary]` (la variante binaria incluye libpq, por lo que la imagen no necesita paquetes del sistema). Grupo `dev` con `ruff`.
- `uv.lock`: versiones exactas. Se sube al repositorio.
- `.python-version`: `3.13`.
- Comando único: **`uv run tracker`**.

### Probar en local (PowerShell)

```powershell
# Instalar uv (una vez)
powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"

uv sync                       # crea .venv con las versiones de uv.lock
uv run tracker --dry-run      # genera el JSON sin conectarse a nada
uv run ruff check             # lint
uv lock --check               # comprueba que uv.lock está al día
```

En WSL/macOS los comandos son los mismos (`curl -LsSf https://astral.sh/uv/install.sh | sh` para instalar uv).

Resultado esperado de `--dry-run`: tres líneas de log y un JSON con `execution_id`, `executed_at` en UTC (`+00:00`) y `blob_name`. Código de salida 0 (`$LASTEXITCODE` en PowerShell, `$?` en bash).

Prueba de error controlado:

```powershell
uv run tracker; $LASTEXITCODE     # sin variables -> "Faltan variables..." y 2
```

### Probar contra Azure desde el portátil (opcional, tras el despliegue)

Requiere que tu IP esté en `allowed_ips` y que tu usuario tenga `Storage Blob Data Contributor` en el contenedor (normalmente no lo tiene: la prueba real se hace en la VM).

```powershell
az login
$env:AZURE_AUTH_MODE = "cli"
$env:AZURE_STORAGE_ACCOUNT_URL = terraform -chdir=terraform output -raw storage_account_url
# ... resto de variables ...
uv run tracker
```

## 3. Docker

`Dockerfile` en dos etapas:

1. **builder** (`python:3.13-slim-trixie` + binario `uv` 0.13.14 copiado de la imagen oficial `ghcr.io/astral-sh/uv`): primero `uv sync --locked --no-dev --no-install-project` (capa de dependencias que se cachea mientras no cambie `uv.lock`), después copia `app/` y hace `uv sync --locked --no-dev --no-editable`.
2. **runtime** (`python:3.13-slim-trixie`): solo copia `/app/.venv`. Usuario `app` (UID 10001, no root), `PYTHONUNBUFFERED=1` para que los logs salgan al momento, y `ENTRYPOINT ["tracker"]` en forma *exec*. Así Python es el PID 1, recibe `SIGTERM` de `docker stop` (la aplicación lo gestiona y sale con 143) y el código de salida del contenedor es el de la aplicación.

La imagen final no lleva uv, ni código fuera de `app/`, ni credenciales. `.dockerignore` funciona como lista blanca: solo entran `pyproject.toml`, `uv.lock`, `README.md` y `app/`.

### Comandos (PowerShell, Docker Desktop arrancado)

```powershell
docker build -t cet-tracker:local .
docker run --rm cet-tracker:local --dry-run
docker run --rm cet-tracker:local; $LASTEXITCODE                         # 2: faltan variables
docker image inspect cet-tracker:local --format "{{.Config.User}}"        # 10001
docker run --rm --entrypoint id cet-tracker:local                         # uid=10001(app)
docker images cet-tracker:local                                           # ~240 MB
```

`.gitattributes` fuerza finales de línea LF en `.sh`, `.py`, `.tf`, `.yml` y `Dockerfile`. Sin eso, un `run-app.sh` editado en Windows fallaría en la VM con `bash\r: No such file or directory`.

### Errores habituales

| Error | Solución |
|---|---|
| `error during connect ... dockerDesktopLinuxEngine` | Arrancar Docker Desktop |
| `uv.lock needs to be updated` | `uv lock`, y subir `uv.lock` |
| `ManagedIdentityCredential authentication unavailable` al ejecutar en local | Es normal fuera de Azure: usar `--dry-run` o `AZURE_AUTH_MODE=cli` sin Docker |
| `connection is insecure (try using sslmode=require)` | `POSTGRES_SSLMODE` debe ser `require` |
| `HTTP 403 AuthorizationPermissionMismatch` en Blob | Falta `Storage Blob Data Contributor` o aún no ha propagado |

## 4. Estado de las pruebas

| Prueba | Estado |
|---|---|
| `uv lock`, `uv sync --locked`, `ruff check`, `ruff format --check` | Comprobado y funcionando |
| `uv run tracker --dry-run` (código 0) y sin variables (código 2) | Comprobado y funcionando |
| Inserción en PostgreSQL 16 **local** con SSL: tabla creada, dos ejecuciones sin conflicto, contraseña errónea → error controlado sin mostrar la contraseña | Comprobado y funcionando |
| `docker build`, `--dry-run` en contenedor, usuario 10001, sin uv ni secretos en la imagen, `docker stop` → 143 | Comprobado y funcionando |
| Subida real a Blob Storage con identidad gestionada | Pendiente del despliegue en Azure |
| Conexión real a Azure PostgreSQL Flexible | Pendiente del despliegue en Azure |
