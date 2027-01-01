<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition;

use OPNsense\Core\ACL;
use OPNsense\Core\Config;

/**
 * The edition's own interface: /ui/edition/app
 */
class AppController extends \OPNsense\Base\IndexController
{
    private const ASSETS = '/usr/local/opnsense/www/themes/{{PRODUCT_SLUG}}/build/app/';

    /** true while this user still has the first password: the one the firewall made, or OPNsense's well-known one */
    public static function hasFirstPassword(string $name): bool
    {
        if ($name !== 'root') {
            return false;
        }
        $first = trim((string)@file_get_contents('/conf/edition-initial-password'));
        foreach (Config::getInstance()->object()->system->user as $user) {
            if ((string)$user->name === $name) {
                $hash = (string)$user->password;
                return ($first !== '' && password_verify($first, $hash)) || password_verify('opnsense', $hash);
            }
        }
        return false;
    }

    /**
     * The edition's own interface. It is only a front end: every value comes from the
     * regular OPNsense API, which checks the permissions of the user on each request.
     */
    public function indexAction()
    {
        $user = $this->getUserName();
        $acl = new ACL();
        $menu = [];
        foreach (json_decode((string)file_get_contents(self::ASSETS . 'menu.json'), true) ?: [] as $group) {
            $group['items'] = array_values(array_filter($group['items'], function ($item) use ($acl, $user) {
                /* pages of a plugin: only while it is installed */
                if (isset($item['mod']) && !is_dir('/usr/local/opnsense/mvc/app/controllers/OPNsense/' . $item['mod'])) {
                    return false;
                }
                return $acl->isPageAccessible($user, explode('#', $item['needs'] ?? $item['url'])[0]);
            }));
            if (!empty($group['items'])) {
                $menu[] = $group;
            }
        }
        $config = Config::getInstance()->object();
        $file = (string)@file_get_contents('/usr/local/share/edition/VERSION');
        $setup = $acl->isPageAccessible($user, '/api/edition/setup/get');
        $this->view->cleanTemplateBefore();
        $this->view->setVar('assets', '/ui/themes/{{PRODUCT_SLUG}}/build/app/');
        /* new address after an update, so browsers do not mix old and new files */
        $this->view->setVar('stamp', '?v=' . substr(md5(implode(',', array_map('filemtime', glob(self::ASSETS . '*')))), 0, 12));
        $this->view->setVar('boot', json_encode([
            'csrf' => $this->security->getToken(),
            'user' => $user,
            'readonly' => $acl->hasPrivilege($user, 'user-config-readonly'),
            'host' => (string)$config->system->hostname . '.' . (string)$config->system->domain,
            'version' => trim(explode('(', $file)[0]),
            'base' => 'OPNsense ' . $this->view->CORE_PKGVERSION,
            'menu' => $menu,
            'newpw' => self::hasFirstPassword($user),
            'first' => isset($config->trigger_initial_wizard),
            'setup' => $setup ? (new Setup())->progress() : null,
        ], JSON_HEX_TAG | JSON_HEX_AMP | JSON_UNESCAPED_SLASHES));
        $this->view->pick('OPNsense/Edition/app');
    }
}
