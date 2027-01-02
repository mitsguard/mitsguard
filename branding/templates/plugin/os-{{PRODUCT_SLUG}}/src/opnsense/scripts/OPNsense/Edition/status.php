#!/usr/local/bin/php
<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 *
 * Prints the security status of this firewall as JSON (runs as root via configd).
 */

require_once(__DIR__ . '/protection_lib.php');

use OPNsense\Core\Backend;

use OPNsense\Core\Config;

$cfg = Config::getInstance()->object();

/* brand.conf is shared with sh, so it uses # comments, which PHP's INI parser rejects */
$brand = @parse_ini_string(preg_replace('/^\s*#.*$/m', '', (string)@file_get_contents('/usr/local/share/edition/brand.conf'))) ?: [];
$core = json_decode((string)@file_get_contents('/usr/local/opnsense/version/core'), true) ?: [];
$profiles = json_decode((string)@file_get_contents(__DIR__ . '/profiles.json'), true) ?: [];
$applied = json_decode((string)@file_get_contents('/usr/local/etc/edition/profile.json'), true) ?: null;

/* the first look after an update from 1.2.0 or older: repair what those versions left out */
if (is_file(PROTECTION_STATE) && !is_file(PROTECTION_MARKER)) {
    (new Backend())->configdRun('edition catchup', true);
}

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
$ruleCount = $idsOn ? rule_count() : 0;
check(
    $checks, 'ips', 'protection', $ipsMode && $ruleCount > 0,
    'Intrusion prevention (Suricata)',
    $ipsMode ? ($ruleCount > 0 ? 'Suricata blocks attacks inline on: ' . (string)$ids->interfaces . ', with ' . number_format($ruleCount) . ' rules.'
            : 'No attack rules are installed, so nothing is blocked. Check the internet connection, then press "Update rules now".')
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
    $checks, 'dnsbl', 'protection', $unboundOn && $dnsblOn && dnsbl_loaded(),
    'DNS filtering',
    ($unboundOn && $dnsblOn && dnsbl_loaded()) ? 'Malicious and unwanted domains are blocked for every device.'
        : ($dnsblOn && $unboundOn ? 'The block lists are not downloaded yet. Check the internet connection.' : 'No DNS blocklist is active. Apply a security profile below.'),
    '/ui/unbound/dnsbl/index', 2
);

/* --- Feature hub -------------------------------------------------------- */

/*
 * Every feature with a plain description and a direct link to its settings
 * page. "model" is the plugin's MVC model directory: when it is missing the
 * plugin was removed and the card offers the plugin page instead. "on" is
 * set only where the switch is known for certain; otherwise the card just
 * says "Ready to set up". Links checked against OPNsense 26.7 menus.
 */
$M = '/usr/local/opnsense/mvc/app/models/OPNsense/';
$features = [];
function feature(array &$features, string $group, string $name, string $purpose, string $link, ?string $model = null, ?bool $on = null)
{
    $installed = $model === null || is_dir($model);
    $features[] = compact('group', 'name', 'purpose', 'link', 'installed', 'on');
}

$wgOn = (string)($cfg->OPNsense->wireguard->general->enabled ?? '') === '1';
$cpOn = false;
if (isset($cfg->OPNsense->captiveportal->zones->zone)) {
    foreach ($cfg->OPNsense->captiveportal->zones->zone as $z) {
        $cpOn = $cpOn || (string)$z->enabled === '1';
    }
}

