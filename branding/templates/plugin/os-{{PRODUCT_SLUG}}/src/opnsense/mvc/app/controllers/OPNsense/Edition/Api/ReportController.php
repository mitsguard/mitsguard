<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition\Api;

use OPNsense\Base\ApiMutableModelControllerBase;
use OPNsense\Core\Backend;
use OPNsense\Core\Config;
use OPNsense\Cron\Cron;

/** Reports and alerts by email. The times are regular jobs of OPNsense's scheduler. */
class ReportController extends ApiMutableModelControllerBase
{
    protected static $internalModelName = 'report';
    protected static $internalModelClass = 'OPNsense\Edition\Report';
    private const ALERTS = ['gateway', 'vpn', 'disk', 'service', 'login'];
    private $oldPassword = '';

    /** GET /api/edition/report/get */
    public function getAction()
    {
        $result = parent::getAction();
        /* never send the password to the browser, only whether there is one */
        $result['report']['has_password'] = (string)$this->getModel()->password !== '' ? '1' : '0';
        $result['report']['password'] = '';
        $result['last'] = json_decode((string)@file_get_contents('/var/db/edition-report-last.json'), true) ?: null;
        return $result;
    }

    /** POST /api/edition/report/set */
    public function setAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $post = (array)$this->request->getPost('report');
        $on = array_filter(array_merge(['daily', 'weekly'], self::ALERTS), fn($key) => !empty($post[$key]));
        $errors = [];
        foreach (['server', 'sender', 'recipients'] as $key) {
            if ($on && empty($post[$key])) {
                $errors['report.' . $key] = gettext('This is needed to send email.');
            }
        }
        if (!empty($post['username']) && ($post['security'] ?? '') === 'none') {
            $errors['report.security'] = gettext('A password is only sent over an encrypted connection. Choose STARTTLS or TLS.');
        }
        if (!empty($errors)) {
            return ['result' => 'failed', 'validations' => $errors];
        }
        Config::getInstance()->lock();
        $this->oldPassword = (string)$this->getModel()->password;
        $result = parent::setAction();
        if (($result['result'] ?? '') === 'saved') {
            $this->jobs();
        }
        return $result;
    }

    /** an empty password field means: keep the saved one. No user name: forget it. */
    protected function setActionHook()
    {
        $model = $this->getModel();
        if ((string)$model->username === '') {
            $model->password = '';
        } elseif ((string)$model->password === '') {
            $model->password = $this->oldPassword;
        }
    }

    /** one scheduler job for each kind of mail that is switched on */
    private function jobs()
    {
        $model = $this->getModel();
        $hour = (string)$model->hour;
        $alerts = array_filter(self::ALERTS, fn($key) => (string)$model->$key === '1');
        $want = [
            'daily' => [(string)$model->daily === '1', 'edition report', 'daily', '0', $hour, '*', '{{PRODUCT_NAME}}: daily report by email'],
            'weekly' => [(string)$model->weekly === '1', 'edition report', 'weekly', '5', $hour, '1', '{{PRODUCT_NAME}}: weekly report by email'],
            'watch' => [!empty($alerts), 'edition watch', '', '*/5', '*', '*', '{{PRODUCT_NAME}}: alerts by email'],
        ];
        Config::getInstance()->lock();
        $cron = new Cron();
        foreach ($want as $kind => [$enabled, $command, $parameters, $minutes, $hours, $weekdays, $description]) {
            $origin = 'EditionReport' . $kind;
            $job = null;
            foreach ($cron->jobs->job->iterateItems() as $item) {
                if ((string)$item->origin === $origin) {
                    $job = $item;
                }
            }
            if ($job === null) {
                if (!$enabled) {
                    continue;
                }
                $job = $cron->jobs->job->Add();
            }
            foreach (compact('origin', 'command', 'parameters', 'minutes', 'hours', 'weekdays', 'description') as $key => $value) {
                $job->$key = $value;
            }
            $job->enabled = $enabled ? '1' : '0';
        }
        $cron->serializeToConfig(false, true);
        Config::getInstance()->save();
        (new Backend())->configdRun('cron restart');
    }

    /** POST /api/edition/report/test : send a test email with the saved settings */
    public function testAction()
    {
        if (!$this->request->isPost()) {
            return ['status' => 'failed'];
        }
        $this->throwReadOnly();
        return json_decode(trim((new Backend())->configdRun('edition reporttest')), true) ?:
            ['status' => 'failed', 'message' => gettext('The firewall did not answer.')];
    }

    /** GET /api/edition/report/pdf/{daily|weekly} : the same report as a file, without sending it */
    public function pdfAction($kind = 'daily')
    {
        $kind = $kind === 'weekly' ? 'weekly' : 'daily';
        $data = json_decode(trim((new Backend())->configdpRun('edition reportpdf', [$kind])), true);
        return !empty($data['pdf']) ? ['status' => 'ok', 'pdf' => $data['pdf'], 'name' => $data['name']] :
            ['status' => 'failed', 'message' => gettext('The report could not be made.')];
    }
}
