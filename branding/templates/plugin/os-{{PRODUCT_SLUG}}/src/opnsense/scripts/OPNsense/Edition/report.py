#!/usr/local/bin/python3
"""
Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.

Reports and alerts by email (runs as root via configd).
    report.py send daily|weekly    make the report and send it
    report.py pdf daily|weekly     make the report, print it as JSON (base64)
    report.py test                 send a test email, print the result as JSON
    report.py watch                look for problems and send alerts (every 5 minutes, from the scheduler)
Mail goes only to the server and people the administrator entered. No other service is contacted.
"""
import base64
import fcntl
import glob
import gzip
import html
import json
import os
import re
import smtplib
import ssl
import subprocess
import sys
import syslog
import time
import xml.etree.ElementTree as ET
import zlib
from collections import Counter
from datetime import datetime, timedelta
from email.message import EmailMessage
from email.utils import formatdate, make_msgid

PRODUCT = '{{PRODUCT_NAME}}'
STATE = '/var/db/edition-watch.json'
LOGIN = re.compile(r'user (\S{1,40}) (authenticated successfully|could not authenticate) for WebGui\b.* at (\S+)')
LAST = '/var/db/edition-report-last.json'
SCRIPTS = '/usr/local/opnsense/scripts'


def run(*cmd, timeout=60):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, errors='replace', timeout=timeout)
        return r.stdout
    except (OSError, subprocess.TimeoutExpired):
        return ''


def run_json(*cmd, **kw):
    try:
        return json.loads(run(*cmd, **kw) or 'null')
    except ValueError:
        return None


def configd(*words):
    return run_json('/usr/local/sbin/configctl', *words)


CONFIG = ET.parse('/conf/config.xml').getroot()


def kids(path):
    e = CONFIG.find(path)
    return [] if e is None else list(e)


def conf(path, default=''):
    e = CONFIG.find(path)
    return (e.text or default).strip() if e is not None else default


HOST = '%s.%s' % (conf('system/hostname', 'firewall'), conf('system/domain', 'internal'))
SET = {e.tag: (e.text or '') for e in kids('OPNsense/Edition/report')}


def ifname(dev):
    for e in kids('interfaces'):
        if (e.findtext('if') or '') == dev:
            return e.findtext('descr') or e.tag.upper()
    return dev


def num(n):
    return f'{int(n):,}'


def size(b):
    b = float(b)
    for u in ('B', 'KB', 'MB', 'GB', 'TB'):
        if b < 1024 or u == 'TB':
            return f'{b:.1f} {u}' if b < 10 and u != 'B' else f'{b:.0f} {u}'
        b /= 1024


# ---------- what the report says ----------

def netflow(provider, field, start, end, hits=8, flt=''):
    r = run_json('/usr/local/bin/python3', SCRIPTS + '/netflow/get_top_usage.py', '--provider', provider, '--start_time', str(start),
                 '--end_time', str(end), '--key_fields', field, '--value_field', 'octets', '--max_hits', str(hits), '--filter', flt)
    return [x for x in r or [] if x.get(field)] if isinstance(r, list) else []


def device_names():
    names = {}
    for tag in ('dnsmasq/hosts', 'OPNsense/dnsmasq/hosts'):
        for e in CONFIG.findall(tag):
            for ip in (e.findtext('ip') or '').split(','):
                if ip:
                    names[ip] = e.findtext('descr') or e.findtext('host') or ''
    try:
        with open('/var/db/dnsmasq.leases') as f:
            for line in f:
                w = line.split()
                if len(w) > 3 and w[3] != '*':
                    names.setdefault(w[2], w[3])
    except OSError:
        pass
    return names


def read_log(pattern, start):
    """lines of all log files that were changed since start, oldest file first"""
    for name in sorted((f for f in glob.glob(pattern) if os.path.getmtime(f) >= start), key=os.path.getmtime):
        try:
            with (gzip.open(name, 'rt', errors='replace') if name.endswith('.gz') else open(name, errors='replace')) as f:
                yield from f
        except (OSError, EOFError):
            pass


def when(line):
    m = re.search(r'(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.\d+)?([+-]\d\d:?\d\d|Z)?', line)
    if not m:
        return 0
    try:
        z = (m[2] or '').replace('Z', '+0000').replace(':', '')
        return datetime.strptime(m[1] + z, '%Y-%m-%dT%H:%M:%S%z').timestamp() if z else datetime.fromisoformat(m[1]).timestamp()
    except ValueError:
        return 0


