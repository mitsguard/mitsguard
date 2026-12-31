#!/usr/local/bin/php
<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 *
 * Runs before the setup guide restarts the network. OPNsense's reload starts what the new settings
 * need, but does not stop what only the old ones needed: a DHCP client that still runs would put its
 * address back next to a fixed one, and an old PPPoE dial-up would stay connected.
 */

require_once('config.inc');
require_once('util.inc');
require_once('interfaces.inc');

$dhcp = [];
foreach (config_read_array('interfaces', false) as $interface) {
    if (isset($interface['enable']) && ($interface['ipaddr'] ?? '') === 'dhcp') {
        $dhcp[] = $interface['if'];
    }
}
foreach (glob('/var/run/dhclient.*.pid') ?: [] as $file) {
    $device = substr(basename($file, '.pid'), strlen('dhclient.'));
    if (!in_array($device, $dhcp, true)) {
        killbypid($file);
        interfaces_addresses_flush($device, 4);
        mwexecf('/usr/local/sbin/ifctl -4c -i %s', $device);
    }
}
$wan = config_read_array('interfaces', 'wan', false);
if (($wan['ipaddr'] ?? '') !== 'pppoe' && file_exists('/var/run/pppoe_wan.pid')) {
    killbypid('/var/run/pppoe_wan.pid');
}
