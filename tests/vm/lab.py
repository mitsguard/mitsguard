"""Console, browser and client of the test network. Runs as root inside the network namespace "lan"."""
import base64, json, os, re, secrets, socket, subprocess, sys, time, urllib.request, uuid

VM = '/tmp/vm/'
URL = 'https://192.168.1.1'
failed, passed = [], []
T0 = time.time()


def say(*a):
    print(f'[{int(time.time() - T0) // 60:3d}:{int(time.time() - T0) % 60:02d}]', *a, flush=True)


def esc(s):
    return str(s).replace('%', '%25').replace('\r', ' ').replace('\n', '%0A')


def check(name, ok, detail=''):
    (passed if ok else failed).append(name)
    say('PASS' if ok else 'FAIL', name, '|', str(detail)[:600])
    if not ok:
        print(f'::error title=FAIL {esc(name)}::{esc(detail)[:1500]}', flush=True)
    return ok


def until(f, seconds, step=3):
    end = time.time() + seconds
    while True:
        try:
            r = f()
        except Exception:
            r = None
        if r or time.time() > end:
            return r
        time.sleep(step)


def starts():
    return len(re.findall(r"(?m)^(?!.*<118>).*Invoking early script 'edition'", console_log()))


def crashes(expected=[0]):
    """Starts that nobody asked for. Shows what the console said just before."""
    log = console_log()
    starts = [m.start() for m in re.finditer(r"(?m)^(?!.*<118>).*Invoking early script 'edition'", log)]
    found = len(starts) - 1 - expected[0]
    if found > 0:
        boot = log.rfind('---<<BOOT>>---', 0, starts[-1])
        before = re.sub(r'\x1b\[[0-9;?]*[a-zA-Z]', '', log[starts[-2]:boot])
        m = re.search(r'(?i)panic:|fatal trap|fatal double fault', before)
        text = before[max(0, m.start() - 300):m.start() + 5000] if m else before[-6000:]
        text = '\n'.join(x for x in text.replace('\r', '').split('\n') if x.strip())
        say('CONSOLE BEFORE THE CRASH:\n' + text)
        print(f'::error title=Console before the crash::{esc(text)[:3500]}', flush=True)
        expected[0] += found
    return max(found, 0)


def done(title):
    check('the firewall never crashed', not crashes(), 'it restarted by itself, see the log')
    text = f'{len(passed)} passed, {len(failed)} failed. ' + ('FAILED: ' + '; '.join(failed) if failed else 'Passed: ' + '; '.join(passed))
    print(f'::notice title={esc(title)}::{esc(text)[:3500]}', flush=True)
    sys.exit(1 if failed else 0)


def sh(cmd, timeout=60):
    try:
        r = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=timeout, errors='replace')
        return r.returncode, (r.stdout + r.stderr).strip()
    except subprocess.TimeoutExpired:
        return 124, 'timeout'


def expect_start():
    crashes.__defaults__[0][0] += 1