def dns(start):
    try:
        sys.path.insert(0, '/usr/local/opnsense/site-python')
        from duckdb_helper import DbConnection
        with DbConnection('/var/unbound/data/unbound.duckdb', read_only=True) as db:
            if db.connection is None or not db.table_exists('query'):
                return None
            q = db.connection.execute
            total, blocked = q('SELECT COUNT(*), COUNT(CASE action WHEN 1 THEN 1 END) FROM query WHERE time >= ?', [start]).fetchone()
            top = q('SELECT domain, COUNT(*) c FROM query WHERE action = 1 AND time >= ? GROUP BY domain ORDER BY c DESC LIMIT 8', [start]).fetchall()
            return {'total': total, 'blocked': blocked, 'top': [(d.rstrip('.'), c) for d, c in top]}
    except Exception:
        return None


def gateways():
    r = run_json(SCRIPTS + '/routes/gateway_status.php')
    return [g for g in (r.values() if isinstance(r, dict) else r or []) if isinstance(g, dict)]


def disk():
    w = run('/bin/df', '-k', '/').split('\n')
    c = w[1].split() if len(w) > 1 else []
    return (int(c[4].rstrip('%')), int(c[3]) * 1024) if len(c) > 4 else (0, 0)


def collect(kind):
    now = int(time.time())
    start = now - (7 if kind == 'weekly' else 1) * 86400
    names = device_names()

    def who(ip):
        return f'{names[ip]} ({ip})' if names.get(ip) else ip
    rep = {'kind': kind, 'start': start, 'end': now, 'tiles': [], 'parts': [], 'notes': []}

    # traffic
    wans = [e.findtext('if') for e in kids('interfaces') if e.tag == 'wan' or (e.findtext('ipaddr') or '') in ('dhcp', 'pppoe')]
    lans = [e.findtext('if') for e in kids('interfaces') if e.findtext('if') not in wans and e.findtext('if') and not (e.findtext('if') or '').startswith('lo')]
    if conf('OPNsense/Netflow/collect/enable') == '1':
        total = {'in': 0, 'out': 0}
        for wan in wans[:4]:
            for d in total:
                total[d] += sum(int(x['total']) for x in netflow('FlowInterfaceTotals', 'if', start, now, 5, f'if={wan},direction={d}'))
        rep['tiles'] += [('Downloaded', size(total['in'])), ('Uploaded', size(total['out']))]
        use = Counter()
        for lan in lans[:12]:
            for x in netflow('FlowSourceAddrTotals', 'src_addr', start, now, 10, f'if={lan}'):
                use[x['src_addr']] += int(x['total'])
        mine = [(who(ip), n) for ip, n in use.most_common(10)]
        rep['parts'].append(('Devices with the most traffic', [(a, n, size(n)) for a, n in mine[:8]], 'No traffic recorded.'))
    else:
        rep['notes'].append('Traffic per device is missing: switch on the traffic history under Logs & Reports, Traffic.')

    # firewall log
    blocked, ports, src = 0, Counter(), Counter()
    for line in read_log('/var/log/filter/filter_*.log*', start):
        if ',block,in,' in line and when(line) >= start:
            blocked += 1
            w = line.split('] ')[-1].split(',')
            if len(w) > 21 and w[8] == '4' and w[16] in ('tcp', 'udp'):
                ports[f'{w[21]} ({w[16].upper()})'] += 1
                src[w[18]] += 1
    rep['tiles'].append(('Connections blocked', num(blocked)))
    if ports:
        rep['parts'].append(('Ports that were tried and blocked most', [(p, n, num(n)) for p, n in ports.most_common(6)], ''))

    # intrusion prevention
    if conf('OPNsense/IDS/general/enabled') == '1':
        sig, stopped, seen = Counter(), 0, 0
        for line in read_log('/var/log/suricata/eve.json*', start):
            if '"alert"' not in line or when(line) < start:
                continue
            try:
                a = json.loads(line)
            except ValueError:
                continue
            if a.get('event_type') == 'alert':
                seen += 1
                stopped += a['alert'].get('action') == 'blocked'
                sig[a['alert'].get('signature', '')] += 1
        rep['tiles'].append(('Attacks found', num(seen)))
        rep['parts'].append((f'Intrusion prevention: {num(seen)} events, {num(stopped)} stopped', [(s, n, num(n)) for s, n in sig.most_common(8)], 'No attacks found.'))
    else:
        rep['notes'].append('Intrusion prevention is off.')

    # DNS filter
    d = dns(start)
    if d:
        part = 100 * d['blocked'] / d['total'] if d['total'] else 0
        rep['tiles'].append(('Websites blocked', num(d['blocked'])))
        rep['parts'].append((f"DNS filter: {num(d['blocked'])} of {num(d['total'])} questions blocked ({part:.1f}%)", [(n, c, num(c)) for n, c in d['top']], 'Nothing was blocked.'))
    else:
        rep['notes'].append('Blocked websites are missing: switch on the DNS report under Logs & Reports, DNS report.')

    # logins
    ok, bad = Counter(), Counter()
    for line in read_log('/var/log/audit/audit_*.log*', start):
        if when(line) < start:
            continue
        m = LOGIN.search(line)
        if m:
            (bad if m[2] == 'could not authenticate' else ok)[f'{m[1]} from {m[3]}'] += 1
    lines = [(f'Login: {k}', n, num(n)) for k, n in ok.most_common(5)] + [(f'Wrong password: {k}', n, num(n)) for k, n in bad.most_common(5)]
    rep['parts'].append(('Logins to the firewall', lines, 'Nobody logged in.'))

    # the box itself
    pct, free = disk()
    st = configd('edition', 'status') or {}
    boot = re.search(r'sec = (\d+)', run('/sbin/sysctl', '-n', 'kern.boottime'))
    up = (now - int(boot[1])) // 3600 if boot else 0
    facts = [('Security score', f"{st.get('score', 0)} of 100"), ('Protection level', (st.get('applied') or {}).get('name') or 'None chosen'),
             ('Version', st.get('product', {}).get('version', '')), ('Running since', f'{up // 24} days {up % 24} hours'), ('Disk', f'{pct}% used, {size(free)} free')]
    for g in gateways():
        ok_ = g.get('status_translated') or g.get('status') or ''
        facts.append((f"Internet: {g.get('name')}", ok_ if g.get('delay') in (None, '~') else f"{ok_}, delay {g['delay']}, loss {g.get('loss')}"))
    rep['facts'] = facts
    rep['todo'] = [c['title'] for c in st.get('checks', []) if not c.get('ok')][:6]
    return rep


