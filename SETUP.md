# Setup Guide — Brisbane Vice Wiki

Step-by-step instructions for getting the wiki running from scratch.
Sections marked **[Tom]** require manual work in a web UI or on the VPS.

---

## Prerequisites

- A BinaryLane VPS (2 GB RAM, 20 GB disk, Debian 13)
- Domain `brisbanevice.wiki` on Cloudflare DNS
- GitHub repo `Tom-bass/brisbanevicewiki` (private)

---

## 1. VPS first boot and hardening

**[Tom]** SSH into the fresh VPS as root.

```bash
# 1a. Create the deploy user
adduser --disabled-password deploy
mkdir -p /home/deploy/.ssh
# Paste your public key:
nano /home/deploy/.ssh/authorized_keys
chown -R deploy:deploy /home/deploy/.ssh
chmod 700 /home/deploy/.ssh
chmod 600 /home/deploy/.ssh/authorized_keys

# 1b. Give deploy user docker access (after Docker is installed in step 2)
usermod -aG docker deploy

# 1c. Disable root login and password auth
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
systemctl restart sshd

# 1d. Firewall: deny all inbound except SSH
apt-get update && apt-get install -y ufw fail2ban unattended-upgrades
ufw default deny incoming
ufw default allow outgoing
ufw allow ssh
ufw enable

# 1e. fail2ban (defaults are fine for SSH)
systemctl enable fail2ban

# 1f. Automatic security updates
dpkg-reconfigure -plow unattended-upgrades

# 1g. Create a 1 GB swap file
fallocate -l 1G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# 1h. Create the backup directory
mkdir -p /srv/backups
chown root:root /srv/backups
chmod 700 /srv/backups
```

---

## 2. Install Docker

**[Tom]** Still on the VPS as root:

```bash
# Install Docker from the official repo
apt-get install -y ca-certificates curl gnupg
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg \
  | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/debian bookworm stable" \
  > /etc/apt/sources.list.d/docker.list

apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

# Verify
docker compose version
```

> **Note**: Debian 13 (trixie) may not have an official Docker repo entry yet.
> If `trixie` isn't available, using `bookworm` (Debian 12) as the repo
> codename is the standard workaround. Check Docker's install docs.

---

## 3. Clone the repo

**[Tom]** As the `deploy` user:

```bash
su - deploy
git clone https://github.com/Tom-bass/brisbanevicewiki.git ~/wiki
cd ~/wiki
```

---

## 4. Create the .env file

```bash
cp .env.example .env
nano .env
```

Fill in every value. Generate secrets with:

```bash
# MW_SECRET_KEY and MW_UPGRADE_KEY
openssl rand -hex 32

# MW_DB_PASSWORD and MW_DB_ROOT_PASSWORD
openssl rand -base64 24
```

Leave the OIDC and tunnel values empty for now — you'll fill them in after steps 5 and 6.

---

## 5. Set up the Cloudflare Tunnel

**[Tom]** In the Cloudflare Zero Trust dashboard:

1. Go to **Networks → Tunnels → Create a tunnel**.
2. Name it `brisbanevice-wiki`.
3. Copy the **tunnel token** and paste it as `CF_TUNNEL_TOKEN` in your `.env`.
4. Add a **Public Hostname**:
   - **Domain**: `brisbanevice.wiki`
   - **Service**: `http://mediawiki:80`
   - Under **Additional settings**, disable TLS verification (the tunnel connects to the Docker container over plain HTTP internally).
5. Add a second hostname to redirect `www`:
   - **Domain**: `www.brisbanevice.wiki`
   - **Service**: `http://mediawiki:80`
   - Or, create a Cloudflare **Page Rule** / **Redirect Rule** to redirect `www.brisbanevice.wiki/*` → `https://brisbanevice.wiki/$1` (301).

### Cloudflare caching note

In **Rules → Page Rules** (or Cache Rules), add a rule:

- **If**: URL matches `brisbanevice.wiki/*`
- **Then**: set **Cache Level** = Bypass when a cookie named `_session` or `mediawiki_session` is present.

This prevents Cloudflare from caching pages for logged-in users, which would break editing and VisualEditor.

---

## 6. Set up Cloudflare Access (OIDC login)

