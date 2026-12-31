<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition\Api;

use OPNsense\Base\ApiControllerBase;
use OPNsense\Core\Backend;

/**
 * API for the overview page. The web GUI does not run as root, so every
 * privileged read or change goes through configd (actions_edition.conf).
 */
class OverviewController extends ApiControllerBase
{
    /** Profile names accepted by apply; must match scripts/OPNsense/Edition/profiles.json */
    private const PROFILES = ['home', 'gaming', 'office', 'school', 'strict'];

    private function backendJson(string $command): array
    {
        $raw = trim((new Backend())->configdRun($command));
        $data = json_decode($raw, true);
        return is_array($data) ? $data : ['error' => 'backend returned no data'];
    }

    /** GET /api/edition/overview/status : product info, security checks, profiles */
    public function statusAction()
    {
        return $this->backendJson('edition status');
    }

    /** GET /api/edition/overview/progress : state of the last profile run */
    public function progressAction()
    {
        return $this->backendJson('edition progress');
    }

    /** POST /api/edition/overview/antivirus : start ClamAV as soon as its virus list is downloaded */
    public function antivirusAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        (new Backend())->configdRun('edition antivirus', true);
        return ['result' => 'started'];
    }

    /** POST /api/edition/overview/apply/{profile} : start applying one or more profiles ("home-gaming") in the background */
    public function applyAction($profile = null)
    {
        if (!$this->request->isPost()) {
            return ['status' => 'failed', 'message' => 'POST required'];
        }
        if (!is_string($profile) || $profile === '' || array_diff(explode('-', $profile), self::PROFILES)) {
            return ['status' => 'failed', 'message' => 'unknown profile'];
        }
        $this->throwReadOnly();
        $progress = $this->backendJson('edition progress');
        if (($progress['state'] ?? '') === 'running') {
            return ['status' => 'failed', 'message' => 'a profile is already being applied'];
        }
        (new Backend())->configdpRun('edition apply', [$profile], true);
        return ['status' => 'ok'];
    }
}