def title(rep):
    f = '%d %b %Y'
    a, b = datetime.fromtimestamp(rep['start']), datetime.fromtimestamp(rep['end'])
    return ('Weekly' if rep['kind'] == 'weekly' else 'Daily') + ' report', f"{HOST}, {a.strftime(f)} {a:%H:%M} to {b.strftime(f)} {b:%H:%M}"


# ---------- PDF: A4 pages with the two built-in fonts ----------

W = [278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278] + [556] * 10 + [278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722,
     667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556, 333, 556, 556, 500,
     556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584]


def width(t, s):
    return sum(W[ord(c) - 32] if 32 <= ord(c) < 127 else 556 for c in t) * s / 1000


class Pdf:
    def __init__(self):
        self.pages, self.cur, self.y = [], [], 0

    def color(self, c):
        return ' '.join(f'{int(c[i:i + 2], 16) / 255:.3f}' for i in (1, 3, 5))

    def rect(self, x, y, w, h, c):
        self.cur.append(f'{self.color(c)} rg {x:.1f} {y:.1f} {w:.1f} {h:.1f} re f')

    def text(self, x, y, t, s=10, bold=False, c='#1f2933', right=False):
        t = str(t)
        if right:
            x -= width(t, s) * (1.06 if bold else 1)
        raw = t.encode('cp1252', 'replace').replace(b'\\', b'\\\\').replace(b'(', b'\\(').replace(b')', b'\\)').decode('cp1252')
        self.cur.append(f'BT {self.color(c)} rg /F{2 if bold else 1} {s} Tf {x:.1f} {y:.1f} Td ({raw}) Tj ET')

    def cut(self, t, s, w):
        t = re.sub(r'[\x00-\x1f]', ' ', str(t))
        if width(t, s) <= w:
            return t
        while t and width(t + '...', s) > w:
            t = t[:-1]
        return t + '...'

    def page(self):
        self.cur = []
        self.pages.append(self.cur)
        self.y = 790

    def need(self, h):
        if self.y - h < 60:
            self.page()

    def save(self):
        obj = ['<</Type/Catalog/Pages 2 0 R>>', None, '<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>',
               '<</Type/Font/Subtype/Type1/BaseFont/Helvetica-Bold/Encoding/WinAnsiEncoding>>']
        kids = []
        for p in self.pages:
            data = zlib.compress('\n'.join(p).encode('cp1252', 'replace'))
            kids.append(f'{len(obj) + 1} 0 R')
            obj.append(f'<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Resources<</Font<</F1 3 0 R/F2 4 0 R>>>>/Contents {len(obj) + 2} 0 R>>')
            obj.append((f'<</Length {len(data)}/Filter/FlateDecode>>stream\n'.encode(), data, b'\nendstream'))
        obj[1] = f"<</Type/Pages/Kids[{' '.join(kids)}]/Count {len(kids)}>>"
        out, pos = bytearray(b'%PDF-1.4\n%\xe2\xe3\xcf\xd3\n'), []
        for i, o in enumerate(obj, 1):
            pos.append(len(out))
            out += b'%d 0 obj\n' % i + (b''.join(o) if isinstance(o, tuple) else o.encode()) + b'\nendobj\n'
        x = len(out)
        out += b'xref\n0 %d\n0000000000 65535 f \n' % (len(obj) + 1) + b''.join(b'%010d 00000 n \n' % p for p in pos)
        return bytes(out + b'trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF\n' % (len(obj) + 1, x))


