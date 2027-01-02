<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition\Api;

use OPNsense\Auth\User;
use OPNsense\Base\ApiControllerBase;
use OPNsense\Core\Backend;
use OPNsense\Core\Config;
use OPNsense\Core\InitialSetup;
use OPNsense\Edition\Setup;

/**
 * Setup guide. Each step is validated and saved on its own, so a step can be
 * skipped or repeated without touching the others. Values and validation come
 * from OPNsense's own setup model; this class only limits a save to one part.
 */
class SetupController extends ApiControllerBase
{
    /** step => [fields of the OPNsense setup model, method that writes this part] */
    private const PARTS = [
        'system' => [['hostname', 'domain', 'timezone'], 'flush_general'],
        'internet' => [
            [
                'interfaces.wan.ipv4_type', 'interfaces.wan.ipaddr', 'interfaces.wan.gateway',
                'interfaces.wan.pppoe_username', 'interfaces.wan.pppoe_password'
            ],
            'flush_network_wan'
        ],
        'lan' => [['interfaces.lan.ipaddr', 'interfaces.lan.configure_dhcp'], 'flush_network_lan'],
    ];

    private function node(InitialSetup $model, string $path)
    {
        $node = $model;
        foreach (explode('.', $path) as $name) {
            $node = $node->$name;
        }
        return $node;
    }

    private function mark(string $step, string $state): void
    {
        $setup = new Setup();
        $setup->$step = $state;
        $setup->serializeToConfig();
        Config::getInstance()->save();
        /* write it to the disk now: a power cut right after the setup must not undo it */
        if ($file = @fopen('/conf/config.xml', 'r+')) {
            fsync($file);
            fclose($file);
        }
    }

    /** An empty password field means: keep the saved one */
    private function keepsSaved(string $path, string $value): bool
    {
        return str_ends_with($path, 'password') && $value === '';
    }

    /**
     * PPPoE runs on top of the real port. OPNsense's setup model does not undo that,
     * so without this step WAN would stay on the unused PPPoE interface.
     */
    private function leavePppoe(): void
    {
        $config = Config::getInstance()->object();
        for ($i = count($config->ppps->ppp ?? []) - 1; $i >= 0; $i--) {
            $ppp = $config->ppps->ppp[$i];
            if ((string)$ppp->if === (string)$config->interfaces->wan->if && !empty((string)$ppp->ports)) {
                $config->interfaces->wan->if = (string)$ppp->ports;
                unset($config->ppps->ppp[$i]);
                break;
            }
        }
    }

    /** GET /api/edition/setup/get : progress and current values, never passwords */
    public function getAction()
    {
        $model = new InitialSetup();
        $values = [];
        foreach (self::PARTS as $part) {
            foreach ($part[0] as $path) {
                if (!str_ends_with($path, 'password')) {
                    $values[$path] = (string)$this->node($model, $path);
                }
            }
        }
        foreach ((new \OPNsense\Routing\Gateways())->gateway_item->iterateItems() as $gateway) {
            if ((string)$gateway->interface === 'wan' && (string)$gateway->ipprotocol === 'inet') {
                $values['interfaces.wan.gateway'] = (string)$gateway->gateway;
            }
        }
        $values['interfaces.lan.configure_dhcp'] = '0';
        foreach ((new \OPNsense\Dnsmasq\Dnsmasq())->dhcp_ranges->iterateItems() as $range) {
            if ((string)$range->interface === 'lan' && strpos((string)$range->start_addr, ':') === false) {
                $values['interfaces.lan.configure_dhcp'] = '1';
            }
        }
        $config = Config::getInstance()->object();
        return [
            'steps' => (new Setup())->progress(),
            'values' => $values,
            'timezones' => array_keys($model->timezone->getNodeData()),
            'ports' => [
                'lan' => (string)($config->interfaces->lan->if ?? ''),
                'wan' => (string)($config->interfaces->wan->if ?? ''),
            ],
        ];
    }

