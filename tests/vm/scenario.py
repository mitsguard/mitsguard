#!/usr/bin/env python3
"""
Uses a firewall like a new owner would and checks that it protects. Start the image with start.sh first.

  scenario.py boot                       the image starts and shows its web page
  scenario.py new <version> [levels]     setup guide, protection, a real attack pattern, restart, power cut
  scenario.py offline <version>          no internet during the setup guide; it must repair itself later
  scenario.py update <version>           an installed 1.2.0 gets this version through its own update button
With OVERLAY=1, "new" and "offline" first copy the files of this version onto an older image (quick test).
"""
import json, os, re, sys, time
from lab import *

what, version = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else '')
levels = (sys.argv[3] if len(sys.argv) > 3 else 'home-school').split('-')
title = os.environ.get('TITLE', what)
overlay = os.environ.get('OVERLAY') == '1'
pw = new_password()
killed_before = 0


def first_screen():
    return until(lambda: re.findall(r'password:  (\S+)', console_log()), 600)


def booted():
    return until(lambda: sh("curl -sk -m 5 https://192.168.1.1/ | grep -q usernamefld")[0] == 0, 420, 5)


def root(cmd, timeout=60):
    c = Console()
    try:
        return c.run(cmd, pw, timeout)
    finally:
        c.s.close()


def number(cmd, timeout=60):
    m = re.findall(r'\d+', root(cmd, timeout)[1])
    return int(m[-1]) if m else -1


RULES = "cat /usr/local/etc/suricata/opnsense.rules/*.rules 2>/dev/null | grep -cE '^(alert|drop|reject) '"
LOADED = "cat /var/log/suricata/suricata_*.log /var/log/suricata/latest.log 2>/dev/null | grep -oE '[0-9]+ rules successfully loaded' | tail -1"
MEMORY = ("echo free $(( ($(sysctl -n vm.stats.vm.v_free_count)+$(sysctl -n vm.stats.vm.v_inactive_count)+$(sysctl -n vm.stats.vm.v_laundry_count))*4/1024 )) MB;"
          "swapinfo -m | tail -1; ps axo rss,command | sort -nr | head -5 | cut -c1-70; dmesg | grep -c 'was killed'")


def attack_blocked():
    """a normal page passes, the same server with the attack text does not"""
    return http('http://10.0.2.2:8080/normal.txt') == 200 and http('http://10.0.2.2:8080/attack.txt', 8) != 200


def protection(when, lists_wait=300):
    n = until(lambda: (lambda x: x if x > 1000 else 0)(number(RULES)), 60) or number(RULES)
    check(f'{when}: attack rules installed', n > 1000, n)
    ok = until(attack_blocked, 420, 10)
    check(f'{when}: an attack pattern is blocked, a normal page passes', bool(ok),
          f"normal {http('http://10.0.2.2:8080/normal.txt')}, attack {http('http://10.0.2.2:8080/attack.txt', 8)}, {root(LOADED)[1]}")
    until(lambda: dns('bet365.com') == '0.0.0.0', lists_wait, 5)
    say(when, 'lists:', root("cat /var/log/resolver/latest.log | grep -aoE '(blocklist: http.*|error reading.*|unable to down.*|dnsbl_module: .*)' | tail -14; ls /usr/local/etc/edition")[1])
    names = {n: dns(n, 4) for n in ('bet365.com', 'pornhub.com', 'googleads.g.doubleclick.net', 'github.com', 'wikipedia.org')}
    if 'school' in levels or 'office' in levels:
        check(f'{when}: gambling and adult sites blocked', names['bet365.com'] == names['pornhub.com'] == '0.0.0.0', names)
    check(f'{when}: ads blocked', names['googleads.g.doubleclick.net'] == '0.0.0.0', names)
    check(f'{when}: normal sites work', names['github.com'] not in ('', '0.0.0.0') and until(lambda: http('https://github.com/') == 200 and http('https://www.wikipedia.org/') == 200, 60), names)
    say(when, 'memory:', root(MEMORY)[1].replace('\n', ' | '))
    killed = number("dmesg | awk '/---<<BOOT>>---/{n=0} /was killed/{n++} END{print n+0}'")
    check(f'{when}: the firewall did not crash', not crashes(), 'it restarted by itself, see the log')
    check(f'{when}: no program stopped for lack of memory', killed <= killed_before, root("dmesg | grep 'was killed'")[1])