def monitor(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(VM + 'monitor.sock'); s.settimeout(3)
    try:
        s.recv(4096); s.sendall(cmd.encode() + b'\n'); time.sleep(.5); s.recv(4096)
    except socket.timeout:
        pass
    s.close()


def console_log():
    return open(VM + 'console.log', 'rb').read().decode(errors='replace')


# ---------------------------------------------------------------- client

def dhcp(seconds=240):
    """Asks for an address like any device. Returns what the firewall offered."""
    script = VM + 'lease.sh'
    open(script, 'w').write('#!/bin/sh\n[ "$1" = bound ] || [ "$1" = renew ] || exit 0\nip addr flush dev eth0\n'
                            'ip addr add $ip/$mask dev eth0\nip route replace default via $router\necho "ip=$ip router=$router dns=$dns" > ' + VM + 'lease\n')
    os.chmod(script, 0o755)
    if os.path.exists(VM + 'lease'):
        os.remove(VM + 'lease')
    until(lambda: sh(f'busybox udhcpc -i eth0 -n -q -t 3 -T 3 -s {script}', 30)[0] == 0, seconds)
    return open(VM + 'lease').read().strip() if os.path.exists(VM + 'lease') else ''


def dns(name, tries=1):
    """Address, '0.0.0.0' when blocked, '' without an answer"""
    code, out = sh(f'dig +short +time=4 +tries={tries} A {name} @192.168.1.1', 20)
    ips = re.findall(r'^[\d.]+$', out, re.M)
    return ips[0] if code == 0 and ips else ''


def http(url, timeout=15):
    """Status code of a page, 0 when nothing arrives"""
    code, out = sh(f"curl -s -o /dev/null -m {timeout} -w '%{{http_code}}' '{url}'", timeout + 5)
    return int(out[-3:]) if code == 0 and out[-3:].isdigit() else 0


# ---------------------------------------------------------------- console

class Console:
    def __init__(self):
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(VM + 'console.sock'); self.s.settimeout(.5)
        self.buf = ''

    def read(self, seconds, pattern):
        end = time.time() + seconds
        while time.time() < end:
            try:
                self.buf += self.s.recv(65536).decode(errors='replace')
            except socket.timeout:
                pass
            if re.search(pattern, self.clean()):
                return True
        return False

    def clean(self):
        return re.sub(r'\x1b\[[0-9;?]*[a-zA-Z]', '', self.buf).replace('\r', '')

    def type(self, text):
        for i in range(0, len(text), 60):
            self.s.sendall(text[i:i + 60].encode()); time.sleep(.03)

    def first_password(self, first, own):
        """Logs in with the password on the screen; the firewall asks for an own one."""
        self.buf = ''; self.type('\r'); self.read(20, r'login:\s*$')
        self.buf = ''; self.type('root\r'); self.read(15, r'assword:\s*$')
        self.buf = ''; self.type(first + '\r'); self.read(40, r'(?i)(new|own) password[^\n]*: ?$')
        self.buf = ''; self.type(own + '\r'); self.read(20, r'(?i)(again|repeat|retype)[^\n]*: ?$')
        self.buf = ''; self.type(own + '\r')
        return self.read(60, r'Enter an option:')

    def run(self, cmd, password, timeout=60):
        """Runs a command as root and returns (exit code, output)"""
        self.buf = ''; self.type('\r'); self.read(6, r'(login:|Enter an option:|[#%]|assword:)\s*$')
        for _ in range(6):
            t = self.clean()
            if re.search(r'assword:\s*$', t):
                self.buf = ''; self.type('\r'); self.read(10, r'login:\s*$')
            if re.search(r'login:\s*$', self.clean()):
                self.buf = ''; self.type('root\r'); self.read(10, r'assword:\s*$')
                self.buf = ''; self.type(password + '\r'); self.read(40, r'(Enter an option:|[#%]|login:)\s*$')
            if re.search(r'Enter an option:\s*$', self.clean()):
                self.buf = ''; self.type('8\r'); self.read(15, r'[#%]\s*$')
            if re.search(r'[#%]\s*$', self.clean()):
                break
            self.buf = ''; self.type('\r'); self.read(6, r'(login:|Enter an option:|[#%])\s*$')
        # the command travels as base64, so quotes and special characters cannot break
        u = uuid.uuid4().hex[:10]; b = base64.b64encode(cmd.encode()).decode()
        self.buf = ''; self.type(f"rm -f /tmp/t.b /tmp/t.sh\r"); self.read(5, r'[#%]\s*$')
        for i in range(0, len(b), 200):
            self.buf = ''; self.type(f"printf %s '{b[i:i + 200]}' >> /tmp/t.b\r"); self.read(5, r'[#%]\s*$')
        self.buf = ''
        self.type(f'openssl base64 -d -A -in /tmp/t.b -out /tmp/t.sh; echo A""{u}; sh /tmp/t.sh; echo "Z"{u}=$?\r')
        ok = self.read(timeout, rf'Z{u}=\d+')
        t = self.clean()
        m = re.search(rf'\nA{u}\n(.*?)Z{u}=(\d+)', t, re.S)
        return (int(m[2]), m[1].strip()) if ok and m else (124, 'no answer from the console: ' + t[-500:])


# ---------------------------------------------------------------- browser

class Browser:
    """Headless Chrome, steered over its debugging port"""

    def __init__(self):
        self.p = subprocess.Popen(['google-chrome', '--headless=new', '--no-sandbox', '--disable-gpu', '--disable-dev-shm-usage', '--ignore-certificate-errors',
                                   f'--user-data-dir={VM}chrome-{uuid.uuid4().hex[:6]}', '--remote-debugging-port=9333', '--window-size=1440,900',
                                   '--hide-scrollbars', 'about:blank'], stdout=-3, stderr=-3)
        tab = until(lambda: [x for x in json.load(urllib.request.urlopen('http://127.0.0.1:9333/json', timeout=3)) if x['type'] == 'page'][0], 40, 1)
        self.s = socket.create_connection(('127.0.0.1', 9333)); self.s.settimeout(60); self.i = 0
        path = tab['webSocketDebuggerUrl'].split('9333', 1)[1]
        self.s.sendall(f'GET {path} HTTP/1.1\r\nHost: 127.0.0.1:9333\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: '
                       f'{base64.b64encode(os.urandom(16)).decode()}\r\nSec-WebSocket-Version: 13\r\n\r\n'.encode())
        b = b''
        while b'\r\n\r\n' not in b:
            b += self.s.recv(1)
        self.errors = []
        for m in ('Runtime', 'Page'):
            self.call(m + '.enable')

    def _get(self, n):
        d = b''
        while len(d) < n:
            x = self.s.recv(n - len(d))
            if not x:
                raise ConnectionError('browser closed')
            d += x
        return d

    def _frame(self):
        m = b''
        while True:
            h = self._get(2); n = h[1] & 127
            if n == 126: n = int.from_bytes(self._get(2), 'big')
            elif n == 127: n = int.from_bytes(self._get(8), 'big')
            m += self._get(n)
            if h[0] & 128:
                return m

    def call(self, method, **params):
        self.i += 1; d = json.dumps({'id': self.i, 'method': method, 'params': params}).encode(); k = os.urandom(4); n = len(d)
        head = bytes([128 | n]) if n < 126 else bytes([254]) + n.to_bytes(2, 'big') if n < 65536 else bytes([255]) + n.to_bytes(8, 'big')
        self.s.sendall(b'\x81' + head + k + bytes(x ^ k[j % 4] for j, x in enumerate(d)))
        while True:
            r = json.loads(self._frame())
            if r.get('method') == 'Runtime.exceptionThrown':
                e = r['params']['exceptionDetails']; self.errors.append(str(e.get('exception', {}).get('description', e['text']))[:300])
            if r.get('id') == self.i:
                return r.get('result', {})

    def ev(self, js):
        return self.call('Runtime.evaluate', expression=js, returnByValue=True, awaitPromise=True).get('result', {}).get('value')

    def wait(self, js, seconds=30):
        r = until(lambda: self.ev(js), seconds, .5)
        if not r:
            say('browser: waited in vain for', js[:120], '| page says:', str(self.ev('document.body?document.body.innerText.slice(0,400):""')))
        return bool(r)

    def shot(self, name):
        os.makedirs(VM + 'shots', exist_ok=True)
        open(f'{VM}shots/{name}.png', 'wb').write(base64.b64decode(self.call('Page.captureScreenshot', format='png')['data']))

    def go(self, page, seconds=45):
        self.ev(f"location.hash='#/{page}'"); time.sleep(.6)
        return self.wait("document.querySelector('main')&&document.querySelector('main').innerHTML&&!document.querySelector('main .load')", seconds)

    def login(self, password):
        self.call('Page.navigate', url=URL + '/')
        self.wait("document.readyState=='complete'&&!!(document.querySelector('#usernamefld')||document.querySelector('main'))", 90)
        if self.ev("!!document.querySelector('#usernamefld')"):
            self.ev(f"document.querySelector('#usernamefld').value='root';document.querySelector('#passwordfld').value={json.dumps(password)};"
                    "document.querySelector('button[name=login]').click()")
            time.sleep(2)
        return self.wait("location.pathname.startsWith('/ui/edition/app')&&!!document.querySelector('main h1,.fp')", 60)

    def close(self):
        self.s.close(); self.p.kill()


def new_password():
    return 'lab-' + secrets.token_hex(8)
