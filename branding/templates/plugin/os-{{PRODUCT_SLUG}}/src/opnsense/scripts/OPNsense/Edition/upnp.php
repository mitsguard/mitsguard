#!/usr/local/bin/php
<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 *
 * Applies the saved UPnP settings, as the plugin's own page does after saving.
 */

require_once('config.inc');
require_once('util.inc');
require_once('interfaces.inc');
require_once('plugins.inc.d/miniupnpd.inc');

miniupnpd_configure_do();
