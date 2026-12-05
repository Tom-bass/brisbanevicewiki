#!/usr/bin/env bash
# restore.sh — restore the wiki from a backup.
# Usage:
#   ./scripts/restore.sh /srv/backups/daily/db-2026-12-01.sql.gz \
#                        /srv/backups/daily/images-2026-12-01.tar.gz
#
# This restores into the RUNNING stack (production or dev).
# It will REPLACE the current database and images.

set -euo pipefail

DB_DUMP="${1:?Usage: restore.sh <db-dump.sql.gz> [images-archive.tar.gz]}"
IMG_ARCHIVE="${2:-}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Source .env for database credentials
if [ -f "${REPO_DIR}/.env" ]; then
    set -a; source "${REPO_DIR}/.env"; set +a
fi

COMPOSE="docker compose -f ${REPO_DIR}/compose.yaml"

# If dev compose file exists and we're in dev mode, use it
if [ -f "${REPO_DIR}/compose.dev.yaml" ] && [ "${WIKI_ENV:-prod}" = "dev" ]; then
    COMPOSE="docker compose -f ${REPO_DIR}/compose.yaml -f ${REPO_DIR}/compose.dev.yaml"
fi

echo "==> Restore from:"
echo "    DB:     ${DB_DUMP}"
[ -n "$IMG_ARCHIVE" ] && echo "    Images: ${IMG_ARCHIVE}"
echo ""
read -rp "This will REPLACE the current database and images. Continue? [y/N] " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 0
fi

# ── 1. Restore database ─────────────────────────────────────────
echo "==> Restoring database …"
gunzip -c "$DB_DUMP" | $COMPOSE exec -T mariadb mariadb \
    -u"${MW_DB_USER:-mediawiki}" \
    -p"${MW_DB_PASSWORD}" \
    mediawiki

# ── 2. Restore images ───────────────────────────────────────────
if [ -n "$IMG_ARCHIVE" ]; then
    echo "==> Restoring images …"
    gunzip -c "$IMG_ARCHIVE" | $COMPOSE exec -T mediawiki \
        tar xf - -C /var/www/html
fi

# ── 3. Run MediaWiki update ──────────────────────────────────────
echo "==> Running maintenance/update.php …"
$COMPOSE exec -T mediawiki php maintenance/run.php update --quick

echo "==> Restore complete. Verify at the wiki."
