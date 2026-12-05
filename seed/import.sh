#!/usr/bin/env bash
# import.sh — import seed pages into the wiki.
# Run once after the initial installation.
# Usage: ./seed/import.sh

set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
COMPOSE="docker compose -f ${REPO_DIR}/compose.yaml"

if [ -f "${REPO_DIR}/compose.dev.yaml" ] && [ "${WIKI_ENV:-prod}" = "dev" ]; then
    COMPOSE="docker compose -f ${REPO_DIR}/compose.yaml -f ${REPO_DIR}/compose.dev.yaml"
fi

echo "==> Importing seed content …"
cat "${REPO_DIR}/seed/pages.xml" | \
    $COMPOSE exec -T mediawiki php maintenance/run.php importDump --no-updates

echo "==> Rebuilding site stats …"
$COMPOSE exec -T mediawiki php maintenance/run.php rebuildSitestats

echo "==> Done. Seed content imported."
