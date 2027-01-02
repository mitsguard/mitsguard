#!/usr/local/bin/php
<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 *
 * Keeps the protection up to date (runs as root via configd):
 *   protection.php refresh   every night: new attack rules and block lists
 *   protection.php catchup   after a start or an update: repair what is missing
 */

require_once(__DIR__ . '/protection_lib.php');

use OPNsense\Core\Backend;
use OPNsense\Core\Config;

$self = fopen('/tmp/edition-protection.lock', 'c');
if (!flock($self, LOCK_EX | LOCK_NB)) {
    exit(0);
}
$backend = new Backend();

if (($argv[1] ?? '') === 'refresh') {
    if (!wait_online(600)) {
        protection_log('no new rules and lists: the internet is not reachable', LOG_ERR);
        exit(1);
    }
    if (ids_enabled()) {
        $before = rule_state();
        $count = fetch_rules();
        if ($count > 0 && rule_state() !== $before) {
            load_rules($backend);
        }
        protection_log("$count attack rules installed", $count > 0 ? LOG_NOTICE : LOG_ERR);
    }
    if (dnsbl_enabled()) {
        $backend->configdRun('unbound dnsbl', false, 900);
        protection_log('block lists updated');
    }
    exit(0);
}

if (($argv[1] ?? '') === 'catchup') {
    if (!is_file(PROTECTION_STATE)) {
        exit(0); /* no protection level chosen */
    }
    if (!is_file(PROTECTION_MARKER)) {
        upgrade_old($backend);
    }
    /* keep trying for two hours; after that the night job and the next start try again */
    for ($end = time() + 7200; time() < $end; sleep(60)) {
        Config::getInstance()->forceReload();
        $rules = ids_enabled() && rule_count() === 0;
        $lists = dnsbl_enabled() && !dnsbl_loaded();
        if (!$rules && !$lists) {
            exit(0);
        }
        if (!wait_online(300)) {
            continue;
        }
        if ($rules && ($count = fetch_rules()) > 0) {
            load_rules($backend);
            protection_log("$count attack rules installed, they were missing");
        }
        if ($lists) {
            $backend->configdRun('unbound dnsbl', false, 900);
        }
    }
    exit(1);
}

fwrite(STDERR, "usage: protection.php refresh|catchup\n");
exit(64);
