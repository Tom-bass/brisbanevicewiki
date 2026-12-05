<?php
/**
 * LocalSettings.php — Brisbane Vice Wiki
 *
 * All secrets are read from environment variables.
 * This file is committed to Git. NEVER put secrets in here.
 *
 * @see https://www.mediawiki.org/wiki/Manual:Configuration_settings
 */

# ── Core ─────────────────────────────────────────────────────────
$wgSitename = "Brisbane Vice";
$wgServer   = getenv('MW_SERVER') ?: 'https://brisbanevice.wiki';
$wgCanonicalServer = 'https://brisbanevice.wiki';

# Short URLs: /wiki/Page_Name
$wgScriptPath  = "";
$wgArticlePath = "/wiki/$1";
$wgUsePathInfo = true;

# Secret keys (generate with `openssl rand -hex 32`)
$wgSecretKey  = getenv('MW_SECRET_KEY');
$wgUpgradeKey = getenv('MW_UPGRADE_KEY');

# ── Database ─────────────────────────────────────────────────────
$wgDBtype     = "mysql";
$wgDBserver   = getenv('MW_DB_HOST') ?: 'mariadb';
$wgDBname     = getenv('MW_DB_NAME') ?: 'mediawiki';
$wgDBuser     = getenv('MW_DB_USER') ?: 'mediawiki';
$wgDBpassword = getenv('MW_DB_PASSWORD');
$wgDBprefix   = "";
$wgDBTableOptions = "ENGINE=InnoDB, DEFAULT CHARSET=binary";

# ── Caching (APCu on the 2 GB server) ───────────────────────────
$wgMainCacheType    = CACHE_ACCEL;
$wgSessionCacheType = CACHE_DB;
$wgMemCachedServers = [];
$wgEnableSidebarCache = true;

# ── Uploads ──────────────────────────────────────────────────────
$wgEnableUploads  = true;
$wgUploadPath     = "$wgScriptPath/images";
$wgUploadDirectory = "/var/www/html/images";
$wgFileExtensions  = [ 'png', 'jpg', 'jpeg', 'gif', 'webp' ];
$wgMaxUploadSize   = 10 * 1024 * 1024; // 10 MB
$wgUseImageMagick  = true;
$wgImageMagickConvertCommand = "/usr/bin/convert";
$wgGenerateThumbnailOnParse  = true;
$wgUseInstantCommons = false;

# ── Skins ────────────────────────────────────────────────────────
wfLoadSkin( 'Vector' );
wfLoadSkin( 'Citizen' );
$wgDefaultSkin = 'citizen';

# Citizen options
$wgCitizenEnableSearch        = true;
$wgCitizenThemeDefault        = 'auto';   // follow OS dark/light
$wgCitizenShowPageTools       = 'login';  // page tools for logged-in users
$wgCitizenEnableDrawerSiteStats = true;

# ── Extensions (bundled with MediaWiki 1.47) ─────────────────────
wfLoadExtension( 'ParserFunctions' );
$wgPFEnableStringFunctions = true;

wfLoadExtension( 'Cite' );
wfLoadExtension( 'CategoryTree' );
wfLoadExtension( 'WikiEditor' );
wfLoadExtension( 'TemplateStyles' );
wfLoadExtension( 'MultimediaViewer' );
wfLoadExtension( 'PageImages' );
wfLoadExtension( 'TextExtracts' );

# VisualEditor (bundled; uses built-in Parsoid in MW 1.47)
wfLoadExtension( 'VisualEditor' );
$wgDefaultUserOptions['visualeditor-enable'] = 1;
$wgVisualEditorAvailableNamespaces = [
    NS_MAIN    => true,
    NS_USER    => true,
    NS_HELP    => true,
    NS_PROJECT => true,
];

# ── Extensions (added in Dockerfile) ────────────────────────────

# EmbedVideo (StarCitizenWiki fork) — privacy-first YouTube embeds
wfLoadExtension( 'EmbedVideo' );
$wgEmbedVideoRequireConsent          = true;   // click-to-load
$wgEmbedVideoFetchExternalThumbnails = false;  // no pre-loading from YouTube

# PluggableAuth + OpenID Connect — Cloudflare Access OIDC
wfLoadExtension( 'PluggableAuth' );

