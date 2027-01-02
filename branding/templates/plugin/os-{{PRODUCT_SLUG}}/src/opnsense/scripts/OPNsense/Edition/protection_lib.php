<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 *
 * Functions shared by apply_profile.php, protection.php and status.php (they run as root).
 */

require_once('script/load_phalcon.php');

use OPNsense\Core\Backend;
use OPNsense\Core\Config;

const PROTECTION_STATE = '/usr/local/etc/edition/profile.json';
const PROTECTION_MARKER = '/usr/local/etc/edition/protection-1';
const PROTECTION_RULES = '/usr/local/etc/suricata/opnsense.rules';
const PROTECTION_LISTS = '/usr/local/etc/edition/lists-incomplete';
const PROTECTION_DNSBL = '/var/unbound/data/dnsbl.json';
/* block lists that need a lot of memory => the small version of the same list */
const PROTECTION_LIGHT = ['hgz011' => 'hgz013', 'hgz002' => 'hgz001', 'hgz005' => 'hgz006', 'hgz019' => 'hgz021'];

function protection_log(string $message, int $level = LOG_NOTICE)
{
    syslog($level, 'edition protection: ' . $message);
}

/** an "8 GB" machine reports a little less */
function low_memory(): bool
{
    return (int)trim((string)shell_exec('/sbin/sysctl -n hw.physmem')) < 7 * 1024 ** 3;
}

function light_lists(array $codes): array
{
    return array_values(array_unique(array_map(fn($code) => PROTECTION_LIGHT[$code] ?? $code, $codes)));
}

/** number of active attack rules that are installed for Suricata */
function rule_count(): int
{
    $count = 0;
    foreach (glob(PROTECTION_RULES . '/*.rules') ?: [] as $file) {
        $count += (int)shell_exec('/usr/bin/grep -cE "^(alert|drop|reject) " ' . escapeshellarg($file));
    }
    return $count;
}

function rule_state(): string
{
    return md5(implode('', array_map(fn($file) => $file . md5_file($file), glob(PROTECTION_RULES . '/*.rules') ?: [])));
}

/** true as soon as names are resolved and the server of the attack rules answers */
function wait_online(int $seconds): bool
{
    $end = time() + $seconds;
    do {
        $socket = @fsockopen('rules.emergingthreats.net', 443, $errno, $error, 10);
        if ($socket) {
            fclose($socket);
            return true;
        }
        sleep(5);
    } while (time() < $end);
    return false;
}

/** Downloads and installs the rules, without telling a running Suricata. Returns the number of rules. */
function fetch_rules(int $tries = 3): int
{
    $lock = fopen('/tmp/edition-rules.lock', 'c');
    flock($lock, LOCK_EX);
    for ($i = 1; $i <= $tries; $i++) {
        exec('/usr/local/opnsense/scripts/suricata/rule-updater.py && /usr/local/opnsense/scripts/suricata/installRules.py', $out, $code);
        $count = rule_count();
        if ($code === 0 && $count > 0) {
            return $count;
        }
        protection_log("attack rules: try $i of $tries failed (exit code $code, $count rules)", LOG_WARNING);
        if ($i < $tries) {
            sleep(15);
        }
    }
    return rule_count();
}

/** Loads the installed rules. Changing them live needs double the memory, so small machines restart instead. */
function load_rules(Backend $backend)
{
    $running = strpos($backend->configdRun('ids status'), 'is running') !== false;
    if ($running && !low_memory()) {
        exec('/bin/pkill -USR2 suricata');
    } else {
        $backend->configdRun($running ? 'ids restart' : 'ids start', false, 300);
    }
}

function ids_enabled(): bool
{
    return (string)(Config::getInstance()->object()->OPNsense->IDS->general->enabled ?? '') === '1';
}

function dnsbl_enabled(): bool
{
    foreach (Config::getInstance()->object()->OPNsense->unboundplus->dnsbl->blocklist ?? [] as $list) {
        if ((string)$list->enabled === '1') {
            return true;
        }
    }
    return false;
}