def pdf(rep):
    p, (t, sub) = Pdf(), title(rep)
    p.page()
    p.rect(0, 770, 595, 72, '{{COLOR_DARK}}')
    p.text(40, 806, PRODUCT, 18, True, '#ffffff')
    p.text(40, 786, sub, 10, False, '#d5dbe3')
    p.text(555, 802, t, 14, True, '#ffffff', True)
    p.y = 745
    tiles = rep['tiles'][:6]
    w = (515 - 10 * (len(tiles) - 1)) / max(len(tiles), 1)
    for i, (n, v) in enumerate(tiles):
        x = 40 + i * (w + 10)
        p.rect(x, p.y - 48, w, 48, '#f1f4f7')
        p.text(x + 8, p.y - 20, v, 14, True)
        p.text(x + 8, p.y - 38, p.cut(n, 8, w - 12), 8, False, '#5a6472')
    p.y -= 78
    p.text(40, p.y, 'The firewall', 12, True)
    p.y -= 18
    for n, v in rep['facts']:
        p.need(16)
        p.text(40, p.y, p.cut(n, 9.5, 170), 9.5, False, '#5a6472')
        p.text(220, p.y, p.cut(v, 9.5, 330), 9.5)
        p.y -= 15
    for head, rows, none in rep['parts']:
        p.need(60)
        p.y -= 14
        p.text(40, p.y, p.cut(head, 12, 480), 12, True)
        p.y -= 18
        if not rows:
            p.text(40, p.y, none, 9.5, False, '#5a6472')
            p.y -= 15
        top = max([r[1] for r in rows], default=1) or 1
        for n, v, s in rows:
            p.need(16)
            p.text(40, p.y, p.cut(n, 9.5, 300), 9.5)
            p.rect(350, p.y - 1, max(1, 135 * v / top), 8, '#257de0')
            p.text(555, p.y, s, 9.5, False, '#1f2933', True)
            p.y -= 16
    for head, items in (('You can still improve', rep['todo']), ('Not in this report', rep['notes'])):
        if items:
            p.need(50)
            p.y -= 14
            p.text(40, p.y, head, 12, True)
            p.y -= 18
            for i in items:
                p.need(16)
                p.text(40, p.y, p.cut('-  ' + i, 9.5, 515), 9.5)
                p.y -= 15
    for i, p.cur in enumerate(p.pages, 1):
        p.text(40, 30, f'{PRODUCT} by {{COMPANY_NAME}}', 8, False, '#5a6472')
        p.text(555, 30, f'Page {i} of {len(p.pages)}', 8, False, '#5a6472', True)
    return p.save()


# ---------- mail ----------

