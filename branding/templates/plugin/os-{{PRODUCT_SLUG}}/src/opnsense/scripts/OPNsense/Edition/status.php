#!/usr/local/bin/php
<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 *
 * Prints the security status of this firewall as JSON (runs as root via configd).
 */

require_once('script/load_phalcon.php');

use OPNsense\Core\Config;

$cfg = Config::getInstance()->object();

/* brand.conf is shared with sh, so it uses # comments, which PHP's INI parser rejects */
$brand = @parse_ini_string(preg_replace('/^\s*#.*$/m', '', (string)@file_get_contents('/usr/local/share/edition/brand.conf'))) ?: [];
$core = json_decode((string)@file_get_contents('/usr/local/opnsense/version/core'), true) ?: [];
$profiles = json_decode((string)@file_get_contents(__DIR__ . '/profiles.json'), true) ?: [];
$applied = json_decode((string)@file_get_contents('/usr/local/etc/edition/profile.json'), true) ?: null;

$checks = [];
function check(array &$checks, string $id, string $group, bool $ok, string $title, string $detail, string $link, int $weight = 1)
{
    $checks[] = compact('id', 'group', 'ok', 'title', 'detail', 'link', 'weight');
}

/* --- Access ------------------------------------------------------------- */

$rootHash = '';
foreach ($cfg->system->user as $user) {
    if ((string)$user->name === 'root') {
        $rootHash = (string)$user->password;
    }
}
$factoryPw = $rootHash !== '' && password_verify('opnsense', $rootHash);
$initialPw = file_exists('/conf/edition-initial-password');
check(
    $checks, 'password', 'access', !$factoryPw && !$initialPw,
    'Personal root password',
    $factoryPw ? 'The root account still uses the factory password "opnsense". Change it now.'
        : ($initialPw ? 'The root account still uses the initial password from first boot.' : 'The root password has been changed.'),
    '/ui/auth/user', 3
);

$totpServers = [];
foreach ($cfg->system->authserver as $srv) {
    if ((string)$srv->type === 'totp') {
        $totpServers[] = (string)$srv->name;
    }
}
$authModes = array_filter(explode(',', (string)$cfg->system->webgui->authmode));
$totpInUse = count(array_intersect($totpServers, $authModes)) > 0;
check(
    $checks, 'totp', 'access', $totpInUse,
    'Two-factor login',
    $totpInUse ? 'Web GUI logins require a one-time code.' : 'Add a TOTP server and use it for web GUI logins.',
    '/system_authservers.php', 2
);

$guiIfs = array_filter(explode(',', (string)$cfg->system->webgui->interfaces));
$guiLanOnly = !empty($guiIfs) && !in_array('wan', $guiIfs, true);
check(
    $checks, 'gui', 'access', $guiLanOnly,
    'Web GUI limited to inside networks',
    $guiLanOnly ? 'The web GUI listens on: ' . implode(', ', $guiIfs) . '.'
        : 'The web GUI listens on all interfaces. Limit it to LAN (or a management network).',
    '/system_advanced_admin.php', 2
);

$sshOn = !empty((string)$cfg->system->ssh->enabled);
$sshSafe = !$sshOn || (empty((string)$cfg->system->ssh->passwordauth) && empty((string)$cfg->system->ssh->permitrootlogin));
check(
    $checks, 'ssh', 'access', $sshSafe,
    'SSH off or key-only',
    !$sshOn ? 'SSH is switched off.' : ($sshSafe ? 'SSH accepts keys only, no root password login.'
        : 'SSH allows password or root logins. Use keys only.'),
    '/system_advanced_admin.php', 2
);

/* --- Protection --------------------------------------------------------- */

$wan = $cfg->interfaces->wan ?? null;
$wanBlock = $wan !== null && !empty((string)$wan->blockpriv) && !empty((string)$wan->blockbogons);
check(
    $checks, 'wanblock', 'protection', $wanBlock,
    'WAN blocks private and bogon networks',
    $wanBlock ? 'Spoofed and unroutable addresses are dropped on WAN.' : 'Enable "Block private networks" and "Block bogon networks" on WAN.',
    '/interfaces.php?if=wan', 1
);

