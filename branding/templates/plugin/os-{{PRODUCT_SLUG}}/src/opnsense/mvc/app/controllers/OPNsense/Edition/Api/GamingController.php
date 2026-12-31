<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition\Api;

use OPNsense\Base\ApiControllerBase;
use OPNsense\Core\Backend;
use OPNsense\Core\Config;
use OPNsense\Dnsmasq\Dnsmasq;
use OPNsense\Firewall\Alias;
use OPNsense\Firewall\Filter;
use OPNsense\TrafficShaper\TrafficShaper;

/**
 * Gaming page: open NAT and low delay for chosen devices. It only writes normal OPNsense
 * settings (alias, outbound NAT rule, UPnP, traffic shaper, DHCP reservation), marked with
 * the names below, so everything stays visible and editable on the other pages.
 */
class GamingController extends ApiControllerBase
{
    private const ALIAS = 'Gaming_Devices';
    private const NAT = 'Gaming: keep the same port';
    private const DOWN = 'Gaming: download';
    private const UP = 'Gaming: upload';
    private const MAX = 8;

    private function find($items, string $field, string $value)
    {
        foreach ($items->iterateItems() as $uuid => $item) {
            if ((string)$item->$field === $value) {
                return [$uuid, $item];
            }
        }
        return [null, null];
    }

    private function upnp()
    {
        return Config::getInstance()->object()->installedpackages->miniupnpd->config ?? null;
    }

    private function hasUpnp(): bool
    {
        return is_file('/usr/local/etc/inc/plugins.inc.d/miniupnpd.inc');
    }

    public function getAction()
    {
        [, $alias] = $this->find((new Alias())->aliases->alias, 'name', self::ALIAS);
        $names = [];
        foreach ((new Dnsmasq())->hosts->iterateItems() as $host) {
            foreach (explode(',', (string)$host->ip) as $ip) {
                $names[$ip] = (string)$host->descr ?: (string)$host->host;
            }
        }
        $devices = [];
        foreach ($alias ? array_filter(explode("\n", (string)$alias->content)) : [] as $ip) {
            $devices[] = ['ip' => $ip, 'name' => $names[$ip] ?? ''];
        }
        [, $nat] = $this->find((new Filter())->snatrules->rule, 'description', self::NAT);
        $shaper = new TrafficShaper();
        [, $down] = $this->find($shaper->pipes->pipe, 'description', self::DOWN);
        [, $up] = $this->find($shaper->pipes->pipe, 'description', self::UP);
        $upnp = $this->upnp();
        $ports = [];
        foreach (@file('/var/run/miniupnpd.leases', FILE_IGNORE_NEW_LINES) ?: [] as $line) {
            $part = explode(':', $line);
            if (count($part) >= 4) {
                $ports[] = ['proto' => $part[0], 'port' => $part[1], 'ip' => $part[2]];
            }
        }
        return [
            'devices' => $devices,
            'staticport' => $nat && (string)$nat->enabled === '1' ? '1' : '0',
            'upnp' => $upnp && !empty((string)$upnp->enable) ? '1' : '0',
            'upnp_available' => $this->hasUpnp(),
            'shaper' => $down && (string)$down->enabled === '1' ? '1' : '0',
            'down' => $down ? (string)$down->bandwidth : '',
            'up' => $up ? (string)$up->bandwidth : '',
            'ports' => $ports,
        ];
    }

