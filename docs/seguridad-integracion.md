# Seguridad y correcciones de integración

## Autenticación OIDC

- Eliminada la credencial federada genérica de pull requests.
- Configurados tres environments: plan, production y destroy.
- Aprobación obligatoria para plan y destroy.
- Production y destroy restringidos a main.
- Rama main protegida mediante pull requests y revisión obligatoria.
- Secretos almacenados individualmente en cada environment.

## Bootstrap

- Región: denmarkeast.
- Estado remoto protegido mediante Microsoft Entra ID.
- Contenedor privado y autenticación mediante identidades.
- Versionado y recuperación de blobs.
- Bloqueo de eliminación del grupo de recursos.
- Creación secuencial mediante -parallelism=1.
- Condiciones RBAC corregidas para utilizar GUID.
- Copia privada del estado local fuera del repositorio.

## Correcciones de infraestructura

- IP públicas y correo de presupuesto marcados como sensibles.
- Reglas de PostgreSQL identificadas mediante índices numéricos.
- Eliminado el nombre fijo del contenedor Docker.
- Archivos temporales y sensibles excluidos de Git.

## Validaciones realizadas

- uv lock --check: correcto.
- uv sync --locked: correcto.
- Ruff check: correcto.
- Ruff format --check: correcto.
- Aplicación en modo dry-run: correcto.
- Terraform validate: correcto.
- Terraform test: 1 passed, 0 failed.
- Bootstrap: 13 recursos creados correctamente.

## Limitaciones y pruebas pendientes

La identidad del pipeline conserva permisos Contributor
a nivel de suscripción. Las condiciones RBAC limitan
los roles que puede asignar, pero no todas sus acciones.

Reducir el ámbito de estos permisos es una mejora
recomendada para producción.

Pendiente de verificar:
- Autenticación OIDC desde GitHub Actions.
- Despliegue de la infraestructura principal.
- Publicación de la imagen en ACR.
- Ejecución de la aplicación en la VM.
- Escritura en Blob Storage y PostgreSQL.
- Destroy y reconstrucción.
