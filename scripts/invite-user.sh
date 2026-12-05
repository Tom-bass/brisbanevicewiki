#!/usr/bin/env bash
# invite-user.sh — pre-create a wiki account for a new contributor.
#
# Usage: ./scripts/invite-user.sh "Character Name" "email@example.com"
#
# This creates the account with an unusable random password and sets the
# email address so that OpenIDConnect's MigrateUsersByEmail can match
# the account on first OIDC login.
#
# The script does NOT send any email.
# The user must also be added to the Cloudflare Access policy separately.

set -euo pipefail

USERNAME="${1:?Usage: invite-user.sh \"Username\" \"email@example.com\"}"
EMAIL="${2:?Usage: invite-user.sh \"Username\" \"email@example.com\"}"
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

# Generate a long random password (the user will never use it; they log in via OIDC)
PASSWORD=$(openssl rand -base64 48)

echo "==> Creating account: ${USERNAME}"
$COMPOSE exec -T mediawiki php maintenance/run.php createAndPromote \
    "$USERNAME" "$PASSWORD" 2>&1

echo "==> Setting email for OIDC matching …"
# Set the email directly in the database.
# MigrateUsersByEmail uses user_email to match OIDC logins to existing accounts.
$COMPOSE exec -T mariadb mariadb \
    -u"${MW_DB_USER:-mediawiki}" \
    -p"${MW_DB_PASSWORD}" \
    mediawiki \
    -e "UPDATE user SET user_email='${EMAIL}', user_email_authenticated=NOW() WHERE user_name='${USERNAME//\'/\\\'}';"

echo "==> Done. Now add ${EMAIL} to the Cloudflare Access policy."
echo "    See RUNBOOK.md § Invite a contributor."
