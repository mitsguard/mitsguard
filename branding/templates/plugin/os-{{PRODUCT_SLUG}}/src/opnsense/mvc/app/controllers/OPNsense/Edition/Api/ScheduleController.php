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
 * Schedules for firewall policies. OPNsense keeps them in <schedules> and has no API for them;
 * the format here is the one its own schedule page writes.
 */
class ScheduleController extends ApiControllerBase
{
    private function usedBy(string $name): int
    {
        $count = 0;
        foreach ((new \OPNsense\Firewall\Filter())->rules->rule->iterateItems() as $rule) {
            $count += (string)$rule->sched === $name ? 1 : 0;
        }
        foreach (Config::getInstance()->object()->filter->rule ?? [] as $rule) {
            $count += (string)($rule->sched ?? '') === $name ? 1 : 0;
        }
        return $count;
    }

    private function rows(): array
    {
        $rows = [];
        foreach (Config::getInstance()->object()->schedules->schedule ?? [] as $node) {
            $ranges = [];
            foreach ($node->timerange as $range) {
                $ranges[] = [
                    'position' => (string)$range->position,
                    'month' => (string)$range->month,
                    'day' => (string)$range->day,
                    'hour' => (string)$range->hour,
                    'descr' => rawurldecode((string)$range->rangedescr),
                ];
            }
            $name = (string)$node->name;
            $rows[] = ['uuid' => $name, 'name' => $name, 'descr' => (string)$node->descr, 'ranges' => $ranges, 'used' => $this->usedBy($name)];
        }
        return $rows;
    }

    public function searchAction()
    {
        $rows = $this->rows();
        return ['rows' => $rows, 'total' => count($rows)];
    }

    /** POST /api/edition/schedule/save : {old, name, descr, ranges:[{position|month+day, hour, descr}]} */
    public function saveAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        Config::getInstance()->lock();
        $old = (string)$this->request->getPost('old');
        $name = trim((string)$this->request->getPost('name'));
        $ranges = $this->request->getPost('ranges');
        $errors = [];
        $names = array_column($this->rows(), 'name');
        if (!preg_match('/^[a-zA-Z0-9_\-]{1,32}$/D', $name) || in_array(strtolower($name), ['lan', 'wan'])) {
            $errors['name'] = gettext('Use letters, numbers, dash and underscore, without spaces.');
        } elseif ($name !== $old && in_array($name, $names, true)) {
            $errors['name'] = gettext('This name is already used.');
        } elseif ($old !== '' && !in_array($old, $names, true)) {
            $errors['name'] = gettext('This schedule does not exist any more.');
        } elseif ($old !== '' && $name !== $old && $this->usedBy($old) > 0) {
            $errors['name'] = gettext('A policy uses this schedule, so its name cannot change.');
        }
        $clean = [];
        foreach (is_array($ranges) ? $ranges : [] as $range) {
            $hour = (string)($range['hour'] ?? '');
            $position = (string)($range['position'] ?? '');
            $month = (string)($range['month'] ?? '');
            $day = (string)($range['day'] ?? '');
            $time = '([01]?\d|2[0-3]):(00|15|30|45|59)';
            if (!preg_match("/^{$time}-{$time}\$/D", $hour, $m) || $m[1] * 60 + $m[2] >= $m[3] * 60 + $m[4]) {
                $errors['ranges'] = gettext('The end must be later than the start. For a time over midnight, add two lines.');
            } elseif (!preg_match('/^[1-7](,[1-7])*$/D', $position) && !(preg_match('/^\d+(,\d+)*$/D', $month) && preg_match('/^\d+(,\d+)*$/D', $day))) {
                $errors['ranges'] = gettext('Choose at least one day.');
            }
            $item = $position !== '' ? ['position' => $position] : ['month' => $month, 'day' => $day];
            $clean[] = $item + ['hour' => $hour, 'rangedescr' => rawurlencode((string)($range['descr'] ?? ''))];
        }
        if (empty($clean)) {
            $errors['ranges'] = gettext('Add at least one time.');
        }
        if (!empty($errors)) {
            return ['result' => 'failed', 'validations' => $errors];
        }
        $config = Config::getInstance()->object();
        if (!isset($config->schedules)) {
            $config->addChild('schedules');
        }
        $node = null;
        foreach ($config->schedules->schedule ?? [] as $item) {
            if ($old !== '' && (string)$item->name === $old) {
                $node = $item;
            }
        }
        $node = $node ?? $config->schedules->addChild('schedule');
        $node->name = $name;
        $node->descr = trim((string)$this->request->getPost('descr'));
        unset($node->timerange);
        foreach ($clean as $range) {
            $child = $node->addChild('timerange');
            foreach ($range as $key => $value) {
                $child->$key = $value;
            }
        }
        Config::getInstance()->save();
        (new Backend())->configdRun('filter reload');
        return ['result' => 'saved', 'uuid' => $name];
    }

    public function delAction($name = null)
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        Config::getInstance()->lock();
        if ($this->usedBy((string)$name) > 0) {
            throw new \OPNsense\Base\UserException(gettext('A policy uses this schedule. Change the policy first.'), gettext('Schedule'));
        }
        $list = Config::getInstance()->object()->schedules->schedule ?? [];
        for ($i = count($list) - 1; $i >= 0; $i--) {
            if ((string)$list[$i]->name === (string)$name) {
                unset($list[$i][0]);
                Config::getInstance()->save();
                return ['result' => 'deleted'];
            }
        }
        return ['result' => 'not found'];
    }
}
