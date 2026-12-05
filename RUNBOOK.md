# Runbook — Brisbane Vice Wiki

Operational procedures for day-to-day wiki management.

---

## Invite a contributor

Two steps: Cloudflare (gives them a login code) and MediaWiki (gives them an account).

### 1. Add their email to Cloudflare Access

1. Go to **Zero Trust → Access → Applications → Brisbane Vice Wiki → Policies**.
2. Edit the "Invited members" policy.
3. Add the new email to the **Emails** include rule.
4. Save.

### 2. Pre-create their wiki account

```bash
cd ~/wiki
./scripts/invite-user.sh "Character Name" "their-email@example.com"
```

This creates an account with the character name and sets the email for OIDC matching. The contributor can now log in — they'll receive a Cloudflare one-time code at their email and land on their character-name account.

---

## Remove a contributor

### 1. Remove from Cloudflare Access

Edit the "Invited members" policy and remove their email. They can no longer get a login code.

### 2. Block their MediaWiki account

This invalidates any active sessions:

```bash
docker compose exec mediawiki php maintenance/run.php blockUsers \
    "Character Name" --reason "Removed from wiki"
```

Or use the wiki's Special:Block page while logged in as an admin.

### 3. (Optional) Delete their account

MediaWiki doesn't support account deletion, but you can:
- Merge their contributions into another account with the `MergeUser` extension (not installed by default).
- Or leave the blocked account as-is; it can't do anything.

---

## Break-glass login (Cloudflare / OIDC is broken)

If you can't log in through Cloudflare, use local login over SSH.

### Option A: Temporarily enable local login

```bash
cd ~/wiki

# Edit .env and set:
#   WIKI_ALLOW_LOCAL_LOGIN=true
nano .env

# Restart MediaWiki to pick up the change
docker compose up -d mediawiki

# Reset your password if needed
docker compose exec mediawiki php maintenance/run.php changePassword \
    --user="Fizzy Milk" --password="TEMPORARY_PASSWORD"
```

Now go to `https://brisbanevice.wiki/wiki/Special:UserLogin` — the username/password form will appear alongside the OIDC button.

**After you're done, set `WIKI_ALLOW_LOCAL_LOGIN=false` and restart MediaWiki.**

### Option B: Create or promote an admin from SSH

```bash
# Create a new admin account
docker compose exec mediawiki php maintenance/run.php createAndPromote \
    --sysop --bureaucrat "Emergency Admin" "STRONG_PASSWORD"

# Or promote an existing account
docker compose exec mediawiki php maintenance/run.php createAndPromote \
    --sysop --bureaucrat --force "Existing Username"
```

### Option C: Reset a password

```bash
docker compose exec mediawiki php maintenance/run.php changePassword \
    --user="Fizzy Milk" --password="NEW_TEMPORARY_PASSWORD"
```

Remember to enable local login (Option A) first, or the password won't be usable.

---

## Restore from backup

Backups are in `/srv/backups/` on the VPS.

### List available backups

```bash
ls -lh /srv/backups/daily/
ls -lh /srv/backups/weekly/
```

### Restore

```bash
cd ~/wiki
./scripts/restore.sh \
    /srv/backups/daily/db-2026-12-01.sql.gz \
    /srv/backups/daily/images-2026-12-01.tar.gz
```

The script will:
1. Ask for confirmation (it replaces the current database and images).
2. Import the database dump.
3. Extract the images archive.
4. Run `maintenance/update.php`.

### Restore into the dev stack (for testing)

```bash
WIKI_ENV=dev ./scripts/restore.sh \
    /path/to/db-backup.sql.gz \
    /path/to/images-backup.tar.gz
```

---

## Upgrade MediaWiki or extensions

### Minor patch update (e.g. 1.47.0 → 1.47.1)

1. Update the `FROM mediawiki:1.47.1` tag in `docker/mediawiki/Dockerfile`.
2. Commit, push to `main`. The CI pipeline will build, deploy, and run `update.php`.
3. Check the wiki loads correctly.

### Major version upgrade (e.g. 1.47 → 1.49)

1. Read the MediaWiki release notes for breaking changes.
2. Check that all extensions (PluggableAuth, OpenIDConnect, EmbedVideo, Citizen) have compatible versions.
3. Update the Dockerfile:
   - Change the base image tag.
   - Update git branch tags for extensions (e.g. `REL1_47` → `REL1_49`).
   - Update any Composer version constraints.
4. Test locally first:
   ```bash
   docker compose -f compose.yaml -f compose.dev.yaml build
   docker compose -f compose.yaml -f compose.dev.yaml up -d
   # Run update.php
   docker compose -f compose.yaml -f compose.dev.yaml exec mediawiki \
       php maintenance/run.php update --quick
   ```
5. If it works, commit and push. The deploy script takes a pre-deploy backup automatically.

### Update the Citizen skin

Change the `--branch v3.25.1` tag in the Dockerfile to the new version. Commit and push.

### Update EmbedVideo

Change the `--branch v4.2.0` tag in the Dockerfile. Commit and push.

---

## Change the default skin

Edit `config/LocalSettings.php`:

```php
$wgDefaultSkin = 'vector';  // or 'citizen'
```

Commit and push. No image rebuild needed (LocalSettings.php is mounted).

---

## Change the content licence

Edit `.env`:

```
MW_RIGHTS_URL=https://creativecommons.org/licenses/by-sa/4.0/
MW_RIGHTS_TEXT=Creative Commons Attribution-ShareAlike 4.0
```

Restart MediaWiki:

```bash
docker compose up -d mediawiki
```

---

## Change search engine indexing

To hide the entire wiki from search engines, edit `.env`:

```
MW_ROBOT_POLICY=noindex,nofollow
```

Restart MediaWiki:

```bash
docker compose up -d mediawiki
```

To re-enable, change back to `index,follow`.

---

## Check disk usage

```bash
df -h /
du -sh /srv/backups/
docker system df
```

The backup script warns if the disk is over 80% full. To free space:

```bash
# Prune unused Docker images
docker image prune -a

# Check backup sizes
du -sh /srv/backups/daily/* /srv/backups/weekly/*
```

---

## View logs

```bash
# MediaWiki (Apache + PHP)
docker compose logs -f mediawiki

# MariaDB
docker compose logs -f mariadb

# Cloudflare Tunnel
docker compose logs -f cloudflared

# All services
docker compose logs -f
```
