# Brisbane Vice Wiki — MediaWiki 1.47.0 LTS
# Built in CI and pushed to GHCR; the VPS only pulls, never builds.

FROM mediawiki:1.47.0

# ── Composer (not in the base image PATH) ────────────────────────
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer

# ── System packages needed at build time ─────────────────────────
RUN apt-get update \
    && apt-get install -y --no-install-recommends git unzip \
    && rm -rf /var/lib/apt/lists/*

# APCu is already bundled in mediawiki:1.47.0 — no need to install it.

# ── PHP tuning (2 GB server budget) ─────────────────────────────
RUN { \
      echo 'opcache.enable=1'; \
      echo 'opcache.memory_consumption=128'; \
      echo 'opcache.max_accelerated_files=10000'; \
      echo 'opcache.revalidate_freq=60'; \
      echo 'apc.shm_size=64M'; \
      echo 'apc.enable_cli=0'; \
      echo 'memory_limit=256M'; \
      echo 'upload_max_filesize=12M'; \
      echo 'post_max_size=12M'; \
      echo 'max_execution_time=60'; \
    } > /usr/local/etc/php/conf.d/mediawiki-tuning.ini

# ── Citizen skin (default) ──────────────────────────────────────
RUN git clone --depth 1 --branch v3.25.1 \
        https://github.com/StarCitizenTools/mediawiki-skins-Citizen.git \
        /var/www/html/skins/Citizen \
    && rm -rf /var/www/html/skins/Citizen/.git

# ── PluggableAuth extension ─────────────────────────────────────
RUN git clone --depth 1 --branch REL1_47 \
        https://gerrit.wikimedia.org/r/mediawiki/extensions/PluggableAuth \
        /var/www/html/extensions/PluggableAuth \
    && rm -rf /var/www/html/extensions/PluggableAuth/.git

# ── OpenID Connect extension ────────────────────────────────────
RUN git clone --depth 1 --branch REL1_47 \
        https://gerrit.wikimedia.org/r/mediawiki/extensions/OpenIDConnect \
        /var/www/html/extensions/OpenIDConnect \
    && rm -rf /var/www/html/extensions/OpenIDConnect/.git

# ── EmbedVideo (StarCitizenWiki fork, ≥ 4.1.0 for CVE-2026-55692) ──
RUN git clone --depth 1 --branch v4.2.0 \
        https://github.com/StarCitizenWiki/mediawiki-extensions-EmbedVideo.git \
        /var/www/html/extensions/EmbedVideo \
    && rm -rf /var/www/html/extensions/EmbedVideo/.git

# ── Composer dependencies for added extensions ───────────────────
# The base image's merge plugin only reads composer.local.json,
# so we create one that pulls in our extensions' dependencies.
RUN echo '{ "extra": { "merge-plugin": { "include": [ \
        "extensions/PluggableAuth/composer.json", \
        "extensions/OpenIDConnect/composer.json", \
        "extensions/EmbedVideo/composer.json", \
        "skins/Citizen/composer.json" \
    ] } } }' > /var/www/html/composer.local.json \
    && cd /var/www/html \
    && composer update --no-dev --prefer-dist --no-interaction

# ── Remove git (not needed at runtime) ──────────────────────────
RUN apt-get purge -y git \
    && apt-get autoremove -y \
    && rm -rf /var/lib/apt/lists/*

# ── Apache: short URLs + reduced logging ─────────────────────────
RUN a2enmod rewrite
COPY shorturl.conf /etc/apache2/conf-available/shorturl.conf
RUN a2enconf shorturl

# Reduce access logs: log to stdout (Docker captures them).
# Docker log rotation handles retention; set --log-opt max-size in
# the daemon config or compose file for ~14-day equivalent.
# Disable Apache's internal log rotation to avoid duplicate storage.
ENV APACHE_LOG_DIR=/var/log/apache2

# ── Placeholder logo/favicon (Tom replaces these later) ─────────
RUN mkdir -p /var/www/html/resources/assets \
    && echo "Replace this file with the real logo (135×135 PNG recommended)." \
       > /var/www/html/resources/assets/logo-wiki.png.README \
    && echo "Replace this file with a square icon (64×64 PNG recommended)." \
       > /var/www/html/resources/assets/logo-icon.png.README \
    && echo "Replace this file with a favicon (32×32 ICO or PNG)." \
       > /var/www/html/resources/assets/favicon.ico.README