def page(head, sub, body):
    return f'''<!doctype html><html><body style="margin:0;background:#f1f4f7;font:14px Arial,Helvetica,sans-serif;color:#1f2933">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:20px 10px"><table role="presentation" width="620" cellpadding="0" cellspacing="0" style="max-width:620px;background:#fff">
<tr><td style="background:{{COLOR_DARK}};color:#fff;padding:18px 24px"><b style="font-size:18px">{html.escape(PRODUCT)}</b><br>{html.escape(head)}<br><span style="font-size:12px;color:#d5dbe3">{html.escape(sub)}</span></td></tr>
<tr><td style="padding:20px 24px">{body}</td></tr></table></td></tr></table></body></html>'''


def report_mail(rep):
    e = html.escape
    t, sub = title(rep)
    cell = 'style="padding:4px 0;border-bottom:1px solid #e6eaee"'
    b = '<table width="100%">' + ''.join(f'<tr><td {cell}>{e(n)}</td><td align="right" {cell}><b>{e(v)}</b></td></tr>' for n, v in rep['tiles'] + rep['facts']) + '</table>'
    txt = [f'{t}: {sub}', ''] + [f'{n}: {v}' for n, v in rep['tiles'] + rep['facts']]
    for head, rows, none in rep['parts']:
        b += f'<h3 style="font-size:15px;margin:20px 0 6px">{e(head)}</h3>' + (f'<table width="100%">' + ''.join(
            f'<tr><td {cell}>{e(str(n))}</td><td align="right" {cell}>{e(s)}</td></tr>' for n, _, s in rows) + '</table>' if rows else e(none))
        txt += ['', head] + ([f'  {n}: {s}' for n, _, s in rows] or ['  ' + none])
    for head, items in (('You can still improve', rep['todo']), ('Not in this report', rep['notes'])):
        if items:
            b += f'<h3 style="font-size:15px;margin:20px 0 6px">{head}</h3><ul style="margin:0;padding-left:20px">' + ''.join(f'<li>{e(i)}</li>' for i in items) + '</ul>'
            txt += ['', head] + ['  ' + i for i in items]
    return f'{t} of {HOST}', '\n'.join(txt), page(t, sub, b)


def send(subject, text, body, attach=None):
    """raises an exception with the reason when the mail server does not take the mail"""
    to = [x for x in SET.get('recipients', '').split(',') if x]
    if not (SET.get('server') and SET.get('sender') and to):
        raise ValueError('The mail settings are not complete.')
    m = EmailMessage()
    m['Subject'], m['From'], m['To'] = re.sub(r'[\r\n]', ' ', subject), f"{PRODUCT} <{SET['sender']}>", ', '.join(to)
    m['Date'], m['Message-ID'] = formatdate(localtime=True), make_msgid(domain=SET['sender'].split('@')[-1])
    m.set_content(text)
    m.add_alternative(body, subtype='html')
    if attach:
        m.add_attachment(attach[1], maintype='application', subtype='pdf', filename=attach[0])
    port, sec = int(SET.get('port') or 587), SET.get('security') or 'starttls'
    ctx = ssl.create_default_context()
    cls = smtplib.SMTP_SSL if sec == 'tls' else smtplib.SMTP
    with cls(SET['server'], port, timeout=25, **({'context': ctx} if sec == 'tls' else {})) as s:
        if sec == 'starttls':
            s.starttls(context=ctx)
        if SET.get('username') and sec != 'none':
            s.login(SET['username'], SET.get('password', ''))
        s.send_message(m)


def reason(e):
    if isinstance(e, smtplib.SMTPAuthenticationError):
        return 'The mail server refused the user name or password. Gmail and Yahoo need an app password.'
    if isinstance(e, ssl.SSLCertVerificationError):
        return 'The certificate of the mail server is not trusted, or it belongs to another name.'
    if isinstance(e, (smtplib.SMTPNotSupportedError, ssl.SSLError)):
        return 'The mail server does not offer this kind of encryption on this port. Try 587 with STARTTLS or 465 with TLS.'
    if isinstance(e, smtplib.SMTPRecipientsRefused):
        return 'The mail server refused the recipient.'
    if isinstance(e, smtplib.SMTPResponseException):
        return f"The mail server refused the mail: {e.smtp_code} {(e.smtp_error or b'').decode(errors='replace') if isinstance(e.smtp_error, bytes) else e.smtp_error}"[:300]
    if isinstance(e, ValueError):
        return str(e)
    if isinstance(e, (OSError, smtplib.SMTPException)):
        return 'The mail server did not answer. Check the server name, the port and the internet connection.'
    return 'The mail could not be sent.'