function dnsbl_loaded(): bool
{
    clearstatcache();
    return is_file(PROTECTION_DNSBL) && filesize(PROTECTION_DNSBL) > 0;
}

/** Most lists say at the top how many names they have. Returns the lists of which a part is missing. */
function short_lists(): array
{
    $short = [];
    preg_match_all('~^blocklists\.\S+?=(https?://\S+)~m', (string)@file_get_contents('/usr/local/etc/unbound/unbound-blocklists.conf'), $found);
    foreach (array_unique($found[1]) as $uri) {
        $cache = '/tmp/bl_cache/' . md5($uri);
        $head = is_file($cache) ? (string)file_get_contents($cache, false, null, 0, 8192) : '';
        if (preg_match('/^# (?:Number of entries|Entries): (\d+)/mi', $head, $total)) {
            $names = (int)shell_exec('/usr/bin/grep -cE "^[^#[:space:]]" ' . escapeshellarg($cache));
            if ($names < 0.98 * (int)$total[1]) {
                $short[] = $uri;
            }
        }
    }
    return $short;
}

/**
 * Makes new block lists count at once. Unbound looks for a new list at most once a minute, and only when it has to
 * look up a name. Sites that somebody opened before that stay open for hours, because Unbound remembers the
 * answer and OPNsense keeps it even over a restart. So: wait until the list is in use, then forget all answers.
 */
function activate_lists(int $seconds = 90)
{
    $log = '/var/log/resolver/latest.log';
    clearstatcache();
    $offset = (int)@filesize($log);
    $end = time() + $seconds;
    do {
        /* a name that nobody asked before; the answer does not matter */
        exec('/usr/bin/drill x' . bin2hex(random_bytes(8)) . '.example.com @127.0.0.1 >/dev/null 2>&1');
        sleep(3);
        $loaded = strpos((string)@file_get_contents($log, false, null, $offset), 'dnsbl_module: blocklist loaded') !== false;
    } while (!$loaded && time() < $end);
    exec('/usr/local/sbin/unbound-control -c /var/unbound/unbound.conf flush_zone . 2>&1', $out, $code);
    protection_log('block lists ' . ($loaded ? 'loaded' : 'checked') . ', remembered answers ' .
        ($code === 0 ? 'removed' : 'not removed: ' . implode(' ', $out)), $code === 0 ? LOG_NOTICE : LOG_WARNING);
}

/**
 * Renews the block lists. OPNsense keeps a list that broke off halfway, sometimes without an error, and does not
 * ask for it again for 20 hours. Such a list is thrown away and downloaded again. Returns false if a list is
 * still not complete; "catchup" then tries again later.
 */
function update_lists(Backend $backend, int $tries = 3): bool
{
    $log = '/var/log/resolver/latest.log';
    for ($i = 1; $i <= $tries; $i++) {
        clearstatcache();
        $start = time();
        $offset = (int)@filesize($log);
        $backend->configdRun('unbound dnsbl', false, 900);
        sleep(3); /* the log is written by another program */
        $new = (string)@file_get_contents($log, false, null, $offset);
        preg_match_all('~(?:error reading file|unable to download blocklist) from (https?://\S+)~', $new, $found);
        $short = short_lists();
        $broken = array_unique(array_merge($found[1], $short));
        if (empty($broken) && dnsbl_loaded()) {
            @unlink(PROTECTION_LISTS);
            activate_lists();
            return true;
        }
        foreach ($broken as $uri) {
            protection_log("block list not complete (try $i of $tries): $uri", LOG_WARNING);
            $cache = '/tmp/bl_cache/' . md5($uri);
            /* an older, complete file is better than nothing: keep that one */
            if (is_file($cache) && $i < $tries && (in_array($uri, $short, true) || filectime($cache) >= $start)) {
                unlink($cache);
            }
        }
        if ($i < $tries) {
            sleep(20);
        }
    }
    touch(PROTECTION_LISTS);
    if (dnsbl_loaded()) {
        activate_lists();
    }
    return false;
}

