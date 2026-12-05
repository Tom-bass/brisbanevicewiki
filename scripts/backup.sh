#!/usr/bin/env bash
# backup.sh — nightly backup of the wiki database, uploads and XML export.
# Run via cron or systemd timer:
#   0 3 * * * /home/deploy/wiki/scripts/backup.sh >> /var/log/wiki-backup.log 2>&1
#
# Retention: 7 daily + 4 weekly backups (configurable below).
# Backups land in /srv/backups/ (outside repo and Docker volumes).

set -euo pipefail

# ── Config ───────────────────────────────────────────────────────
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Source .env for database credentials (cron doesn't inherit them)
if [ -f "${REPO_DIR}/.env" ]; then
    set -a; source "${REPO_DIR}/.env"; set +a
fi

BACKUP_DIR="${WIKI_BACKUP_DIR:-/srv/backups}"
COMPOSE="docker compose -f ${REPO_DIR}/compose.yaml"
DAILY_KEEP=${WIKI_BACKUP_DAILY_KEEP:-7}
WEEKLY_KEEP=${WIKI_BACKUP_WEEKLY_KEEP:-4}
DISK_WARN_PCT=${WIKI_DISK_WARN_PCT:-80}

DATE=$(date +%Y-%m-%d)
DOW=$(date +%u)   # 1=Monday … 7=Sunday

mkdir -p "${BACKUP_DIR}/daily" "${BACKUP_DIR}/weekly"

echo "=== Backup started: ${DATE} ==="

# ── 1. Database dump ────────────────────────────────────────────
echo "  DB dump …"
DB_FILE="${BACKUP_DIR}/daily/db-${DATE}.sql.gz"
$COMPOSE exec -T mariadb mariadb-dump \
    --single-transaction \
    -u"${MW_DB_USER:-mediawiki}" \
    -p"${MW_DB_PASSWORD}" \
    mediawiki | gzip > "$DB_FILE"

# ── 2. Images archive ───────────────────────────────────────────
echo "  Images archive …"
IMG_FILE="${BACKUP_DIR}/daily/images-${DATE}.tar.gz"
$COMPOSE exec -T mediawiki tar czf - -C /var/www/html images \
    > "$IMG_FILE"

# ── 3. Weekly XML export (Sundays) ──────────────────────────────
if [ "$DOW" -eq 7 ]; then
    echo "  XML export (weekly) …"
    XML_FILE="${BACKUP_DIR}/weekly/xml-${DATE}.xml.gz"
    $COMPOSE exec -T mediawiki php maintenance/run.php dumpBackup \
        --current --quiet | gzip > "$XML_FILE"
fi

# ── 4. Prune old backups ────────────────────────────────────────
echo "  Pruning …"
# Daily: keep the newest $DAILY_KEEP of each type
for PREFIX in db images; do
    ls -t "${BACKUP_DIR}/daily/${PREFIX}"-*.gz 2>/dev/null \
        | tail -n +"$(( DAILY_KEEP + 1 ))" \
        | xargs -r rm --
done
# Weekly: keep the newest $WEEKLY_KEEP
ls -t "${BACKUP_DIR}/weekly/"*.gz 2>/dev/null \
    | tail -n +"$(( WEEKLY_KEEP + 1 ))" \
    | xargs -r rm --

# ── 5. Disk-use warning ─────────────────────────────────────────
DISK_USE=$(df --output=pcent / | tail -1 | tr -d ' %')
if [ "$DISK_USE" -ge "$DISK_WARN_PCT" ]; then
    echo "!!! WARNING: Disk usage is ${DISK_USE}% (threshold: ${DISK_WARN_PCT}%)"
fi

TOTAL_SIZE=$(du -sh "$BACKUP_DIR" | cut -f1)
echo "=== Backup complete (${TOTAL_SIZE} total in ${BACKUP_DIR}) ==="