feature($features, 'protect', 'Intrusion prevention', 'Blocks attacks and exploits in network traffic (Suricata).', '/ui/ids', null, $ipsMode);
feature($features, 'protect', 'Community blocklists', 'Blocks IP addresses that attack other users worldwide (CrowdSec).', '/ui/crowdsec/general/index', $M . 'CrowdSec', $csOn);
feature($features, 'protect', 'DNS filtering', 'Blocks malware, phishing, ads or adult sites for every device.', '/ui/unbound/dnsbl/index', null, $unboundOn && $dnsblOn);
feature($features, 'protect', 'Web proxy and antivirus', 'Filters web access and scans downloads for viruses (Squid, ClamAV).', '/ui/proxy', $M . 'Proxy');
feature($features, 'protect', 'Proxy single sign-on', 'Users browse with their Active Directory login, no extra password.', '/ui/proxysso', $M . 'ProxySSO');
feature($features, 'protect', 'Mail filtering', 'Mail relay that removes spam and viruses before your mail server (Postfix, Rspamd).', '/ui/rspamd', $M . 'Rspamd');
feature($features, 'protect', 'Wazuh SIEM agent', 'Sends firewall events to a Wazuh security platform.', '/ui/wazuhagent/', $M . 'WazuhAgent');

feature($features, 'connect', 'WireGuard VPN', 'Fast, modern VPN for staff and between offices.', '/ui/wireguard/general#instances', null, $wgOn);
feature($features, 'connect', 'OpenVPN', 'Classic remote-access VPN with ready-made client files.', '/ui/openvpn/instances');
feature($features, 'connect', 'IPsec site-to-site', 'Connect to other offices, also when they have a firewall of another brand.', '/ui/ipsec/connections');
feature($features, 'connect', 'Tailscale zero-trust access', 'Remote access without opening ports, even behind CGNAT.', '/ui/tailscale/settings', $M . 'Tailscale');
feature($features, 'connect', 'RADIUS server', 'Wi-Fi Enterprise (802.1X) and central logins for switches and VPN.', '/ui/freeradius/general/index', $M . 'Freeradius');
feature($features, 'connect', 'Guest portal', 'Login page and vouchers for guest Wi-Fi.', '/ui/captiveportal', null, $cpOn);
feature($features, 'connect', 'Dynamic DNS', 'Keeps a host name pointing at a changing WAN address.', '/ui/dyndns/', $M . 'DynDNS');

feature($features, 'network', 'Multi-WAN and failover', 'Use several internet lines with automatic failover (SD-WAN).', '/ui/routing/gateway_groups');
feature($features, 'network', 'Dynamic routing', 'BGP, OSPF, OSPFv3, RIP and BFD (FRR).', '/ui/quagga/general/index', $M . 'Quagga');
feature($features, 'network', 'Load balancer and reverse proxy', 'Publish internal web servers safely and spread the load (HAProxy).', '/ui/haproxy', $M . 'HAProxy');
feature($features, 'network', 'Traffic shaping', 'Guarantee bandwidth for calls and limit heavy users.', '/ui/trafficshaper#pipes');
feature($features, 'network', 'VLANs', 'Separate networks for staff, guests, cameras and IoT.', '/ui/interfaces/vlan');
feature($features, 'network', 'Discovery across VLANs', 'Printers, AirPlay and Chromecast work between networks.', '/ui/mdnsrepeater', $M . 'MDNSRepeater');
feature($features, 'network', 'Broadcast relay', 'Relays game and device discovery broadcasts between networks.', '/ui/udpbroadcastrelay', $M . 'UDPBroadcastRelay');
feature($features, 'network', 'Multicast / IPTV', 'Forwards IPTV and other multicast streams.', '/services_igmpproxy.php', $M . 'IGMPProxy');
feature($features, 'network', 'Wake on LAN', 'Switch on computers remotely.', '/ui/wol', $M . 'Wol');