/**
 * Virtual network cards of the type virtio: packets that were waiting while the cable was unplugged get mixed up
 * with those of Suricata as soon as the cable is plugged in, and FreeBSD crashes. Throw them away in time.
 */
function settle_interfaces(int $seconds = 300)
{
    if (!ids_enabled()) {
        return;
    }
    $config = Config::getInstance()->object();
    $cards = [];
    foreach (explode(',', (string)$config->OPNsense->IDS->general->interfaces) as $name) {
        $card = $name !== '' ? (string)($config->interfaces->$name->if ?? '') : '';
        if (preg_match('/^vtnet\d+$/', $card)) {
            $cards[$card] = $card;
        }
    }
    for ($end = time() + $seconds; !empty($cards) && time() < $end; sleep(2)) {
        foreach ($cards as $card) {
            $state = (string)shell_exec("/sbin/ifconfig $card 2>/dev/null");
            if (strpos($state, 'status: no carrier') === false) {
                unset($cards[$card]); /* connected: nothing is waiting */
            } elseif (preg_match('/options=\S*NETMAP/', $state)) {
                exec("/sbin/ifconfig $card down; /sbin/ifconfig $card up");
                protection_log("$card has no cable: waiting packets removed");
                unset($cards[$card]);
            }
        }
    }
}

/** One job every night. The time is random, so that not all firewalls ask the servers at the same moment. */
function daily_job(Backend $backend)
{
    Config::getInstance()->unlock()->lock();
    $cron = new \OPNsense\Cron\Cron();
    $job = null;
    foreach ($cron->jobs->job->iterateItems() as $item) {
        if ((string)$item->origin === 'EditionProtection') {
            $job = $item;
        }
    }
    if ($job === null) {
        $job = $cron->jobs->job->Add();
        $job->origin = 'EditionProtection';
        $job->command = 'edition refresh';
        $job->minutes = (string)random_int(0, 59);
        $job->hours = (string)random_int(2, 5);
        $job->weekdays = '*';
        $job->description = '{{PRODUCT_NAME}}: new attack rules and block lists, every night';
    }
    $job->enabled = '1';
    $cron->serializeToConfig(false, true);
    Config::getInstance()->save();
    $backend->configdRun('cron restart');
}

/** Small machines get OPNsense's own 2 GB swap file, if there is no swap yet and the disk has room. */
function add_swap()
{
    exec('/usr/sbin/swapinfo -k | /usr/bin/tail -n +2', $swap);
    $type = trim((string)shell_exec('/bin/df -T /usr | /usr/bin/awk \'NR==2{print $2}\''));
    if (!low_memory() || !empty($swap) || $type !== 'ufs' || disk_free_space('/usr') < 6 * 1024 ** 3) {
        return;
    }
    $config = Config::getInstance();
    $config->unlock()->lock();
    $system = $config->object()->system;
    if (!isset($system->use_swap_file)) {
        $system->addChild('use_swap_file', '2048');
    }
    $config->save();
    exec('/bin/sh /usr/local/etc/rc.boot.d/swapon >/dev/null 2>&1');
    protection_log('swap file added, because this firewall has little memory');
}

/** Firewalls set up with version 1.2.0 or older: night job, and lists that fit the memory. Runs once. */
function upgrade_old(Backend $backend)
{
    touch(PROTECTION_MARKER);
    daily_job($backend);
    if (!low_memory()) {
        return;
    }
    add_swap();
    Config::getInstance()->unlock()->lock();
    $unbound = new \OPNsense\Unbound\Unbound();
    $changed = false;
    foreach ($unbound->dnsbl->blocklist->iterateItems() as $list) {
        $old = array_filter(explode(',', (string)$list->type));
        if ((string)$list->description === '{{PRODUCT_NAME}} profile' && light_lists($old) != $old) {
            $list->type = implode(',', light_lists($old));
            $changed = true;
        }
    }
    if (!$changed) {
        Config::getInstance()->unlock();
        return;
    }
    $unbound->serializeToConfig();
    Config::getInstance()->save();
    $backend->configdRun('template reload OPNsense/Unbound/*');
    if (wait_online(300)) {
        update_lists($backend);
    }
}