def night_job():
    code, out = root("cat /var/cron/tabs/root /var/cron/tabs/nobody 2>/dev/null | grep 'edition refresh'")
    check('the nightly update job is active', code == 0 and re.match(r'\d+\s+[2-5]\s+\*\s+\*\s+\*', out), out)
    # DNS must keep answering while the lists are renewed: ask every second
    import threading
    gap, stop = [0, 0], []

    def watch():
        last = time.time()
        while not stop:
            if dns('github.com'):
                last = time.time()
            gap[0] = max(gap[0], time.time() - last); time.sleep(1)
    t = threading.Thread(target=watch); t.start()
    root('rm -rf /tmp/bl_cache')   # as if a day had passed
    start = time.time(); code, out = root('configctl edition refresh', 1500); took = time.time() - start
    time.sleep(60); stop.append(1); t.join()
    check('the nightly update works', code == 0 and 'OK' in out, f'{took:.0f} s, {out[-300:]}')
    check('DNS keeps answering during the nightly update', gap[0] < 60, f'longest time without an answer: {gap[0]:.0f} s')
    say(f'nightly update took {took:.0f} s, longest DNS gap {gap[0]:.0f} s')


def cable():
    """pull the internet cable and plug it in again"""
    for _ in range(2):
        monitor('set_link nwan off'); time.sleep(25); monitor('set_link nwan on'); time.sleep(40)
    check('survives an unplugged internet cable', not crashes(), 'it restarted by itself, see the log')
    check('internet is back after plugging the cable in', bool(until(lambda: http('https://github.com/') == 200, 180)))


def start_without_cable():
    """the cable is not plugged in when the firewall starts, and comes later"""
    monitor('set_link nwan off'); restart('restart without a cable'); time.sleep(150)
    if (os.environ.get('NIC') or 'virtio-net-pci') == 'virtio-net-pci':
        out = root("grep -ah 'edition protection: vtnet' /var/log/system/latest.log | tail -2; ifconfig vtnet1 | egrep 'options|status'; date -u")[1]
        check('no cable: the waiting packets are removed', 'waiting packets removed' in out, out)
    monitor('set_link nwan on'); time.sleep(60)
    check('survives plugging the cable in after the start', not crashes(), 'it restarted by itself, see the log')
    check('internet is back', bool(until(lambda: http('https://github.com/') == 200, 240)))


def reload_rules():
    """what the nightly update and the button do with a running Suricata"""
    for name, cmd in (('live reload', 'pkill -USR2 suricata'), ('restart of Suricata', 'configctl ids restart'), ('button Update rules now', 'configctl ids update')) * 2:
        root(cmd, 300); time.sleep(75)
        if not check(f'{name}: the firewall did not crash', not crashes(), 'it restarted by itself, see the log'):
            booted(); time.sleep(30)
        check(f'{name}: an attack pattern is blocked', bool(until(attack_blocked, 240, 10)))


def restart(how):
    global killed_before
    killed_before = 0
    expect_start()
    size = len(console_log())
    if how != 'power cut':
        c = Console(); c.run('sync', pw); c.type('/sbin/reboot\r'); c.s.close()
    else:
        monitor('system_reset')
    time.sleep(20)
    up = until(lambda: re.search(r'login:', console_log()[size:][-3000:]), 420, 5)
    check(f'starts again after a {how}', bool(up) and bool(booted()), console_log()[-400:])
    check('the crash detector sees this start', starts() == crashes.__defaults__[0][0] + 1, (starts(), crashes.__defaults__[0][0]))


