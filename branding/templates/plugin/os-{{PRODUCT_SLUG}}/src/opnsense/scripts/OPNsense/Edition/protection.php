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
        $complete = update_lists($backend);
        protection_log($complete ? 'block lists updated' : 'not all block lists could be updated', $complete ? LOG_NOTICE : LOG_ERR);
    }
    exit(0);
}

if (($argv[1] ?? '') === 'catchup') {
    settle_interfaces();
    $old = is_file(PROTECTION_STATE) && !is_file(PROTECTION_MARKER);
    if ($old) {
        upgrade_old($backend);
    }
    /* keep trying for two hours; after that the night job and the next start try again */
    $pause = 60;
    for ($end = time() + 7200; time() < $end; sleep($pause)) {
        Config::getInstance()->forceReload();
        $rules = ids_enabled() && rule_count() === 0;
        $lists = dnsbl_enabled() && (!dnsbl_loaded() || is_file(PROTECTION_LISTS));
        $pause = $rules || !dnsbl_loaded() ? 60 : 900; /* only a part of a list is missing: no hurry */
        if (!$rules && !$lists) {
            if ($old && dnsbl_enabled()) {
                activate_lists(); /* older versions did not do this */
            }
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
            update_lists($backend);
        }
    }
    exit(1);
}

fwrite(STDERR, "usage: protection.php refresh|catchup\n");
exit(64);
