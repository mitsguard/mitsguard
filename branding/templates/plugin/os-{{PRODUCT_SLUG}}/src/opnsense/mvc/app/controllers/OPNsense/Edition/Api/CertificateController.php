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
 * Certificates: reads uploaded files (PEM, DER, PKCS#12) and chooses the certificate of the web page.
 * Storing them is done by OPNsense's own trust API.
 */
class CertificateController extends ApiControllerBase
{
    private const PEM = '/-----BEGIN ([A-Z0-9 ]+)-----.+?-----END \1-----/s';

    /** POST /api/edition/certificate/read : {files: [base64], password} ; stores nothing */
    public function readAction()
    {
        if (!$this->request->isPost()) {
            return ['result' => 'failed'];
        }
        $this->throwReadOnly();
        $fail = fn($field, $text) => ['result' => 'failed', 'validations' => [$field => $text]];
        $files = $this->request->getPost('files');
        $password = $this->request->getPost('password');
        $password = is_string($password) ? $password : '';
        if (!is_array($files) || empty($files) || count($files) > 10) {
            return $fail('files', gettext('Choose 1 to 10 files.'));
        }
        $certs = $keys = [];
        foreach ($files as $file) {
            $data = is_string($file) && strlen($file) < 1400000 ? base64_decode($file, true) : false;
            if ($data === false || $data === '') {
                return $fail('files', gettext('This file is empty or too large.'));
            }
            if (!preg_match_all(self::PEM, $data, $blocks)) {
                $der = "-----BEGIN CERTIFICATE-----\n" . chunk_split(base64_encode($data), 64, "\n") . "-----END CERTIFICATE-----\n";
                if (@openssl_x509_read($der) !== false) {
                    $blocks = [[$der], ['CERTIFICATE']];
                } else {
                    $pem = $this->pkcs12($data, $password);
                    if ($pem === null) {
                        return $fail($password === '' ? 'password' : 'files', $password === '' ?
                            gettext('This file needs its password, or it is not a certificate.') :
                            gettext('This file could not be opened. The password is not correct, or it is not a certificate.'));
                    }
                    preg_match_all(self::PEM, $pem, $blocks);
                }
            }
            foreach ($blocks[1] as $i => $type) {
                if (str_ends_with($type, 'CERTIFICATE')) {
                    if (@openssl_x509_export($blocks[0][$i], $pem)) {
                        $certs[openssl_x509_fingerprint($pem, 'sha256')] = $pem;
                    }
                } elseif (str_ends_with($type, 'PRIVATE KEY')) {
                    $key = @openssl_pkey_get_private($blocks[0][$i], $password);
                    if ($key === false || !openssl_pkey_export($key, $pem)) {
                        return $fail('password', gettext('The private key is protected. Enter its password.'));
                    }
                    $keys[$pem] = $pem;
                }
            }
        }
        if (empty($certs)) {
            return $fail('files', gettext('There is no certificate in this file. Add the certificate file too.'));
        }
        if (count($keys) > 1) {
            return $fail('files', gettext('There is more than one private key. Upload one certificate at a time.'));
        }
        $key = $keys ? reset($keys) : '';
        $mine = null;
        foreach ($certs as $id => $pem) {
            $is_ca = str_contains(openssl_x509_parse($pem)['extensions']['basicConstraints'] ?? '', 'CA:TRUE');
            if ($key !== '' ? openssl_x509_check_private_key($pem, $key) : !$is_ca) {
                $mine = $id;
                break;
            }
        }
        if ($mine === null && $key !== '') {
            return $fail('files', gettext('The private key does not belong to this certificate.'));
        }
        $mine = $mine ?? array_key_first($certs);
        $known = [];
        foreach (Config::getInstance()->object()->ca ?? [] as $ca) {
            $known[] = @openssl_x509_fingerprint(base64_decode((string)$ca->crt), 'sha256');
        }
        $chain = [];
        foreach ($certs as $id => $pem) {
            $info = openssl_x509_parse($pem);
            /* only the authorities in between: a root is never sent, and adding one would make the firewall trust it */
            if ($id !== $mine && !in_array($id, $known, true) && $info['subject'] != $info['issuer']) {
                $chain[] = ['name' => $this->title($info), 'crt' => $pem];
            }
        }
        $info = openssl_x509_parse($certs[$mine]);
        return [
            'result' => 'ok',
            'name' => $this->title($info),
            'valid_to' => $info['validTo_time_t'],
            'crt' => $certs[$mine],
            'prv' => $key,
            'chain' => $chain,
        ];
    }

    /** GET /api/edition/certificate/web : certificate of the web page; POST {refid} changes it */
    public function webAction()
    {
        $webgui = Config::getInstance()->object()->system->webgui;
        if (!$this->request->isPost()) {
            return ['refid' => (string)$webgui->{'ssl-certref'}, 'https' => (string)$webgui->protocol !== 'http'];
        }
        $this->throwReadOnly();
        Config::getInstance()->lock();
        $webgui = Config::getInstance()->object()->system->webgui;
        $refid = (string)$this->request->getPost('refid');
        foreach (Config::getInstance()->object()->cert ?? [] as $cert) {
            if ($refid === '' || (string)$cert->refid !== $refid) {
                continue;
            }
            $crt = base64_decode((string)$cert->crt);
            $prv = base64_decode((string)$cert->prv);
            $info = $crt !== '' ? @openssl_x509_parse($crt) : false;
            /* a wrong certificate here would lock everybody out of the web page */
            if ($info === false || $prv === '' || !@openssl_x509_check_private_key($crt, $prv)) {
                return ['result' => 'failed', 'message' => gettext('This certificate has no matching private key, so the web page cannot use it.')];
            }
            if ($info['validTo_time_t'] < time()) {
                return ['result' => 'failed', 'message' => gettext('This certificate has expired.')];
            }
            if (str_contains($info['extensions']['extendedKeyUsage'] ?? 'Server Auth', 'Server Auth') === false) {
                return ['result' => 'failed', 'message' => gettext('This certificate is for a person or device, not for a web page.')];
            }
            $webgui->{'ssl-certref'} = $refid;
            Config::getInstance()->save();
            (new Backend())->configdRun('webgui restart 3', true);
            return ['result' => 'saved'];
        }
        return ['result' => 'failed', 'message' => gettext('This certificate does not exist any more.')];
    }

    private function title($info)
    {
        $name = $info['subject']['CN'] ?? $info['subject']['O'] ?? '';
        return is_array($name) ? (string)reset($name) : (string)$name;
    }

    /** @return string|null certificates and key as PEM */
    private function pkcs12($data, $password)
    {
        if (@openssl_pkcs12_read($data, $out, $password)) {
            return $out['cert'] . "\n" . ($out['pkey'] ?? '') . "\n" . implode("\n", $out['extracerts'] ?? []);
        }
        /* files made by older Windows versions use ciphers that are off by default */
        $pipes = [];
        $process = proc_open(
            ['/usr/bin/openssl', 'pkcs12', '-legacy', '-nodes', '-passin', 'env:P12'],
            [['pipe', 'r'], ['pipe', 'w'], ['file', '/dev/null', 'w']],
            $pipes,
            '/',
            ['P12' => $password, 'PATH' => '/usr/bin:/bin']
        );
        if (!is_resource($process)) {
            return null;
        }
        fwrite($pipes[0], $data);
        fclose($pipes[0]);
        $pem = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        return proc_close($process) === 0 && $pem !== '' ? $pem : null;
    }
}
