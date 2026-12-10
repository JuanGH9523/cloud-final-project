"""Cloud Execution Tracker.

Cada ejecucion:
  1. genera un identificador unico (UUID v4) y la fecha/hora actual en UTC;
  2. crea un documento JSON con los datos de la ejecucion;
  3. lo sube a Azure Blob Storage usando la identidad gestionada de la VM;
  4. inserta una fila en la tabla ``executions`` de PostgreSQL (SSL obligatorio);
  5. muestra el resultado por terminal y termina con un codigo de salida.

Codigos de salida:
  0   ejecucion correcta
  1   error inesperado
  2   configuracion incorrecta (variables de entorno)
  3   error en Azure Blob Storage
  4   error en PostgreSQL
  130 interrumpido con SIGINT (Ctrl+C)
  143 detenido con SIGTERM (docker stop)
"""

from __future__ import annotations

import argparse
import json
import logging
import os
import signal
import socket
import sys
import time
import uuid
from collections.abc import Mapping
from dataclasses import dataclass, field
from datetime import UTC, datetime

from app import __version__

APPLICATION_NAME = "cloud-execution-tracker"

EXIT_OK = 0
EXIT_UNEXPECTED = 1
EXIT_CONFIG = 2
EXIT_STORAGE = 3
EXIT_DATABASE = 4

REQUIRED_ENV_VARS = (
    "AZURE_STORAGE_ACCOUNT_URL",
    "AZURE_STORAGE_CONTAINER",
    "POSTGRES_HOST",
    "POSTGRES_PORT",
    "POSTGRES_DB",
    "POSTGRES_USER",
    "POSTGRES_PASSWORD",
    "POSTGRES_SSLMODE",
)

# Solo se aceptan modos que cifran la conexion. "disable", "allow" y "prefer"
# se rechazan para no desactivar SSL por error.
ALLOWED_SSLMODES = ("require", "verify-ca", "verify-full")

# "managed_identity" es el modo de produccion (VM). "cli" permite probar en local
# con la sesion de "az login", fuera del contenedor.
ALLOWED_AUTH_MODES = ("managed_identity", "cli")

# Clave arbitraria para serializar la creacion de la tabla entre ejecuciones simultaneas.
SCHEMA_LOCK_ID = 727_001

CREATE_TABLE_SQL = """
CREATE TABLE IF NOT EXISTS executions (
    execution_id UUID        PRIMARY KEY,
    executed_at  TIMESTAMPTZ NOT NULL,
    status       TEXT        NOT NULL,
    blob_name    TEXT        NOT NULL UNIQUE,
    application  TEXT        NOT NULL,
    hostname     TEXT
)
"""

INSERT_SQL = """
INSERT INTO executions (execution_id, executed_at, status, blob_name, application, hostname)
VALUES (%s, %s, %s, %s, %s, %s)
"""

logger = logging.getLogger("tracker")


class TrackerError(Exception):
    """Error controlado de la aplicacion con su codigo de salida."""

    exit_code = EXIT_UNEXPECTED


class ConfigError(TrackerError):
    exit_code = EXIT_CONFIG


class StorageError(TrackerError):
    exit_code = EXIT_STORAGE


class DatabaseError(TrackerError):
    exit_code = EXIT_DATABASE


@dataclass(frozen=True)
class Config:
    storage_account_url: str
    storage_container: str
    postgres_host: str
    postgres_port: int
    postgres_db: str
    postgres_user: str
    # repr=False evita que la contrasena aparezca si alguien imprime el objeto.
    postgres_password: str = field(repr=False)
    postgres_sslmode: str
    auth_mode: str
    managed_identity_client_id: str | None


@dataclass(frozen=True)
class ExecutionRecord:
    execution_id: uuid.UUID
    executed_at: datetime
    status: str
    application: str
    hostname: str

    @property
    def blob_name(self) -> str:
        # Carpetas por fecha + marca de tiempo + UUID: nombres ordenables y unicos,
        # por lo que nunca se sobrescribe una ejecucion anterior.
        stamp = self.executed_at.strftime("%Y%m%dT%H%M%S%fZ")
        return f"{self.executed_at:%Y/%m/%d}/{stamp}_{self.execution_id}.json"

    def to_dict(self) -> dict[str, str]:
        return {
            "execution_id": str(self.execution_id),
            "executed_at": self.executed_at.isoformat(),
            "status": self.status,
            "application": self.application,
            "version": __version__,
            "hostname": self.hostname,
            "blob_name": self.blob_name,
        }

    def to_json_bytes(self) -> bytes:
        return json.dumps(self.to_dict(), indent=2, ensure_ascii=False).encode("utf-8")


