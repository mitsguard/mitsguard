<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition\Api;

use OPNsense\Base\ApiControllerBase;
use OPNsense\Core\Backend;

/**
 * Updates of the edition's own files. OPNsense itself is updated through
 * its own API (core/firmware).
 */
class UpdateController extends ApiControllerBase
{
    private function backendJson(string $command): array
    {
        $data = json_decode(trim((new Backend())->configdRun($command)), true);
        return is_array($data) ? $data : ['status' => 'error', 'state' => 'unknown', 'message' => 'backend returned no data'];
    }

    /** POST /api/edition/update/check : is a newer edition version available? */
    public function checkAction()
    {
        if (!$this->request->isPost()) {
            return ['status' => 'error', 'message' => 'POST required'];
        }
        return $this->backendJson('edition update check');
    }

    /** POST /api/edition/update/install : install it in the background */
    public function installAction()
    {
        if (!$this->request->isPost()) {
            return ['status' => 'failed', 'message' => 'POST required'];
        }
        $this->throwReadOnly();
        $this->getLogger('audit')->notice(sprintf('[Edition] User %s started an edition update', $this->getUserName()));
        (new Backend())->configdRun('edition update install');
        return ['status' => 'ok'];
    }

    /** GET /api/edition/update/progress : state of the last installation */
    public function progressAction()
    {
        return $this->backendJson('edition update progress');
    }
}