def remember(kind, ok, message):
    with open(LAST + '.tmp', 'w') as f:
        json.dump({'time': int(time.time()), 'kind': kind, 'ok': ok, 'message': message}, f)
    os.chmod(LAST + '.tmp', 0o644)
    os.replace(LAST + '.tmp', LAST)
    syslog.openlog('edition-report')
    syslog.syslog(syslog.LOG_NOTICE if ok else syslog.LOG_ERR, f'{kind}: {message}')


# ---------- alerts ----------

def problems():
    """key -> (what is wrong, text when it is over); only for the kinds that are switched on"""
    p = {}
    if SET.get('gateway') == '1':
        # OPNsense tests a gateway only when that is switched on, so look at the ports too
        for e in kids('interfaces'):
            how, dev = e.findtext('ipaddr') or '', e.findtext('if') or ''
            if e.findtext('enable') == '1' and (how in ('dhcp', 'pppoe') or e.findtext('gateway')):
                state, name = run('/sbin/ifconfig', dev), e.findtext('descr') or e.tag.upper()
                why = 'the cable is unplugged' if 'status: no carrier' in state else '' if re.search(r'\sinet \d', state) else 'it has no address from the provider'
                if why:
                    p['gw if ' + e.tag] = (f'Internet connection {name} is down: {why}.', f'Internet connection {name} works again.')
        for g in gateways():
            if g.get('status') in ('down', 'force_down'):
                p['gw ' + g['name']] = (f"Internet connection {g['name']} is down.", f"Internet connection {g['name']} works again.")
    if SET.get('disk') == '1':
        pct, free = disk()
        if pct >= 90:
            p['disk'] = (f'The disk is {pct}% full. Only {size(free)} are free.', 'The disk has enough free space again.')
    if SET.get('service') == '1':
        def alive(name):
            return subprocess.run(['/bin/pgrep', '-q', name]).returncode == 0
        for on, proc, label in ((conf('OPNsense/unboundplus/general/enabled') == '1', 'unbound', 'DNS (Unbound)'),
                                (conf('OPNsense/IDS/general/enabled') == '1', 'suricata', 'Intrusion prevention'),
                                (conf('dnsmasq/enable') == '1', 'dnsmasq', 'DHCP server (Dnsmasq)')):
            if on and not alive(proc):
                p['svc ' + proc] = (f'{label} is not running.', f'{label} runs again.')
    if SET.get('vpn') == '1':
        peers = {e.findtext('pubkey'): e.findtext('name') for e in CONFIG.findall('OPNsense/wireguard/client/clients/client') if e.findtext('enabled') == '1'}
        for line in run('/usr/bin/wg', 'show', 'all', 'dump').split('\n'):
            w = line.split('\t')
            # only tunnels that this firewall keeps up itself: phones come and go
            if len(w) == 9 and w[3] != '(none)' and w[8] != 'off' and w[1] in peers and time.time() - int(w[5]) > 300:
                p['wg ' + w[1]] = (f'VPN tunnel {peers[w[1]]} (WireGuard) is down.', f'VPN tunnel {peers[w[1]]} (WireGuard) works again.')
        up = {m[1] for m in re.finditer(r'^(\S+): #\d+, ESTABLISHED', run('/usr/local/sbin/swanctl', '--list-sas'), re.M)}
        for e in CONFIG.findall('OPNsense/Swanctl/Connections/Connection'):
            if e.findtext('enabled') == '1' and (e.findtext('remote_addrs') or '') not in ('', '%any', '0.0.0.0/0') and e.get('uuid') not in up:
                n = e.findtext('description') or e.findtext('remote_addrs')
                p['ipsec ' + e.get('uuid')] = (f'VPN tunnel {n} (IPsec) is down.', f'VPN tunnel {n} (IPsec) works again.')
    return p