    public function saveAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        Config::getInstance()->lock();
        $post = (array)$this->request->getPost('gaming');
        $on = fn($key) => !empty($post[$key]);
        $errors = [];
        $devices = [];
        foreach (is_array($post['devices'] ?? null) ? $post['devices'] : [] as $device) {
            $ip = (string)($device['ip'] ?? '');
            if (filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_IPV4) === false) {
                $errors['devices'] = sprintf(gettext('%s is not an IPv4 address.'), $ip);
                continue;
            }
            $devices[$ip] = [
                'mac' => preg_match('/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/Di', (string)($device['mac'] ?? '')) ? strtolower($device['mac']) : '',
                'name' => substr(trim((string)($device['name'] ?? '')), 0, 60),
            ];
        }
        if (count($devices) > self::MAX) {
            $errors['devices'] = sprintf(gettext('Choose at most %d devices.'), self::MAX);
        }
        if (empty($devices) && ($on('staticport') || $on('upnp'))) {
            $errors['devices'] = gettext('Choose at least one device first.');
        }
        foreach (['down', 'up'] as $key) {
            if ($on('shaper') && (!ctype_digit((string)($post[$key] ?? '')) || $post[$key] < 1 || $post[$key] > 10000)) {
                $errors[$key] = gettext('Enter the speed in Mbit/s, for example 200.');
            }
        }
        if ($on('upnp') && !$this->hasUpnp()) {
            $errors['upnp'] = gettext('The UPnP plugin is not installed.');
        }
        if (!empty($errors)) {
            return ['result' => 'failed', 'validations' => $errors];
        }

        /* devices: one alias, and a fixed address for each device */
        $aliases = new Alias();
        [, $alias] = $this->find($aliases->aliases->alias, 'name', self::ALIAS);
        if ($alias === null && !empty($devices)) {
            $alias = $aliases->aliases->alias->Add();
            $alias->name = self::ALIAS;
            $alias->type = 'host';
            $alias->description = 'Consoles and gaming PCs (Gaming page)';
        }
        if ($alias !== null) {
            $alias->content = implode("\n", array_keys($devices));
            $aliases->serializeToConfig();
        }
        $dhcp = new Dnsmasq();
        $known = [];
        foreach ($dhcp->hosts->iterateItems() as $host) {
            $known = array_merge($known, explode(',', (string)$host->ip), explode(',', strtolower((string)$host->hwaddr)));
        }
        $fixed = false;
        foreach ($devices as $ip => $device) {
            if ($device['mac'] !== '' && !in_array($ip, $known, true) && !in_array($device['mac'], $known, true)) {
                $host = $dhcp->hosts->Add();
                $host->ip = $ip;
                $host->hwaddr = $device['mac'];
                $host->descr = $device['name'] ?: 'Gaming device';
                $fixed = true;
            }
        }
        if ($fixed) {
            $dhcp->serializeToConfig();
        }

        /* open NAT: keep the source port of these devices */
        $filter = new Filter();
        [$uuid, $nat] = $this->find($filter->snatrules->rule, 'description', self::NAT);
        if ($on('staticport')) {
            $nat = $nat ?? $filter->snatrules->rule->Add();
            $nat->enabled = '1';
            $nat->interface = 'wan';
            $nat->ipprotocol = 'inet';
            $nat->protocol = 'any';
            $nat->source_net = self::ALIAS;
            $nat->destination_net = 'any';
            $nat->staticnatport = '1';
            $nat->description = self::NAT;
            if ((string)$filter->general->snat_mode === 'automatic') {
                $filter->general->snat_mode = 'hybrid';
            }
            $filter->serializeToConfig();
        } elseif ($uuid !== null) {
            $filter->snatrules->rule->del($uuid);
            $filter->serializeToConfig();
        }

        /* UPnP: only the chosen devices may open ports, all others are refused */
        $config = Config::getInstance()->object();
        $hadUpnp = $this->upnp() !== null && !empty((string)$this->upnp()->enable);
        if ($on('upnp')) {
            foreach (['installedpackages', 'miniupnpd', 'config'] as $name) {
                $config = isset($config->$name) ? $config->$name : $config->addChild($name);
            }
            foreach (['enable', 'enable_upnp', 'enable_natpmp', 'permdefault'] as $name) {
                $config->$name = '1';
            }
            $config->ext_iface = 'wan';
            if (empty((string)$config->iface_array)) {
                $config->iface_array = 'lan';
            }
            $list = array_keys($devices);
            for ($i = 1; $i <= self::MAX; $i++) {
                $config->{'permuser' . $i} = isset($list[$i - 1]) ? "allow 1024-65535 {$list[$i - 1]}/32 1024-65535" : '';
            }
        } elseif ($hadUpnp) {
            unset($this->upnp()->enable);
        }

        /* low delay: share the line fairly between all connections (FQ-CoDel) */
        $shaper = new TrafficShaper();
        foreach ([self::DOWN => ['down', 'in'], self::UP => ['up', 'out']] as $name => [$key, $direction]) {
            [$id, $pipe] = $this->find($shaper->pipes->pipe, 'description', $name);
            [$ruleId, $rule] = $this->find($shaper->rules->rule, 'description', $name);
            if (!$on('shaper')) {
                foreach ([$pipe, $rule] as $item) {
                    if ($item !== null) {
                        $item->enabled = '0';   /* keeps the speeds for the next time */
                    }
                }
                continue;
            }
            if ($pipe === null) {
                $number = $shaper->newPipeNumber();
                $pipe = $shaper->pipes->pipe->Add();
                $id = $pipe->getAttribute('uuid');
                $pipe->number = $number;
                $pipe->origin = 'TrafficShaper';
                $pipe->description = $name;
            }
            $pipe->enabled = '1';
            /* a little below the real speed, so the queue is here and not at the provider */
            $pipe->bandwidth = (string)$post[$key];
            $pipe->bandwidthMetric = 'Mbit';
            $pipe->scheduler = 'fq_codel';
            if ($rule === null) {
                $sequence = $shaper->getMaxRuleSequence() + 1;
                $rule = $shaper->rules->rule->Add();
                $rule->sequence = $sequence;
                $rule->origin = 'TrafficShaper';
                $rule->description = $name;
            }
            $rule->enabled = '1';
            $rule->interface = 'wan';
            $rule->proto = 'ip';
            $rule->direction = $direction;
            $rule->target = $id;
        }
        /* no validation: the rule points to a pipe that is only now created, which the model cannot know yet.
         * All values above are fixed or already checked. */
        $shaper->serializeToConfig(false, true);
        Config::getInstance()->save();

        $backend = new Backend();
        if ($fixed) {
            $backend->configdRun('dnsmasq restart');
        }
        /* the pipes first: traffic sent to a pipe that does not exist is dropped */
        $backend->configdRun('template reload OPNsense/Shaper');
        $backend->configdRun('template reload OPNsense/IPFW');
        $backend->configdRun('shaper reload');
        $backend->configdRun('ipfw reload');
        if ($this->hasUpnp() && ($on('upnp') || $hadUpnp)) {
            $backend->configdRun('edition upnp');
        }
        $backend->configdRun('filter reload');
        return ['result' => 'saved'];
    }
}