def configure_logging() -> None:
    formatter = logging.Formatter(
        fmt="%(asctime)s.%(msecs)03dZ %(levelname)-7s %(message)s",
        datefmt="%Y-%m-%dT%H:%M:%S",
    )
    formatter.converter = time.gmtime  # los logs tambien en UTC
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(formatter)
    root = logging.getLogger()
    root.handlers[:] = [handler]
    root.setLevel(logging.INFO)
    # Las librerias de Azure son muy verbosas en INFO (cabeceras HTTP).
    logging.getLogger("azure").setLevel(logging.WARNING)


def load_config(env: Mapping[str, str]) -> Config:
    """Lee y valida la configuracion. Nunca incluye valores secretos en los errores."""
    missing = [name for name in REQUIRED_ENV_VARS if not env.get(name, "").strip()]
    if missing:
        raise ConfigError("Faltan variables de entorno obligatorias: " + ", ".join(missing))

    account_url = env["AZURE_STORAGE_ACCOUNT_URL"].strip().rstrip("/")
    if not account_url.startswith("https://"):
        raise ConfigError("AZURE_STORAGE_ACCOUNT_URL debe empezar por https://")

    port_text = env["POSTGRES_PORT"].strip()
    if not port_text.isdigit() or not 1 <= int(port_text) <= 65535:
        raise ConfigError("POSTGRES_PORT debe ser un numero de puerto valido (1-65535)")

    sslmode = env["POSTGRES_SSLMODE"].strip().lower()
    if sslmode not in ALLOWED_SSLMODES:
        raise ConfigError("POSTGRES_SSLMODE debe ser uno de: " + ", ".join(ALLOWED_SSLMODES))

    auth_mode = env.get("AZURE_AUTH_MODE", "managed_identity").strip().lower()
    if auth_mode not in ALLOWED_AUTH_MODES:
        raise ConfigError("AZURE_AUTH_MODE debe ser uno de: " + ", ".join(ALLOWED_AUTH_MODES))

    return Config(
        storage_account_url=account_url,
        storage_container=env["AZURE_STORAGE_CONTAINER"].strip(),
        postgres_host=env["POSTGRES_HOST"].strip(),
        postgres_port=int(port_text),
        postgres_db=env["POSTGRES_DB"].strip(),
        postgres_user=env["POSTGRES_USER"].strip(),
        postgres_password=env["POSTGRES_PASSWORD"],
        postgres_sslmode=sslmode,
        auth_mode=auth_mode,
        managed_identity_client_id=env.get("AZURE_CLIENT_ID", "").strip() or None,
    )


def new_execution_record() -> ExecutionRecord:
    return ExecutionRecord(
        execution_id=uuid.uuid4(),
        executed_at=datetime.now(UTC),
        status="success",
        application=APPLICATION_NAME,
        hostname=socket.gethostname(),
    )


def build_credential(config: Config):
    """Credencial de Microsoft Entra ID sin claves de almacenamiento."""
    from azure.identity import AzureCliCredential, ManagedIdentityCredential

    if config.auth_mode == "cli":
        return AzureCliCredential()
    if config.managed_identity_client_id:
        # Solo necesario con identidades asignadas por el usuario.
        return ManagedIdentityCredential(client_id=config.managed_identity_client_id)
    return ManagedIdentityCredential()  # identidad asignada por el sistema de la VM


def upload_to_blob(config: Config, record: ExecutionRecord) -> str:
    from azure.core.exceptions import (
        AzureError,
        ClientAuthenticationError,
        HttpResponseError,
        ResourceExistsError,
    )
    from azure.storage.blob import BlobServiceClient, ContentSettings

    credential = build_credential(config)
    try:
        with BlobServiceClient(
            account_url=config.storage_account_url, credential=credential
        ) as service:
            blob = service.get_blob_client(
                container=config.storage_container, blob=record.blob_name
            )
            blob.upload_blob(
                record.to_json_bytes(),
                overwrite=False,  # nunca sobrescribir ejecuciones anteriores
                content_settings=ContentSettings(content_type="application/json"),
            )
            return blob.url
    except ResourceExistsError as exc:
        raise StorageError(f"Ya existe el blob {record.blob_name}") from exc
    except ClientAuthenticationError as exc:
        raise StorageError(
            "No se pudo obtener un token de Microsoft Entra ID. Comprueba la identidad "
            "gestionada de la VM (o 'az login' si AZURE_AUTH_MODE=cli)."
        ) from exc
    except HttpResponseError as exc:
        hint = ""
        if exc.status_code == 403:
            hint = " La identidad necesita el rol 'Storage Blob Data Contributor'."
        elif exc.status_code == 404:
            hint = " Comprueba que el contenedor existe."
        raise StorageError(
            f"Azure Blob Storage respondio HTTP {exc.status_code} "
            f"({getattr(exc, 'error_code', None) or 'sin codigo'}).{hint}"
        ) from exc
    except AzureError as exc:
        raise StorageError(f"Error de Azure Blob Storage: {type(exc).__name__}") from exc
    finally:
        credential.close()


