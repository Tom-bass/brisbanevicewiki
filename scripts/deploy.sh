#!/usr/bin/env bash
# deploy.sh — called by GitHub Actions on the VPS after a new image is pushed.
# Usage: ./scripts/deploy.sh <image-sha>
#
# Steps:
#   1. Pull the new image
#   2. Take a quick pre-deploy DB dump
#   3. Bring up containers with the new image
#   4. Run MediaWiki update script
#   5. Health-check (HTTP 200 on Main Page)
#   6. If health-check fails → roll back to the previous image tag

set -euo pipefail

SHA="${1:?Usage: deploy.sh <commit-sha>}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
COMPOSE="docker compose -f ${REPO_DIR}/compose.yaml"
IMAGE="ghcr.io/tom-bass/brisbanevicewiki"
BACKUP_DIR="/srv/backups"

cd "$REPO_DIR"

# Source .env for database credentials
if [ -f "${REPO_DIR}/.env" ]; then
    set -a; source "${REPO_DIR}/.env"; set +a
fi

# ── Remember the currently running image tag (for rollback) ──────
PREV_TAG=$(grep -oP 'IMAGE_TAG=\K.*' .env 2>/dev/null || echo "latest")

echo "==> Deploying ${IMAGE}:${SHA} (previous: ${PREV_TAG})"

# ── 1. Pull the new image ───────────────────────────────────────
export IMAGE_TAG="$SHA"
# Update IMAGE_TAG in .env so compose reads it
if grep -q '^IMAGE_TAG=' .env 2>/dev/null; then
    sed -i "s/^IMAGE_TAG=.*/IMAGE_TAG=${SHA}/" .env
else
    echo "IMAGE_TAG=${SHA}" >> .env
fi

$COMPOSE pull mediawiki

# ── 2. Pre-deploy DB dump ───────────────────────────────────────
echo "==> Pre-deploy database backup"
mkdir -p "$BACKUP_DIR"
$COMPOSE exec -T mariadb mariadb-dump \
    --single-transaction \
    -u"${MW_DB_USER:-mediawiki}" \
    -p"${MW_DB_PASSWORD}" \
    mediawiki | gzip > "${BACKUP_DIR}/pre-deploy-${SHA}.sql.gz"

# ── 3. Bring up containers ──────────────────────────────────────
echo "==> Starting containers"
$COMPOSE up -d

# ── 4. MediaWiki update ─────────────────────────────────────────
echo "==> Running maintenance/update.php"
$COMPOSE exec -T mediawiki php maintenance/run.php update --quick

# ── 5. Health check ─────────────────────────────────────────────
echo "==> Health check"
HEALTH_OK=false
for i in 1 2 3 4 5; do
    HTTP_CODE=$($COMPOSE exec -T mediawiki \
        php -r "echo @file_get_contents('http://localhost/wiki/Main_Page') !== false ? '200' : '500';" \
        2>/dev/null || echo "000")
    if [ "$HTTP_CODE" = "200" ]; then
        HEALTH_OK=true
        break
    fi
    echo "    attempt ${i}: HTTP ${HTTP_CODE}, retrying in 5s…"
    sleep 5
done

if [ "$HEALTH_OK" = true ]; then
    echo "==> Deploy successful: ${IMAGE}:${SHA}"
    # Clean up old pre-deploy backups (keep last 3)
    ls -t "${BACKUP_DIR}"/pre-deploy-*.sql.gz 2>/dev/null | tail -n +4 | xargs -r rm --
    exit 0
fi

# ── 6. Rollback ─────────────────────────────────────────────────
echo "!!! Health check FAILED — rolling back to ${PREV_TAG}"
sed -i "s/^IMAGE_TAG=.*/IMAGE_TAG=${PREV_TAG}/" .env
export IMAGE_TAG="$PREV_TAG"
$COMPOSE pull mediawiki
$COMPOSE up -d
echo "!!! Rolled back to ${PREV_TAG}. Investigate and redeploy."
exit 1
