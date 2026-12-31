<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition\Api;

use OPNsense\Base\ApiControllerBase;
use OPNsense\Core\Backend;
use OPNsense\Core\Config;
use OPNsense\Core\InitialSetup;

/**
 * Settings that OPNsense only offers on its older pages: name, time, DNS servers,
 * login rules and restoring a backup. Same places in the configuration as those pages.
 */
class SettingsController extends ApiControllerBase
{
    private const RULES = [
        'enable_password_policy_constraints' => ['0', '1'],
        'password_policy_length' => ['8', '10', '12', '14', '16'],
        'password_policy_duration' => ['0', '30', '90', '180', '360'],
        'password_policy_complexity' => ['0', '1'],
    ];

    public function getAction()
    {
        $system = Config::getInstance()->object()->system;
        $dns = [];
        foreach ($system->dnsserver ?? [] as $server) {
            if ((string)$server !== '') {
                $dns[] = (string)$server;
            }
        }
        $login = ['session_timeout' => (string)($system->webgui->session_timeout ?? '')];
        foreach (self::RULES as $key => $values) {
            $value = (string)($system->webgui->$key ?? '');
            $login[$key] = in_array($value, $values, true) ? $value : ($value === '' ? $values[0] : (in_array('1', $values) ? '1' : $value));
        }
        return [
            'general' => [
                'hostname' => (string)$system->hostname,
                'domain' => (string)$system->domain,
                'timezone' => (string)$system->timezone,
                'dns' => implode("\n", $dns),
                'dnsallowoverride' => empty((string)$system->dnsallowoverride) ? '0' : '1',
            ],
            'login' => $login,
            'timezones' => array_values(array_unique(array_merge(
                [(string)Config::getInstance()->object()->system->timezone ?: 'Etc/UTC'],
                \DateTimeZone::listIdentifiers()
            ))),
            'port' => (string)($system->webgui->port ?? ''),
            'ssh' => !empty((string)($system->ssh->enabled ?? '')),
        ];
    }

    /** POST /api/edition/settings/general */
    public function generalAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        Config::getInstance()->lock();
        $post = (array)$this->request->getPost('general');
        $dns = array_values(array_filter(preg_split('/[\s,]+/', (string)($post['dns'] ?? ''))));
        $model = new InitialSetup();
        $model->hostname = trim((string)($post['hostname'] ?? ''));
        $model->domain = trim((string)($post['domain'] ?? ''));
        $errors = [];
        foreach ($model->performValidation() as $message) {
            if (in_array($message->getField(), ['hostname', 'domain'], true)) {
                $errors['general.' . $message->getField()] = gettext('Use only letters, numbers, dashes and dots.');
            }
        }
        if (!in_array($post['timezone'] ?? '', \DateTimeZone::listIdentifiers(\DateTimeZone::ALL_WITH_BC), true)) {
            $errors['general.timezone'] = gettext('Choose a time zone from the list, for example Europe/Berlin.');
        }
        foreach ($dns as $server) {
            if (filter_var($server, FILTER_VALIDATE_IP) === false) {
                $errors['general.dns'] = sprintf(gettext('%s is not an IP address.'), $server);
            }
        }
        if (count($dns) > 8) {
            $errors['general.dns'] = gettext('Use at most 8 servers.');
        }
        if (!empty($errors)) {
            return ['result' => 'failed', 'validations' => $errors];
        }
        $system = Config::getInstance()->object()->system;
        $system->hostname = (string)$model->hostname;
        $system->domain = (string)$model->domain;
        $system->timezone = (string)$post['timezone'];
        $system->dnsallowoverride = empty($post['dnsallowoverride']) ? '0' : '1';
        $old = [];
        foreach ($system->dnsserver ?? [] as $server) {
            $old[] = (string)$server;
        }
        if (array_values(array_filter($old)) !== $dns) {
            unset($system->dnsserver);
            for ($i = 1; $i < 9; $i++) {
                unset($system->{"dns{$i}gw"});  /* belongs to the old server at this place */
            }
            foreach ($dns as $server) {
                $system->addChild('dnsserver', $server);
            }
        }
        Config::getInstance()->save();
        (new Backend())->configdRun('service reload delay', true);
        return ['result' => 'saved'];
    }

    /** POST /api/edition/settings/login : password rules and automatic logout */
    public function loginAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        Config::getInstance()->lock();
        $post = (array)$this->request->getPost('login');
        $timeout = trim((string)($post['session_timeout'] ?? ''));
        if ($timeout !== '' && (!ctype_digit($timeout) || $timeout < 5 || $timeout > 10080)) {
            return ['result' => 'failed', 'validations' => ['login.session_timeout' => gettext('Enter 5 to 10080 minutes.')]];
        }
        $webgui = Config::getInstance()->object()->system->webgui;
        foreach (self::RULES as $key => $values) {
            if (isset($post[$key]) && in_array((string)$post[$key], $values, true)) {
                if ((string)$post[$key] === '0') {
                    unset($webgui->$key);
                } else {
                    $webgui->$key = (string)$post[$key];
                }
            }
        }
        $changed = (string)($webgui->session_timeout ?? '') !== $timeout;
        if ($timeout === '') {
            unset($webgui->session_timeout);
        } else {
            $webgui->session_timeout = $timeout;
        }
        Config::getInstance()->save();
        if ($changed) {
            (new Backend())->configdRun('webgui restart 3', true);
        }
        return ['result' => 'saved'];
    }

    /** POST /api/edition/settings/restore : {data: backup file, password: for encrypted files} */
    public function restoreAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        $data = (string)$this->request->getPost('data');
        $password = (string)$this->request->getPost('password');
        if (strpos($data, 'BEGIN') !== false && strpos(substr($data, 0, 200), 'config.xml') !== false) {
            if ($password === '') {
                return ['result' => 'failed', 'validations' => ['password' => gettext('This backup is encrypted. Enter its password.')]];
            }
            $data = (string)(new \OPNsense\Backup\Local())->decrypt($data, $password);
            if ($data === '') {
                return ['result' => 'failed', 'validations' => ['password' => gettext('The password is not correct.')]];
            }
        }
        $xml = @simplexml_load_string($data);
        if ($xml === false || !isset($xml->system) || !isset($xml->interfaces)) {
            return ['result' => 'failed', 'validations' => ['data' => gettext('This file is not a backup of this firewall.')]];
        }
        $file = tempnam('/tmp', 'edition');
        chmod($file, 0600);
        file_put_contents($file, $data);
        try {
            $done = Config::getInstance()->restoreBackup($file);
        } finally {
            @unlink($file);
        }
        if (!$done) {
            return ['result' => 'failed', 'validations' => ['data' => gettext('The backup could not be restored. Nothing has changed.')]];
        }
        $this->getLogger('audit')->notice(sprintf('[Edition] User %s restored a backup', $this->getUserName()));
        return ['result' => 'saved'];
    }
}