feature($features, 'monitor', 'Traffic insight', 'See which hosts and applications use the network (ntopng).', '/ui/ntopng/general/index', $M . 'Ntopng');
feature($features, 'monitor', 'Reports', 'Traffic history per interface, host and port.', '/ui/diagnostics/networkinsight');
feature($features, 'monitor', 'Service watchdog', 'Restarts stopped services and sends e-mail alerts (Monit).', '/ui/monit');
feature($features, 'monitor', 'SNMP', 'Monitoring with PRTG, LibreNMS and other SNMP tools.', '/ui/netsnmp/general/index', $M . 'Netsnmp');
feature($features, 'monitor', 'Zabbix agent', 'Monitoring with Zabbix.', '/ui/zabbixagent', $M . 'ZabbixAgent');
feature($features, 'monitor', 'Switch neighbours', 'Shows which switch port the firewall is plugged into (LLDP).', '/ui/lldpd/general/index', $M . 'Lldpd');
feature($features, 'monitor', 'Disk health', 'Warns before a disk fails (S.M.A.R.T.).', '/ui/smart', $M . 'Smart');
feature($features, 'monitor', 'UPS', 'Shuts down cleanly when the power fails (NUT).', '/ui/nut/index', $M . 'Nut');

feature($features, 'maintain', 'Updates', 'Update {{PRODUCT_NAME}} and OPNsense with one button.', '/ui/edition/#updates');
feature($features, 'maintain', 'Backups', 'Download a backup or send one automatically to SFTP, Nextcloud or Git.', '/diag_backup.php');
feature($features, 'maintain', 'Certificates', 'Free Let\'s Encrypt certificates for the web GUI and services.', '/ui/acmeclient', $M . 'AcmeClient');
feature($features, 'maintain', 'High availability', 'Run two firewalls; the second takes over if the first fails (CARP).', '/ui/core/hasync');
feature($features, 'maintain', 'More plugins', 'Install further free plugins with one click.', '/ui/core/firmware#plugins');

/* --- Score -------------------------------------------------------------- */

$total = 0;
$got = 0;
foreach ($checks as $c) {
    $total += $c['weight'];
    $got += $c['ok'] ? $c['weight'] : 0;
}

/* what a level blocks, in words: an item belongs to a level that has one of its lists */
$items = json_decode((string)@file_get_contents(__DIR__ . '/items.json'), true) ?: [];
$profileList = [];
foreach ($profiles as $key => $p) {
    $profileList[] = [
        'id' => $key,
        'name' => $p['name'] ?? $key,
        'summary' => $p['summary'] ?? '',
        'rulesets' => count($p['ids_rulesets'] ?? []),
        'dnsbl' => count($p['dnsbl'] ?? []),
        'items' => array_values(array_column(array_filter($items, function ($i) use ($p) {
            return array_intersect($i['ids_rulesets'], $p['ids_rulesets'] ?? []) || array_intersect($i['dnsbl'], $p['dnsbl'] ?? []);
        }), 'id')),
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
        /* the file also names the OPNsense version of the image; show the one that runs now */
        'version' => trim(preg_replace('/\s*\(.*$/', '', (string)@file_get_contents('/usr/local/share/edition/VERSION')))
            . ' (' . ($core['CORE_PRODUCT'] ?? 'OPNsense') . ' ' . ($core['CORE_PKGVERSION'] ?? '') . ')',
        'opnsense' => ($core['CORE_PRODUCT'] ?? 'OPNsense') . ' ' . ($core['CORE_PKGVERSION'] ?? ''),
        'hostname' => (string)$cfg->system->hostname . '.' . (string)$cfg->system->domain,
    ],
    'icon' => is_file('/usr/local/share/edition/icon.svg')
        ? 'data:image/svg+xml;base64,' . base64_encode((string)file_get_contents('/usr/local/share/edition/icon.svg'))
        : null,
    'score' => $total > 0 ? (int)round(100 * $got / $total) : 0,
    'checks' => $checks,
    'profiles' => $profileList,
    'items' => array_map(fn($i) => ['id' => $i['id'], 'name' => $i['name']], $items),
    'features' => $features,
    'applied' => $applied,
    'rules' => $ruleCount,
    'rules_time' => (int)@filemtime('/usr/local/etc/suricata/installed_rules.yaml'),
    'light' => low_memory(),
], JSON_UNESCAPED_SLASHES) . PHP_EOL;
