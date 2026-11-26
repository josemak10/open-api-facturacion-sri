#!/bin/sh
# =================================================
# Docker Entrypoint — Open API Facturación SRI
# =================================================
# Fixes bind-mount permissions then drops to appuser.
# Standard pattern for non-root containers with host volumes.
# =================================================
set -e

DATA_DIRS="/data/templates /data/pdfs /data/certs /data/xmls /data/pdfs/con_firma /data/pdfs/others /data/pdfs/documents /data/pdfs/images"

# Files the API creates are private to appuser (certs holds the issuers'
# .p12 signatures; xmls and pdfs hold their documents).
umask 077

# Create directories if they don't exist (bind mounts may not create subdirs)
mkdir -p $DATA_DIRS 2>/dev/null || true

# Fix ownership of all data directories (bind mounts override Dockerfile chown)
for dir in $DATA_DIRS; do
  chown -R appuser:appgroup "$dir" 2>/dev/null || true
done

# templates is shared with the Carbone container (another user), which writes
# its template cache there: it stays writable by others.
chmod -R u+rwX,g+rwX,o+rwX /data/templates 2>/dev/null || true

# Signatures and documents: only appuser.
for dir in /data/certs /data/pdfs /data/xmls; do
  chmod -R u+rwX,go-rwx "$dir" 2>/dev/null || true
done

# Fallback for bind mounts where chown has no effect (e.g., Docker Desktop on
# Windows): open only the folders appuser still cannot write, and say so.
for dir in $DATA_DIRS; do
  if ! su-exec appuser test -w "$dir"; then
    echo "WARNING: $dir is not writable by appuser; opening it to all users" >&2
    chmod -R u+rwX,g+rwX,o+rwX "$dir" 2>/dev/null || true
  fi
done

# Drop to appuser and execute the main command
exec su-exec appuser "$@"