def save_to_postgres(config: Config, record: ExecutionRecord) -> None:
    import psycopg

    try:
        with psycopg.connect(
            host=config.postgres_host,
            port=config.postgres_port,
            dbname=config.postgres_db,
            user=config.postgres_user,
            password=config.postgres_password,
            sslmode=config.postgres_sslmode,
            connect_timeout=15,
            application_name=APPLICATION_NAME,
        ) as conn:
            # El bloque "with" hace COMMIT al salir sin errores y ROLLBACK si falla.
            with conn.cursor() as cur:
                cur.execute("SELECT pg_advisory_xact_lock(%s)", (SCHEMA_LOCK_ID,))
                cur.execute(CREATE_TABLE_SQL)
                cur.execute(
                    INSERT_SQL,
                    (
                        record.execution_id,
                        record.executed_at,
                        record.status,
                        record.blob_name,
                        record.application,
                        record.hostname,
                    ),
                )
            ssl_in_use = conn.pgconn.ssl_in_use
    except psycopg.OperationalError as exc:
        # El mensaje de libpq incluye host y motivo, nunca la contrasena.
        raise DatabaseError(f"No se pudo conectar a PostgreSQL: {exc}".strip()) from exc
    except psycopg.Error as exc:
        sqlstate = getattr(exc, "sqlstate", None) or "desconocido"
        raise DatabaseError(
            f"Error de PostgreSQL ({type(exc).__name__}, SQLSTATE {sqlstate})"
        ) from exc

    if not ssl_in_use:  # defensa adicional: sslmode=require ya lo garantiza
        raise DatabaseError("La conexion con PostgreSQL no esta cifrada con SSL")


def _handle_sigterm(signum, _frame):
    logger.warning("Senal %s recibida. Deteniendo la ejecucion.", signal.Signals(signum).name)
    raise SystemExit(128 + signum)


def run(dry_run: bool) -> int:
    record = new_execution_record()
    logger.info("Cloud Execution Tracker v%s", __version__)
    logger.info(
        "execution_id=%s executed_at=%s", record.execution_id, record.executed_at.isoformat()
    )

    if dry_run:
        logger.info("Modo --dry-run: no se contacta con Azure ni con PostgreSQL.")
        print(record.to_json_bytes().decode("utf-8"), flush=True)
        return EXIT_OK

    config = load_config(os.environ)
    logger.info(
        "Configuracion: storage=%s container=%s postgres=%s:%s/%s user=%s sslmode=%s auth=%s",
        config.storage_account_url,
        config.storage_container,
        config.postgres_host,
        config.postgres_port,
        config.postgres_db,
        config.postgres_user,
        config.postgres_sslmode,
        config.auth_mode,
    )

    logger.info("[1/2] Subiendo JSON a Blob Storage: %s", record.blob_name)
    blob_url = upload_to_blob(config, record)
    logger.info("[1/2] OK -> %s", blob_url)

    logger.info("[2/2] Insertando registro en PostgreSQL (tabla executions)")
    try:
        save_to_postgres(config, record)
    except DatabaseError:
        logger.error("El blob %s se ha creado pero la fila NO se ha insertado.", record.blob_name)
        raise
    logger.info("[2/2] OK -> fila insertada con SSL")

    logger.info(
        "RESULTADO: SUCCESS execution_id=%s blob=%s/%s",
        record.execution_id,
        config.storage_container,
        record.blob_name,
    )
    return EXIT_OK


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="tracker",
        description="Registra una ejecucion en Azure Blob Storage y PostgreSQL.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Genera y muestra el JSON sin conectarse a Azure ni a PostgreSQL.",
    )
    parser.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    args = parser.parse_args(argv)

    configure_logging()
    signal.signal(signal.SIGTERM, _handle_sigterm)

    try:
        return run(dry_run=args.dry_run)
    except TrackerError as exc:
        logger.error("RESULTADO: FAILED (%s) %s", type(exc).__name__, exc)
        return exc.exit_code
    except KeyboardInterrupt:
        logger.warning("Ejecucion interrumpida por el usuario (SIGINT).")
        return 128 + signal.SIGINT
    except Exception:
        logger.exception("RESULTADO: FAILED error inesperado")
        return EXIT_UNEXPECTED


if __name__ == "__main__":
    sys.exit(main())