def guide(b, internet=True):
    """The setup guide, with the same clicks as a person"""
    if b.ev("!!document.querySelector('.fp form')"):
        b.ev("(f=>{f.password.value=f.confirm.value='short';f.requestSubmit()})(document.querySelector('.fp form'))"); time.sleep(3)
        check('a short password is refused', b.ev("!!document.querySelector('.fp form')"))
        b.ev(f"(f=>{{f.password.value=f.confirm.value={json.dumps(pw)};f.requestSubmit()}})(document.querySelector('.fp form'))")
    b.wait("!!document.querySelector('.setup')", 90); b.shot('guide-1')
    time.sleep(2)
    if b.ev("document.querySelector('.steps .on')?.dataset.step") == 'password':   # already chosen on the console
        b.ev("document.querySelector('[data-step=system]').click()")
    for step in ('system', 'internet', 'lan', 'protection', 'policies', 'vpn'):
        if not b.wait(f"document.querySelector('.steps .on')?.dataset.step==='{step}'&&!!document.querySelector('#fm')", 60):
            return check('setup guide: ' + step, False, b.ev('document.body.innerText.slice(0,800)'))
        time.sleep(1)
        if step == 'system':
            b.ev("setv('hostname','ci-fw')")
        if step == 'protection':
            b.ev(f"{json.dumps(levels)}.forEach(k=>{{const e=document.querySelector('[data-lv='+k+']');if(!e.classList.contains('on'))e.click()}})"); time.sleep(1)
        b.ev("document.querySelector('#fm').requestSubmit()"); time.sleep(2)
    if not b.wait("!!document.querySelector('[data-start]')", 60):
        return check('setup guide: last page', False, b.ev('document.body.innerText.slice(0,800)'))
    b.shot('guide-2'); b.ev("document.querySelector('[data-start]').click()")
    start, last = time.time(), ''
    while time.time() - start < 1800:
        time.sleep(4)
        try:
            x = b.ev("[...document.querySelectorAll('#rl li')].map(l=>l.innerText.replace(/\\n/g,': ')).join(' ; ')") or ''
            if b.ev("!!document.querySelector('[data-end]')"):
                break
            if b.ev("!!document.querySelector('#rf [data-c]')"):
                check('setup guide runs without an error', False, x); b.ev("document.querySelector('#rf [data-c]').click()")
        except Exception as e:
            x = str(e)
        x = re.sub(r'\d+:\d+', '', x)
        if x != last:
            say('guide:', x[-250:]); last = x
    final = b.ev("document.querySelector('#rl').innerText") or ''
    b.shot('guide-3'); say('guide took', int(time.time() - start), 's:', final.replace('\n', ' | '))
    check('setup guide finishes', b.ev("!!document.querySelector('[data-end]')"), final)
    if internet:
        check('setup guide: no warning about missing rules', 'could not be downloaded' not in final, final)
    else:
        check('setup guide says that the rules are missing', 'could not be downloaded' in final, final)


def status():
    return json.loads(root('configctl edition status', 60)[1])


def ips_page(b):
    b.go('ips'); time.sleep(1); b.shot('ips')
    return b.ev("document.querySelector('main').innerText") or ''


def pages(b):
    ids = b.ev("BOOT.menu.flatMap(g=>g.items.filter(i=>i.native).map(i=>i.id))") or []
    bad = []
    for p in ids:
        ok = b.go(p); err = b.ev("document.querySelector('main>.err')?.textContent||''")
        if not ok or err or not b.ev("document.querySelector('main h1')?.textContent||''"):
            bad.append(f'{p}: {err}')
    check(f'all {len(ids)} pages open without an error', len(ids) > 40 and not bad and not b.errors, (bad, b.errors[:5]))


def copy_files():
    """quick test: the files of this version on an older image"""
    code, out = root('fetch -q -o /tmp/u.tgz http://10.0.2.2:8080/files.tar.gz && tar -xzf /tmp/u.tgz -C /usr/local && '
                     f"echo 'MITSGuard {version}' > /usr/local/share/edition/VERSION && rm -f /var/lib/php/cache/* && service configd restart", 90)
    check('files copied', code == 0, out)


def start_new():
    first = first_screen()
    if not check('starts and shows its first password', bool(first), console_log()[-600:]):
        done(title)
    lease = dhcp()
    check('a device gets an address from the firewall', 'router=192.168.1.1' in lease and 'dns=192.168.1.1' in lease, lease)
    check('web page answers', bool(booted()))
    return first[-1]


if what == 'boot':
    sh('ip addr add 192.168.1.50/24 dev eth0')
    ok = booted()
    monitor('screendump /tmp/vm/screen.ppm')
    check('starts and shows its web page', bool(ok), console_log()[-800:])
    done(title)

first = start_new()
if overlay or what == 'update':
    c = Console(); check('first password on the console', c.first_password(first, pw), c.clean()[-300:]); c.s.close()
    if what != 'update':
        copy_files()
if what == 'offline':
    monitor('set_link nwan off'); time.sleep(3)
b = Browser()
check('login', b.login(pw if overlay or what == 'update' else first), b.ev('document.body.innerText.slice(0,300)'))