**[Tom]** In the Cloudflare Zero Trust dashboard:

### 6a. Create a One-time PIN login method

1. Go to **Settings → Authentication → Login methods**.
2. Add **One-time PIN** if not already present.

### 6b. Create the Access application

1. Go to **Access → Applications → Add an application**.
2. Choose **SaaS**.
3. Configure:
   - **Application name**: Brisbane Vice Wiki
   - **Auth protocol**: OIDC
   - **Redirect URL**: `https://brisbanevice.wiki/wiki/Special:PluggableAuthLogin`
   - Note the **Client ID** and **Client Secret** — put these in `.env` as `OIDC_CLIENT_ID` and `OIDC_CLIENT_SECRET`.
   - Note the **Issuer URL** (looks like `https://<team-name>.cloudflareaccess.com/cdn-cgi/access/sso/oidc/<app-id>`) — put this in `.env` as `OIDC_ISSUER_URL`.
4. Under **Policies**, create a policy:
   - **Policy name**: Invited members
   - **Action**: Allow
   - **Include rule**: Emails — list each invited contributor's email address.

> **Important**: Only emails listed in this policy will receive a login code.
> This is the primary gate that keeps uninvited people out.

---

## 7. First deploy

```bash
cd ~/wiki

# Start MariaDB first and wait for it to be healthy
docker compose up -d mariadb
sleep 10

# Start MediaWiki (it will pull the image from GHCR)
docker compose up -d mediawiki

# Run the MediaWiki installer to create the database tables.
# --confpath=/tmp writes the generated LocalSettings.php to /tmp (we ignore it;
# our real LocalSettings.php is mounted from the repo).
docker compose exec mediawiki php maintenance/run.php install \
    --confpath=/tmp \
    --dbtype=mysql \
    --dbserver=mariadb \
    --dbname=mediawiki \
    --dbuser=mediawiki \
    --dbpass="YOUR_MW_DB_PASSWORD" \
    --server="https://brisbanevice.wiki" \
    --scriptpath="" \
    --lang=en \
    "Brisbane Vice" "Fizzy Milk"

# Run update.php to sync the DB with our LocalSettings.php
docker compose exec mediawiki php maintenance/run.php update --quick

# Import seed content (main page, templates, categories, examples)
./seed/import.sh
```

---

## 8. Create your admin account

The installer already created a "Fizzy Milk" account. Now set it up for OIDC and promote it:

```bash
# Set your email (for OIDC matching)
docker compose exec mariadb mariadb \
    -umediawiki -p"YOUR_MW_DB_PASSWORD" mediawiki \
    -e "UPDATE user SET user_email='tom-bass@live.com', user_email_authenticated=NOW() WHERE user_name='Fizzy Milk';"

# Ensure sysop + bureaucrat
docker compose exec mediawiki php maintenance/run.php createAndPromote \
    --bureaucrat --sysop --force "Fizzy Milk"
```

---

## 9. Start the tunnel and go live

```bash
docker compose up -d
```

Verify:
- `https://brisbanevice.wiki` loads with the Citizen skin
- `www.brisbanevice.wiki` redirects to the bare domain
- You can read pages without logging in
- Anonymous visitors cannot edit or create accounts
- Logging in via Cloudflare gives you the "Fizzy Milk" account

---

## 10. Set up the nightly backup cron

```bash
# As root on the VPS:
crontab -e
```

Add:
```
0 3 * * * /home/deploy/wiki/scripts/backup.sh >> /var/log/wiki-backup.log 2>&1
```

The backup script needs access to the Docker socket and the `.env` file. If running as root, it will work. If running as `deploy`, make sure `deploy` is in the `docker` group and can read `/home/deploy/wiki/.env`.

---

## GitHub Secrets needed

Set these in the repo at **Settings → Secrets and variables → Actions**:

| Secret | Value |
|--------|-------|
| `VPS_HOST` | Your VPS IP address |
| `VPS_SSH_KEY` | The private SSH key for the `deploy` user |
| `VPS_KNOWN_HOSTS` | Output of `ssh-keyscan YOUR_VPS_IP` (pin the host key) |

The `GITHUB_TOKEN` for GHCR is provided automatically by GitHub Actions.

Also create an **Environment** called `production` in the repo settings for the deploy job.
