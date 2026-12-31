<?php

/*
 * Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 * All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 */

namespace OPNsense\Edition\Api;

use OPNsense\Base\ApiControllerBase;
use OPNsense\Core\Backend;
use OPNsense\Core\Config;

/**
 * Rule tester: which rule decides about a connection? Reads the active rules, changes and sends nothing.
 */
class TesterController extends ApiControllerBase
{
    /** POST /api/edition/tester/run : {test: {from, to, proto, port, interface}} */
    public function runAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $post = (array)$this->request->getPost('test');
        $value = fn($key) => is_string($post[$key] ?? null) ? trim($post[$key]) : '';
        $errors = [];
        if (filter_var($value('from'), FILTER_VALIDATE_IP) === false) {
            $errors['test.from'] = gettext('Enter the IP address of a device, for example 192.168.1.34.');
        }
        $to = $value('to');
        if (filter_var($to, FILTER_VALIDATE_IP) === false && !preg_match('/^(?=.{1,253}$)[a-z0-9_]([a-z0-9_-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$/Di', $to)) {
            $errors['test.to'] = gettext('Enter an IP address or a name, for example 1.1.1.1 or example.com.');
        }
        $proto = in_array($value('proto'), ['tcp', 'udp', 'icmp'], true) ? $value('proto') : 'tcp';
        $port = $value('port');
        if ($proto === 'icmp') {
            $port = '0';
        } elseif (!ctype_digit($port) || $port < 1 || $port > 65535) {
            $errors['test.port'] = gettext('Enter a port from 1 to 65535, for example 443.');
        }
        $interfaces = [];
        foreach (Config::getInstance()->object()->interfaces->children() as $id => $node) {
            $interfaces[(string)$node->if] = ['id' => $id, 'name' => (string)$node->descr ?: strtoupper($id)];
        }
        $device = 'auto';
        if ($value('interface') !== '') {
            $found = array_filter($interfaces, fn($i) => $i['id'] === $value('interface'));
            if (empty($found)) {
                $errors['test.interface'] = gettext('Choose a network from the list.');
            } else {
                $device = array_key_first($found);
            }
        }
        if (!empty($errors)) {
            return ['result' => 'failed', 'validations' => $errors];
        }
        $result = json_decode(trim((new Backend())->configdpRun('edition ruletest', [$value('from'), $to, $proto, $port, $device])), true);
        $messages = [
            'name' => ['test.to', gettext('This name was not found. It does not exist, or the DNS filter blocks it.')],
            'version' => ['test.to', gettext('One address is IPv4 and the other is IPv6. Use the same kind for both.')],
            'interface' => ['test.interface', gettext('The network of this device could not be found. Choose it yourself.')],
        ];
        if (!is_array($result) || isset($result['error'])) {
            [$field, $text] = $messages[$result['error'] ?? ''] ?? ['', gettext('The rules could not be read. Try again.')];
            return ['result' => 'failed', 'validations' => [$field => $text]];
        }
        $name = fn($device) => $interfaces[$device]['name'] ?? $device;
        foreach ($result['steps'] as &$step) {
            $step['interface'] = $name($step['device']);
        }
        unset($step);
        $result['in'] = $name($result['indev'] ?? '');
        $result['out'] = isset($result['outdev']) ? $name($result['outdev']) : '';
        return ['result' => 'ok', 'test' => $result];
    }
}
