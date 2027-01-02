#!/usr/local/bin/php
<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 *
 * Applies a security profile (runs as root via configd: "edition apply <profile>").
 * Several profiles are joined with a dash ("home-gaming"): everything in any of them is on.
 *   - Suricata IPS (netmap) on WAN with the profile's ET Open rule sets, matching
 *     alerts turned into drops by one policy. Rules and block lists are renewed every night.
 *   - Unbound DNS blocklist entry with the profile's lists.
 *   - CrowdSec agent and firewall bouncer on.
 * Progress is written to /tmp/edition-progress.json for the overview page.
 */

require_once(__DIR__ . '/protection_lib.php');

use OPNsense\Core\Backend;
use OPNsense\Core\Config;

const PROGRESS = '/tmp/edition-progress.json';
const STATE = '/usr/local/etc/edition/profile.json';
const LOCK = '/tmp/edition-apply.lock';

/* brand.conf is shared with sh, so it uses # comments, which PHP's INI parser rejects */
$brand = @parse_ini_string(preg_replace('/^\s*#.*$/m', '', (string)@file_get_contents('/usr/local/share/edition/brand.conf'))) ?: [];
$label = ($brand['PRODUCT_NAME'] ?? 'Edition') . ' profile';

$progress = ['state' => 'running', 'profile' => null, 'steps' => [], 'message' => '', 'started' => time(), 'updated' => time()];

function progress(string $step, string $status, string $detail = '')
{
    global $progress;
    $found = false;
    foreach ($progress['steps'] as &$s) {
        if ($s['step'] === $step) {
            $s['status'] = $status;
            $s['detail'] = $detail;
            $found = true;
        }
    }
    unset($s);
    if (!$found) {
        $progress['steps'][] = ['step' => $step, 'status' => $status, 'detail' => $detail];
    }
    $progress['updated'] = time();
    $tmp = PROGRESS . '.tmp';
    file_put_contents($tmp, json_encode($progress, JSON_UNESCAPED_SLASHES));
    chmod($tmp, 0644);
    rename($tmp, PROGRESS);
}

function finish(string $state, string $message)
{
    global $progress;
    $progress['state'] = $state;
    $progress['message'] = $message;
    progress('Finished', $state === 'done' ? 'ok' : 'error', $message);
    exit($state === 'done' ? 0 : 1);
}

/* This script runs for minutes. Read the settings again before every change, so that
 * what somebody saved in the meantime is not lost. save() releases the lock. */
function fresh()
{
    Config::getInstance()->unlock()->lock();
}

function save_model($model)
{
    $model->serializeToConfig();
    Config::getInstance()->save();
}

/* --- arguments and lock -------------------------------------------------- */

$name = $argv[1] ?? '';
$profiles = json_decode((string)file_get_contents(__DIR__ . '/profiles.json'), true) ?: [];
$chosen = preg_match('/^[a-z]{1,16}(-[a-z]{1,16}){0,9}$/', $name) ? array_unique(explode('-', $name)) : [];
if (empty($chosen) || array_diff($chosen, array_keys($profiles))) {
    $progress['profile'] = $name;
    finish('error', 'Unknown profile.');
}
$chosen = array_values(array_intersect(array_keys($profiles), $chosen));
$name = implode('-', $chosen);
$profile = ['name' => [], 'ids_rulesets' => [], 'dnsbl' => []];
foreach ($chosen as $id) {
    $profile['name'][] = $profiles[$id]['name'];
    $profile['ids_rulesets'] = array_merge($profile['ids_rulesets'], $profiles[$id]['ids_rulesets']);
    $profile['dnsbl'] = array_merge($profile['dnsbl'], $profiles[$id]['dnsbl']);
}
$profile['name'] = implode(' + ', $profile['name']);
$profile['ids_rulesets'] = array_values(array_unique($profile['ids_rulesets']));
/* the ad lists contain each other: keep the strongest one, which saves memory */
$ads = array_values(array_intersect(['hgz005', 'hgz002', 'hgz001'], $profile['dnsbl']));
$profile['dnsbl'] = array_values(array_diff(array_unique($profile['dnsbl']), array_slice($ads, 1)));
$light = low_memory();
if ($light) {
    $profile['dnsbl'] = light_lists($profile['dnsbl']);
}
$progress['profile'] = $name;