    /** POST /api/edition/setup/mark/{step}/{done|skipped|open} */
    public function markAction($step = null, $state = null)
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        if (!in_array($step, Setup::STEPS, true) || !in_array($state, ['done', 'skipped', 'open'], true)) {
            return ['result' => 'failed'];
        }
        Config::getInstance()->lock();
        $this->mark($step, $state === 'open' ? '' : $state);
        return ['result' => 'saved', 'steps' => (new Setup())->progress()];
    }

    /** POST /api/edition/setup/start : the guide replaces OPNsense's own setup wizard */
    public function startAction()
    {
        if ($this->request->isPost() && isset(Config::getInstance()->object()->trigger_initial_wizard)) {
            $this->throwReadOnly();
            Config::getInstance()->lock();
            unset(Config::getInstance()->object()->trigger_initial_wizard);
            Config::getInstance()->save();
        }
        return ['result' => 'done'];
    }

    private function passwordErrors(): array
    {
        $password = (string)$this->request->getPost('password');
        $errors = [];
        if (strlen($password) < 10) {
            $errors['password'] = gettext('Use at least 10 characters.');
        } elseif (strlen($password) > 72) {
            $errors['password'] = gettext('Use at most 72 characters.');
        } elseif (strcasecmp($password, $this->getUserName()) === 0) {
            $errors['password'] = gettext('Do not use the user name as password.');
        } elseif (
            $password === 'opnsense' ||
            $password === trim((string)@file_get_contents('/conf/edition-initial-password'))
        ) {
            $errors['password'] = gettext('Choose a new password, not the first one.');
        } elseif ($password !== (string)$this->request->getPost('confirm')) {
            $errors['confirm'] = gettext('The passwords do not match.');
        }
        return $errors;
    }

    /** POST /api/edition/setup/password : new password of the user who is logged in */
    public function passwordAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        $password = (string)$this->request->getPost('password');
        $errors = $this->passwordErrors();
        if (!empty($errors)) {
            return ['result' => 'failed', 'validations' => $errors];
        }
        Config::getInstance()->lock();
        $users = new User();
        $user = $users->getUserByName($this->getUserName());
        $hash = $user ? $users->generatePasswordHash($password) : false;
        if ($hash === false || strpos($hash, '$') !== 0) {
            return ['result' => 'failed', 'validations' => ['password' => gettext('The password could not be saved.')]];
        }
        $user->password = $hash;
        $user->pwd_changed_at = microtime(true);
        $users->serializeToConfig(false, true);
        $this->mark('password', 'done');
        (new Backend())->configdpRun('auth sync user', [$this->getUserName()]);
        (new Backend())->configdRun('edition firstpassword', true);
        $this->getLogger('audit')->notice(sprintf('[Edition] User %s changed the own password', $this->getUserName()));
        return ['result' => 'saved', 'steps' => (new Setup())->progress()];
    }

    /** POST /api/edition/setup/apply : start the network with everything that was saved */
    public function applyAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        /* the same delayed reload as OPNsense's own wizard: this answer is sent first */
        $backend = new Backend();
        $backend->configdRun('edition wanleftovers');
        $backend->configdRun('service reload delay', true);
        return ['result' => 'started'];
    }

    /** POST /api/edition/setup/checkpassword : the same rules as saving, without saving */
    public function checkpasswordAction()
    {
        $errors = $this->request->isPost() ? $this->passwordErrors() : [];
        return empty($errors) ? ['result' => 'ok'] : ['result' => 'failed', 'validations' => $errors];
    }

    /** POST /api/edition/setup/check/{system|internet|lan} : validate one step, save nothing */
    public function checkAction($step = null)
    {
        return $this->part($step, false);
    }

    /** POST /api/edition/setup/save/{system|internet|lan} : validate and save one step */
    public function saveAction($step = null)
    {
        return $this->part($step, true);
    }

    private function part($step, bool $save)
    {
        if (!$this->request->isPost() || !isset(self::PARTS[$step])) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        Config::getInstance()->lock();
        [$paths, $method] = self::PARTS[$step];
        $config = Config::getInstance()->object();
        if ($step !== 'system' && empty((string)$config->interfaces->{$step === 'lan' ? 'lan' : 'wan'}->if)) {
            return ['result' => 'failed', 'validations' => ['' => gettext('No network port is assigned for this step.')]];
        }
        $model = new InitialSetup();
        $values = $this->request->getPost('values');
        foreach ($paths as $path) {
            if (isset($values[$path]) && is_string($values[$path]) && !$this->keepsSaved($path, $values[$path])) {
                $value = str_ends_with($path, 'password') ? $values[$path] : trim($values[$path]);
                $this->node($model, $path)->setValue($value);
            }
        }
        $type = (string)$model->interfaces->wan->ipv4_type;
        $errors = [];
        $plain = [
            'hostname' => gettext('Use only letters, numbers and dashes.'),
            'domain' => gettext('Use only letters, numbers, dashes and dots, for example home.arpa.'),
            'timezone' => gettext('Choose a time zone from the list, for example Europe/Berlin.'),
        ];
        foreach ($model->performValidation() as $message) {
            /* other parts are not saved here, so their messages do not matter */
            if (in_array($message->getField(), $paths, true)) {
                $errors[$message->getField()] = $plain[$message->getField()] ?? (string)$message->getMessage();
            }
        }
        if ($step === 'internet' && $type === 'static') {
            foreach (['ipaddr' => gettext('Enter the address, for example 203.0.113.10/24.'), 'gateway' => gettext('Enter the gateway from your provider.')] as $field => $text) {
                if ((string)$model->interfaces->wan->$field === '') {
                    $errors['interfaces.wan.' . $field] = $text;
                }
            }
        }
        if ($step === 'internet' && $type === 'pppoe' && $model->interfaces->wan->pppoe_username->isEmpty()) {
            $errors['interfaces.wan.pppoe_username'] = gettext('Enter the user name from your provider.');
        }
        if ($step === 'lan') {
            $size = (int)(explode('/', (string)$model->interfaces->lan->ipaddr)[1] ?? 0);
            if (strpos((string)$model->interfaces->lan->ipaddr, ':') !== false || $size < 16 || $size > 26) {
                /* the address range for devices needs room; larger networks are set on the interface page */
                $errors['interfaces.lan.ipaddr'] = gettext('Enter an address with a size between /16 and /26, for example 192.168.1.1/24.');
            }
        }
        if (!empty($errors)) {
            return ['result' => 'failed', 'validations' => $errors];
        }
        if (!$save) {
            return ['result' => 'ok'];
        }
        if ($step === 'internet' && $type !== 'pppoe') {
            $this->leavePppoe();
        }
        (new \ReflectionMethod($model, $method))->invoke($model);
        $this->mark($step, 'done');
        return ['result' => 'saved', 'steps' => (new Setup())->progress()];
    }
}
