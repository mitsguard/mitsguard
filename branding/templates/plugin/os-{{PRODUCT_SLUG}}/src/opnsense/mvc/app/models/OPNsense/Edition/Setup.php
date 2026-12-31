<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition;

use OPNsense\Base\BaseModel;

/**
 * Remembers which steps of the setup guide are done or skipped. Kept in the
 * configuration, so it survives a restart and is part of every backup.
 */
class Setup extends BaseModel
{
    public const STEPS = ['password', 'system', 'internet', 'lan', 'protection', 'policies', 'vpn', 'backup'];

    /** @return array step => '', 'done' or 'skipped' */
    public function progress(): array
    {
        $result = [];
        foreach (self::STEPS as $step) {
            $result[$step] = (string)$this->$step;
        }
        return $result;
    }
}