$lock = fopen(LOCK, 'c');
if (!$lock || !flock($lock, LOCK_EX | LOCK_NB)) {
    exit(1); /* another run is active; leave its progress file alone */
}

$backend = new Backend();

try {
    /* --- 1. Suricata: enable rule sets ----------------------------------- */
    progress('Intrusion prevention: rule sets', 'running');
    fresh();
    $ids = new \OPNsense\IDS\IDS();
    $wanted = array_values(array_unique($profile['ids_rulesets']));
    /* rule sets enabled by a previous profile but not by this one are switched off;
     * rule sets the administrator enabled by hand are left alone */
    $previous = json_decode((string)@file_get_contents(STATE), true)['ids_rulesets'] ?? [];
    foreach ($ids->files->file->iterateItems() as $file) {
        $fn = (string)$file->filename;
        if (in_array($fn, $wanted, true)) {
            $file->enabled = '1';
        } elseif (in_array($fn, $previous, true)) {
            $file->enabled = '0';
        }
    }
    $existing = [];
    foreach ($ids->files->file->iterateItems() as $file) {
        $existing[] = (string)$file->filename;
    }
    foreach (array_diff($wanted, $existing) as $filename) {
        $node = $ids->files->file->Add();
        $node->filename = $filename;
        $node->enabled = '1';
    }
    $ids->general->enabled = '1';
    $ids->general->mode = 'netmap';
    $ids->general->interfaces = 'wan';
    $ids->general->promisc = '0';
    save_model($ids);
    progress('Intrusion prevention: rule sets', 'ok', count($wanted) . ' ET Open rule sets enabled');

    /* --- 2. Suricata: drop policy + nightly updates (reload model so the
     *        new rule sets are valid relation targets) --------------------- */
    progress('Intrusion prevention: drop policy', 'running');
    fresh();
    $ids = new \OPNsense\IDS\IDS();
    $uuids = [];
    foreach ($ids->files->file->iterateItems() as $uuid => $file) {
        if (in_array((string)$file->filename, $wanted, true)) {
            $uuids[] = $uuid;
        }
    }
    $policy = null;
    foreach ($ids->policies->policy->iterateItems() as $p) {
        if ((string)$p->description === $label) {
            $policy = $p;
        }
    }
    if ($policy === null) {
        $policy = $ids->policies->policy->Add();
    }
    $policy->enabled = '1';
    $policy->prio = '0';
    $policy->action = 'alert';
    $policy->rulesets = implode(',', $uuids);
    $policy->new_action = 'drop';
    $policy->description = $label;

    $ids->serializeToConfig(false, true);
    Config::getInstance()->save();
    daily_job($backend);
    touch(PROTECTION_MARKER);
    add_swap();
    progress('Intrusion prevention: drop policy', 'ok', 'Matching alerts are dropped; rules and lists are renewed every night');

    /* --- 3. Suricata: download rules and (re)start ------------------------ */
    progress('Intrusion prevention: download and start', 'running', 'Downloading rules, this can take a few minutes');
    $r = trim($backend->configdRun('template reload OPNsense/IDS'));
    if ($r !== 'OK') {
        throw new \Exception('IDS template error: ' . $r);
    }
    /* the network may have been restarted a moment ago: wait until the internet is there */
    $online = wait_online(150);
    $rules = $online ? fetch_rules() : rule_count();
    $status = trim($backend->configdRun('ids status'));
    $backend->configdRun(strpos($status, 'is running') !== false ? 'ids restart' : 'ids start', false, 300);
    $status = trim($backend->configdRun('ids status'));
    progress(
        'Intrusion prevention: download and start',
        strpos($status, 'is running') !== false && $rules > 0 ? 'ok' : 'warning',
        $rules === 0 ? 'The attack rules could not be downloaded yet. The firewall keeps trying by itself.' :
            (strpos($status, 'is running') !== false ? 'Suricata is running in IPS mode on WAN with ' . number_format($rules) . ' rules'
            : 'Suricata did not start yet. Check that WAN is connected, then open Services > Intrusion Detection.')
    );

    /* --- 4. DNS blocklists ------------------------------------------------ */
    progress('DNS filtering', 'running');
    fresh();
    $unbound = new \OPNsense\Unbound\Unbound();
    $entry = null;
    foreach ($unbound->dnsbl->blocklist->iterateItems() as $b) {
        if ((string)$b->description === $label) {
            $entry = $b;
        }
    }
    if ($entry === null) {
        $entry = $unbound->dnsbl->blocklist->Add();
    }
    /* Use only list codes this OPNsense version offers: upstream adds and retires lists. */
    $offered = [];
    $collect = function ($nodes) use (&$collect, &$offered) {
        foreach ($nodes as $key => $node) {
            if (is_array($node) && array_key_exists('selected', $node)) {
                $offered[] = (string)$key;
            } elseif (is_array($node)) {
                $collect($node);
            }
        }
    };
    $collect($entry->type->getNodeData());
    $codes = array_values(array_intersect($profile['dnsbl'], $offered));
    $skipped = array_values(array_diff($profile['dnsbl'], $offered));
    if (empty($codes)) {
        throw new \Exception('none of the profile\'s DNS blocklists exist in this OPNsense version');
    }
    $entry->enabled = '1';
    $entry->type = implode(',', $codes);
    $entry->description = $label;
    save_model($unbound);
    $backend->configdRun('template reload OPNsense/Unbound/*');
    $backend->configdRun('unbound dnsbl', false, 900);
    if (!dnsbl_loaded()) {
        sleep(15);
        $backend->configdRun('unbound dnsbl', false, 900);
    }
    $lists = dnsbl_loaded();
    progress('DNS filtering', $lists ? 'ok' : 'warning', !$lists ? 'The lists could not be downloaded yet. The firewall keeps trying by itself.' :
        count($codes) . ' blocklists active' . ($light ? ', in the small version because this firewall has less than 8 GB of memory' : '') .
        (empty($skipped) ? '' : ' (not available in this version: ' . implode(', ', $skipped) . ')'));

    /* --- 5. CrowdSec ------------------------------------------------------ */
    if (class_exists('\OPNsense\CrowdSec\General')) {
        progress('Community blocklists (CrowdSec)', 'running');
        fresh();
        $cs = new \OPNsense\CrowdSec\General();
        $cs->agent_enabled = '1';
        $cs->lapi_enabled = '1';
        $cs->firewall_bouncer_enabled = '1';
        $cs->rules_enabled = '1';
        save_model($cs);
        $backend->configdRun('crowdsec reconfigure', false, 300);
        progress('Community blocklists (CrowdSec)', 'ok', 'Agent and firewall bouncer enabled');
    }

    /* --- done --------------------------------------------------------------- */
    @mkdir(dirname(STATE), 0700, true);
    file_put_contents(STATE, json_encode([
        'profile' => $name,
        'name' => $profile['name'],
        'applied_at' => time(),
        'ids_rulesets' => $wanted,
    ]));
    /* also when the person left the setup guide while this was running */
    fresh();
    $setup = new \OPNsense\Edition\Setup();
    $setup->protection = 'done';
    save_model($setup);
    exec('/bin/sync'); /* a power cut right after the setup must not undo it */
    if ($rules === 0 || !$lists) {
        $backend->configdRun('edition catchup', true);
        finish('done', $profile['name'] . ' is switched on, but the ' . ($rules === 0 ? 'attack rules' : 'block lists') .
            ' could not be downloaded yet. The firewall keeps trying by itself. Check the internet connection.');
    }
    finish('done', $profile['name'] . ' profile applied.');
} catch (\Throwable $e) {
    syslog(LOG_ERR, 'edition apply_profile: ' . $e->getMessage());
    finish('error', 'Could not apply the profile: ' . $e->getMessage());
}