def watch():
    try:
        with open(STATE) as f:
            old = json.load(f)
    except (OSError, ValueError):
        old = {}
    now = int(time.time())
    was, queue, once = old.get('open', {}), old.get('queue', []), old.get('once', {})
    p = problems()
    stamp = datetime.now().strftime('%d %b %H:%M')
    fresh = {}
    for k, (bad, good) in p.items():
        if k in was:
            fresh[k] = was[k]
        elif k in once or k == 'disk':   # seen two times in a row, so a short hiccup sends nothing
            queue.append([stamp, bad])
            fresh[k] = good
    for k, good in was.items():
        # a kind that was switched off sends no "works again"
        if k not in p and SET.get({'gw': 'gateway', 'disk': 'disk', 'svc': 'service'}.get(k.split()[0], 'vpn')) == '1':
            queue.append([stamp, good])
    boot = re.search(r'sec = (\d+)', run('/sbin/sysctl', '-n', 'kern.boottime'))
    boot = int(boot[1]) if boot else 0
    if SET.get('service') == '1' and old.get('boot') and abs(boot - old['boot']) > 120:
        queue.append([stamp, f"The firewall was restarted at {datetime.fromtimestamp(boot):%H:%M}."])
    last = old.get('last', now)
    if SET.get('login') == '1':
        good, bad = set(), Counter()
        for line in read_log('/var/log/audit/audit_*.log', last - 1):
            if not last <= when(line) < now:
                continue
            m = LOGIN.search(line)
            if m and m[2] == 'could not authenticate':
                bad[m[3]] += 1
            elif m:
                good.add((m[1], m[3]))
        known = old.get('known', [])
        for u, ip in sorted(good):
            if [u, ip] not in known:
                queue.append([stamp, f'{u} logged in to the firewall from a new address: {ip}'])
                known = (known + [[u, ip]])[-200:]
        for ip, n in bad.items():
            if n >= 5:
                queue.append([stamp, f'{n} wrong passwords from {ip}.'])
        old['known'] = known
    queue = queue[-50:]
    if queue:
        e = html.escape
        subject = f'{HOST}: {queue[-1][1]}' if len(queue) == 1 else f'{HOST}: {len(queue)} messages'
        try:
            send(subject, '\n'.join(f'{a}  {b}' for a, b in queue), page('Alert', HOST, '<table width="100%">' + ''.join(
                f'<tr><td width="100" style="padding:6px 0;color:#5a6472;vertical-align:top">{e(a)}</td><td style="padding:6px 0">{e(b)}</td></tr>' for a, b in queue) + '</table>'))
            remember('alert', True, f'{len(queue)} message(s) sent')
            queue = []
        except Exception as x:    # kept and sent later, for example when the internet is back
            remember('alert', False, reason(x))
    new = {'open': fresh, 'once': {k: 1 for k in p}, 'queue': queue, 'boot': boot, 'last': now, 'known': old.get('known', [])}
    with open(STATE + '.tmp', 'w') as f:
        json.dump(new, f)
    os.chmod(STATE + '.tmp', 0o600)
    os.replace(STATE + '.tmp', STATE)


def main():
    os.umask(0o077)
    what = sys.argv[1] if len(sys.argv) > 1 else ''
    kind = 'weekly' if sys.argv[2:3] == ['weekly'] else 'daily'
    if what == 'watch':
        with open('/var/run/edition-watch.lock', 'w') as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except OSError:
                return
            watch()
    elif what == 'test':
        try:
            send(f'Test from {HOST}', 'Email from your firewall works.', page('Test', HOST, '<p style="margin:0">Email from your firewall works.</p>'))
            remember('test', True, 'Test email sent')
            print(json.dumps({'status': 'ok', 'message': 'The mail server accepted the test email. Look in your inbox, and in the spam folder.'}))
        except Exception as x:
            remember('test', False, reason(x))
            print(json.dumps({'status': 'failed', 'message': reason(x)}))
    elif what in ('send', 'pdf'):
        rep = collect(kind)
        name = f"{{PRODUCT_SLUG}}-{kind}-{datetime.fromtimestamp(rep['end']):%Y-%m-%d}.pdf"
        if what == 'pdf':
            print(json.dumps({'name': name, 'pdf': base64.b64encode(pdf(rep)).decode()}))
            return
        try:
            send(*report_mail(rep), (name, pdf(rep)))
            remember(kind, True, 'Report sent')
        except Exception as x:
            remember(kind, False, reason(x))
            sys.exit(1)
    else:
        sys.exit('usage: report.py send|pdf daily|weekly, test, watch')


if __name__ == '__main__':
    main()