# Only load OpenIDConnect and configure the OIDC provider when
# credentials are present. In dev (no Cloudflare), this block is
# skipped so the extension doesn't crash on empty issuer URLs.
$oidcIssuer = getenv('OIDC_ISSUER_URL');
if ( $oidcIssuer ) {
    wfLoadExtension( 'OpenIDConnect' );

    $wgPluggableAuth_Config['Log in with Cloudflare'] = [
        'plugin' => 'OpenIDConnect',
        'data'   => [
            'providerURL'        => $oidcIssuer,
            'clientID'           => getenv('OIDC_CLIENT_ID'),
            'clientsecret'       => getenv('OIDC_CLIENT_SECRET'),
            // Use 'sub' (opaque Cloudflare ID) so auto-created accounts
            // never expose an email address as a username.
            'preferred_username' => 'sub',
        ],
    ];

    # Match pre-created accounts by email on first OIDC login.
    $wgOpenIDConnect_MigrateUsersByEmail = true;
}

# Local login: off in production, toggleable for break-glass access.
$wgPluggableAuth_EnableLocalLogin = filter_var(
    getenv('WIKI_ALLOW_LOCAL_LOGIN') ?: 'false',
    FILTER_VALIDATE_BOOLEAN
);

# ── Permissions ──────────────────────────────────────────────────

# Anonymous visitors: read-only
$wgGroupPermissions['*']['read']              = true;
$wgGroupPermissions['*']['edit']              = false;
$wgGroupPermissions['*']['createpage']        = false;
$wgGroupPermissions['*']['createaccount']     = false;
$wgGroupPermissions['*']['autocreateaccount'] = true;  // required for OIDC flow

# Registered contributors
$wgGroupPermissions['user']['edit']              = true;
$wgGroupPermissions['user']['createpage']        = true;
$wgGroupPermissions['user']['createtalk']        = true;
$wgGroupPermissions['user']['upload']            = true;
$wgGroupPermissions['user']['reupload']          = true;
$wgGroupPermissions['user']['move']              = true;
$wgGroupPermissions['user']['editmyprivateinfo'] = true;

# Sysop (Tom's group)
$wgGroupPermissions['sysop']['block']   = true;
$wgGroupPermissions['sysop']['delete']  = true;
$wgGroupPermissions['sysop']['protect'] = true;

# ── Privacy ──────────────────────────────────────────────────────

# No email functionality (no mail server)
$wgEnableEmail     = false;
$wgEnableUserEmail = false;

# Never log IP addresses publicly
$wgPutIPinRC = false;

# No external images, no referrer leaking
$wgAllowExternalImages = false;
$wgReferrerPolicy      = 'no-referrer';

# Serve everything locally — no CDN fonts/JS
$wgAllowSiteCSSOnRestrictedPages = false;

# ── Content licence (single setting, easy to change) ─────────────
$wgRightsUrl  = getenv('MW_RIGHTS_URL')  ?: 'https://creativecommons.org/licenses/by-nc-sa/4.0/';
$wgRightsText = getenv('MW_RIGHTS_TEXT') ?: 'Creative Commons Attribution-NonCommercial-ShareAlike 4.0';
$wgRightsIcon = getenv('MW_RIGHTS_ICON') ?: "$wgResourceBasePath/resources/assets/licenses/cc-by-nc-sa.png";

# ── Search engine indexing ───────────────────────────────────────
$wgDefaultRobotPolicy = getenv('MW_ROBOT_POLICY') ?: 'index,follow';
$wgNamespaceRobotPolicies = [
    NS_USER      => 'noindex,nofollow',
    NS_USER_TALK => 'noindex,nofollow',
    NS_TALK      => 'noindex,nofollow',
    NS_SPECIAL   => 'noindex,nofollow',
];

# ── Logo and favicon (replace placeholder files) ─────────────────
$wgLogos = [
    '1x'   => "$wgResourceBasePath/resources/assets/logo-wiki.png",
    'icon'  => "$wgResourceBasePath/resources/assets/logo-icon.png",
];
$wgFavicon = "$wgResourceBasePath/resources/assets/favicon.ico";

# ── Sessions ─────────────────────────────────────────────────────
$wgObjectCacheSessionExpiry = 3600; // 1-hour sessions

# ── Footer ───────────────────────────────────────────────────────
# Links to policy pages (seeded in the wiki)
$wgFooterIcons['poweredby']['mediawiki']['url'] = '';

# ── Debug (off in production) ────────────────────────────────────
$wgShowExceptionDetails  = filter_var( getenv('MW_DEBUG') ?: 'false', FILTER_VALIDATE_BOOLEAN );
$wgShowDBErrorBacktrace  = filter_var( getenv('MW_DEBUG') ?: 'false', FILTER_VALIDATE_BOOLEAN );