$ids = $cfg->OPNsense->IDS->general ?? null;
$idsOn = $ids !== null && (string)$ids->enabled === '1';
$ipsMode = $idsOn && in_array((string)$ids->mode, ['netmap', 'divert'], true);
check(
    $checks, 'ips', 'protection', $ipsMode,
    'Intrusion prevention (Suricata)',
    $ipsMode ? 'Suricata blocks attacks inline on: ' . (string)$ids->interfaces . '.'
        : ($idsOn ? 'Suricata only detects (IDS). Apply a profile or switch to IPS mode.' : 'Suricata is off. Apply a security profile below.'),
    '/ui/ids', 3
);

$cs = $cfg->OPNsense->crowdsec->general ?? null;
$csInstalled = file_exists('/usr/local/etc/rc.d/oscrowdsec');
$csOn = $csInstalled && $cs !== null && (string)$cs->agent_enabled === '1' && (string)$cs->firewall_bouncer_enabled === '1';
check(
    $checks, 'crowdsec', 'protection', $csOn,
    'Community blocklists (CrowdSec)',
    $csOn ? 'Known attacker IPs are blocked automatically.' : ($csInstalled ? 'Enable the CrowdSec agent and firewall bouncer.' : 'Install the os-crowdsec plugin.'),
    '/ui/crowdsec/general/index', 2
);

$dnsblOn = false;
if (isset($cfg->OPNsense->unboundplus->dnsbl->blocklist)) {
    foreach ($cfg->OPNsense->unboundplus->dnsbl->blocklist as $bl) {
        if ((string)$bl->enabled === '1' && (string)$bl->type !== '') {
            $dnsblOn = true;
        }
    }
}
$unboundOn = (string)($cfg->OPNsense->unboundplus->general->enabled ?? '') === '1';
check(
    $checks, 'dnsbl', 'protection', $unboundOn && $dnsblOn,
    'DNS filtering',
    ($unboundOn && $dnsblOn) ? 'Malicious and unwanted domains are blocked for every device.'
        : 'No DNS blocklist is active. Apply a security profile below.',
    '/ui/unbound/dnsbl/index', 2
);

/* --- Score -------------------------------------------------------------- */

$total = 0;
$got = 0;
foreach ($checks as $c) {
    $total += $c['weight'];
    $got += $c['ok'] ? $c['weight'] : 0;
}

$profileList = [];
foreach ($profiles as $key => $p) {
    $profileList[] = [
        'id' => $key,
        'name' => $p['name'] ?? $key,
        'summary' => $p['summary'] ?? '',
        'rulesets' => count($p['ids_rulesets'] ?? []),
        'dnsbl' => count($p['dnsbl'] ?? []),
    ];
}

echo json_encode([
    'product' => [
        'name' => $brand['PRODUCT_NAME'] ?? 'Firewall',
        'tagline' => $brand['TAGLINE'] ?? '',
        'company' => $brand['COMPANY_NAME'] ?? '',
        'company_url' => $brand['COMPANY_URL'] ?? '',
        'site_url' => $brand['SITE_URL'] ?? '',
        'github_url' => $brand['GITHUB_URL'] ?? '',
        'version' => trim((string)@file_get_contents('/usr/local/share/edition/VERSION')),
        'opnsense' => ($core['CORE_PRODUCT'] ?? 'OPNsense') . ' ' . ($core['CORE_PKGVERSION'] ?? ''),
        'hostname' => (string)$cfg->system->hostname . '.' . (string)$cfg->system->domain,
    ],
    'icon' => is_file('/usr/local/share/edition/icon.svg')
        ? 'data:image/svg+xml;base64,' . base64_encode((string)file_get_contents('/usr/local/share/edition/icon.svg'))
        : null,
    'score' => $total > 0 ? (int)round(100 * $got / $total) : 0,
    'checks' => $checks,
    'profiles' => $profileList,
    'applied' => $applied,
], JSON_UNESCAPED_SLASHES) . PHP_EOL;