if what == 'update':
    # the state in which 1.2.0 leaves many firewalls: level on, no rules, no night job
    root(f'configctl edition apply {"-".join(levels)}', 1500)
    root('rm -f /usr/local/etc/suricata/opnsense.rules/*.rules /usr/local/etc/suricata/rules/*.rules; configctl ids restart', 200)
    check('before: no rules, as in 1.2.0', number(RULES) == 0)
    killed_before = max(0, number("dmesg | awk '/---<<BOOT>>---/{n=0} /was killed/{n++} END{print n+0}'"))
    if os.environ.get('SIGNED'):   # the real signed files, waiting in the repository
        root(f"sed -i '' 's|^URL=.*|URL={os.environ['SIGNED']}|' /usr/local/opnsense/scripts/OPNsense/Edition/update.sh")
    else:                          # signed with a key made for this test
        root("sed -i '' 's|^URL=.*|URL=http://10.0.2.2:8080/updates|' /usr/local/opnsense/scripts/OPNsense/Edition/update.sh;"
             'fetch -q -o /usr/local/share/edition/update.pub http://10.0.2.2:8080/updates/test.pub')
    code, out = root('configctl edition update check')
    check('the update is offered', '"status":"update"' in out and version in out, out)
    root('configctl edition update install')
    ok = until(lambda: (lambda x: x if re.search('"state":"(done|error)"', x) else '')(root('configctl edition update progress')[1]), 180, 5)
    check('the update installs', 'is installed' in str(ok), ok)
    b.login(pw); b.go('dash', 60)   # the owner looks at the dashboard
    n = until(lambda: (lambda x: x if x > 1000 else 0)(number(RULES)), 600, 15)
    check('the update repairs the missing rules by itself', bool(n), (n, root('grep -ah "edition" /var/log/system/latest.log /var/log/configd/latest.log | tail -15')[1]))
elif what == 'offline':
    guide(b, internet=False)
    s = status(); ips = [x for x in s['checks'] if x['id'] == 'ips'][0]
    check('dashboard shows that intrusion prevention has no rules', not ips['ok'] and s['rules'] == 0, ips)
    check('page shows that nothing is blocked', 'Nothing is blocked yet' in ips_page(b), '')
    lists = "grep -o '<type>hgz[^<]*' /conf/config.xml; ls -la /conf/backup | tail -4; grep -c . /conf/config.xml"
    say('block lists before:', root(lists)[1])
    time.sleep(20); monitor('set_link nwan on'); time.sleep(45)
    say('block lists after:', root(lists)[1])
    check('survives plugging the cable in', not crashes(), 'it restarted by itself, see the log')
    n = until(lambda: (lambda x: x if x > 1000 else 0)(number(RULES)), 900, 15)
    check('rules are downloaded by themselves when the internet is back', bool(n), (n, root('grep -ah "edition" /var/log/system/latest.log /var/log/configd/latest.log | tail -15')[1]))
else:
    # somebody opens a site before it is blocked: the firewall must not remember that answer
    check('before setup: the site is open', bool(until(lambda: dns('bet365.com') not in ('', '0.0.0.0'), 120)), dns('bet365.com'))
    guide(b)

protection('after setup', 5 if what == 'new' else 300)
s = status()
check('version', version in s['product']['version'], s['product']['version'])
check('dashboard: protection is green', all(x['ok'] for x in s['checks'] if x['id'] in ('ips', 'dnsbl', 'crowdsec')), [(x['id'], x['detail']) for x in s['checks'] if not x['ok']])
if b.ev('1') != 1 or not b.login(pw):
    b = Browser(); b.login(pw)
text = ips_page(b)
check('page shows the number of rules', re.search(r'Attack rules\s+[\d,]{4,}', text), text[-500:])
reload_rules()
night_job()
if what == 'new':
    if s.get('light'):
        check('little memory: swap file active', 'md98' in root('swapinfo')[1], root('swapinfo')[1])
        check('little memory: small lists', 'hgz011' not in root("grep -o '<type>hgz[^<]*' /conf/config.xml")[1])
    pages(b)
restart('restart'); protection('after a restart')
if what == 'new':
    cable(); protection('after unplugging the cable')
    start_without_cable(); protection('after a start without a cable')
    restart('power cut'); protection('after a power cut')
    check('10 MB download', sh("curl -s -o /dev/null -m 60 -w '%{size_download}' 'https://speed.cloudflare.com/__down?bytes=10000000'", 70)[1] == '10000000')
if overlay and what == 'new':
    say('log:', root('grep -ah "edition" /var/log/system/latest.log /var/log/configd/latest.log | tail -20')[1])
b.close()
done(title)
