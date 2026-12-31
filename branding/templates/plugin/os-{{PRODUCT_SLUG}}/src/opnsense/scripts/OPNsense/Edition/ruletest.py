#!/usr/local/bin/python3
"""
Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.

Rule tester: would a new connection be allowed, and by which rule? Read only, sends nothing.
    ruletest.py FROM TO PROTO PORT INTERFACE     (INTERFACE: device name, or "auto")
It walks through the rules that are active in pf now: port forwards, the rules of the
interface where the connection comes in, then those where it leaves. Prints JSON.
"""
import ipaddress
import json
import re
import shlex
import socket
import subprocess
import sys


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, errors='replace')
    return r.returncode, r.stdout


class Net:
    """addresses of this firewall and where traffic goes"""
    def __init__(self):
        self.addr, self.groups, dev = {}, {}, None
        for line in run('/sbin/ifconfig', '-a')[1].split('\n'):
            m = re.match(r'(\S+): flags', line)
            if m:
                dev = m[1]
                self.addr[dev], self.groups[dev] = [], []
                continue
            m = re.match(r'\s+inet6? ([0-9a-f:.]+)(?:%\S+)?(?: --> \S+)?(?: netmask (0x[0-9a-f]+)| prefixlen (\d+))?', line)
            if m and dev:
                plen = bin(int(m[2], 16)).count('1') if m[2] else int(m[3] or (128 if ':' in m[1] else 32))
                self.addr[dev].append(ipaddress.ip_interface('%s/%d' % (m[1], plen)))
            m = re.match(r'\s+groups: (.*)', line)
            if m and dev:
                self.groups[dev] = m[1].split()

    def own(self, ip):
        return any(a.ip == ip for l in self.addr.values() for a in l)

    def connected(self, ip):
        found = [(a.network.prefixlen, d) for d, l in self.addr.items() for a in l if a.version == ip.version and ip in a.network]
        return max(found)[1] if found else None

    def route(self, ip):
        _, out = run('/sbin/route', '-n', 'get', '-inet6' if ip.version == 6 else '-inet', str(ip))
        m = re.search(r'interface: (\S+)', out)
        return m[1] if m else None

    def on(self, name, dev):
        return name == dev or name in self.groups.get(dev, [])


NET = Net()
_tables = {}


def in_table(name, ip):
    if (name, ip) not in _tables:
        _tables[(name, ip)] = run('/sbin/pfctl', '-q', '-t', name, '-T', 'test', str(ip))[0] == 0
    return _tables[(name, ip)]


def port_no(text):
    if text.isdigit():
        return int(text)
    for proto in ('tcp', 'udp'):
        try:
            return socket.getservbyname(text, proto)
        except OSError:
            pass
    return -1


class Rule:
    """one line of pfctl -sr or -sn"""
    WORDS = {'flags', 'label', 'ridentifier', 'user', 'group', 'icmp-type', 'icmp6-type', 'tag', 'tagged', 'set', 'probability',
             'received-on', 'os', 'tos', 'dscp', 'allow-opts', 'keep', 'modulate', 'synproxy', 'no', 'state', 'fragment', 'rtable',
             'queue', 'divert-to', 'dnpipe', 'dnqueue', 'max-pkt-rate', 'once', '->'}

    def __init__(self, line):
        self.line = line
        self.t = shlex.split(line.replace('{', ' { ').replace('}', ' } '), posix=True)
        self.action = self.t[0]
        self.quick = 'quick' in self.t
        self.dir = next((w for w in self.t[:5] if w in ('in', 'out')), None)
        self.label = self.after('label') or ''
        self.route_to = None
        m = re.search(r'route-to \(?\{?\s*\(?(\S+) ', line)
        if m:
            self.route_to = m[1]

    def after(self, word):
        return self.t[self.t.index(word) + 1] if word in self.t[:-1] else None

    def interface(self, dev):
        if 'on' not in self.t:
            return True
        i = self.t.index('on') + 1
        neg = self.t[i] == '!'
        return NET.on(self.t[i + 1 if neg else i], dev) != neg

    def end(self, i, ip, port):
        """checks 'from X port Y' or 'to X port Y' that starts at word i"""
        t = self.t
        neg = t[i] == '!'
        i += neg
        w = t[i]
        i += 1
        if w == 'any':
            ok = True
        elif w.startswith('<'):
            ok = in_table(w.strip('<>').split(':')[0], ip)
        elif w in ('urpf-failed', 'no-route', 'route'):
            return False
        elif w.startswith('(') or w == 'self':
            n = w.strip('()').split(':')
            devs = list(NET.addr) if n[0] == 'self' else [d for d in NET.addr if NET.on(n[0], d)]
            ok = any((ip in a.network if 'network' in n[1:] else ip == a.ip) for d in devs for a in NET.addr[d] if a.version == ip.version)
        elif i < len(t) - 1 and t[i] == '-':
            lo, hi = ipaddress.ip_address(w), ipaddress.ip_address(t[i + 1])
            ok = lo.version == ip.version and lo <= ip <= hi
            i += 2
        else:
            net = ipaddress.ip_network(w.split('%')[0], strict=False)
            ok = net.version == ip.version and ip in net
        if ok == neg:
            return False
        if i < len(t) and t[i] == 'port':
            if port is None:
                return False
            a, b = t[i + 1], t[i + 2] if i + 2 < len(t) else ''
            c = t[i + 3] if i + 3 < len(t) else ''
            if a in ('=', '!=', '<', '>', '<=', '>='):
                n = port_no(b)
                return {'=': port == n, '!=': port != n, '<': port < n, '>': port > n, '<=': port <= n, '>=': port >= n}[a]
            if b in ('><', '<>'):
                lo, hi = port_no(a), port_no(c)
                return lo < port < hi if b == '><' else port < lo or port > hi
            if ':' in a:
                lo, hi = (port_no(x) for x in a.split(':', 1))
                return lo <= port <= hi
            return port == port_no(a)
        return True

    def matches(self, direction, dev, src, dst, proto, sport, dport):
        t = self.t
        if self.dir and self.dir != direction or not self.interface(dev):
            return False
        head = t[:t.index('from')] if 'from' in t else t
        if 'inet' in head and src.version != 4 or 'inet6' in head and src.version != 6:
            return False
        p = self.after('proto')
        if p and p not in (proto, {'icmp6': 'ipv6-icmp'}.get(proto)):
            return False
        for w in ('icmp-type', 'icmp6-type'):
            if w in t and (self.after(w) not in ('echoreq', '8', '128') or not proto.startswith('icmp')):
                return False
        if 'tagged' in t or 'received-on' in t or 'user' in t or 'os' in t or 'fragment' in t:
            return False
        if 'flags' in t and proto == 'tcp' and not re.match(r'(any|S/)', self.after('flags')):
            return False
        if 'from' in t and not self.end(t.index('from') + 1, src, sport):
            return False
        return 'to' not in t or self.end(t.index('to') + 1, dst, dport)


def rules(what):
    out = []
    # -P: port numbers, because one name can stand for several ports
    for line in run('/sbin/pfctl', '-P', '-s', what)[1].split('\n'):
        if re.match(r'(pass|block|match|rdr|nat|binat|no) ', line):
            try:
                out.append(Rule(line))
            except (ValueError, IndexError):
                pass
    return out


def names():
    """label of a rule -> its description, from the file OPNsense loads into pf"""
    d = {}
    try:
        with open('/tmp/rules.debug', errors='replace') as f:
            for line in f:
                m = re.search(r'label "([^"]+)"[^#]*#\s*:?\s*(.*)', line)
                if m:
                    d.setdefault(m[1], m[2].strip())
                m = re.match(r'rdr .*port \{?([\d:]+)\}? -> (\S+).*# (.*)', line)
                if m:   # port forwards have no label
                    d.setdefault((m[1], m[2]), m[3].strip())
    except OSError:
        pass
    return d


def decide(ruleset, direction, dev, src, dst, proto, sport, dport):
    """pf: the last matching rule wins, unless a rule is quick"""
    hit = None
    for r in ruleset:
        if r.action in ('pass', 'block') and r.matches(direction, dev, src, dst, proto, sport, dport):
            hit = r
            if r.quick:
                break
    return hit


def main():
    src, dst, proto, port, dev = sys.argv[1:6]
    res = {'steps': []}
    src = ipaddress.ip_address(src)
    try:
        dst = ipaddress.ip_address(dst)
    except ValueError:
        # ask the DNS server of this firewall, as the devices do: a blocked name gets 0.0.0.0
        res['name'] = dst
        kind = 'AAAA' if src.version == 6 else 'A'
        ips = [x for x in run('/usr/bin/drill', '-Q', dst, '@127.0.0.1', kind)[1].split() if re.match(r'[0-9a-f:.]+$', x)]
        try:
            fam = socket.AF_INET6 if src.version == 6 else socket.AF_INET
            dst = ipaddress.ip_address(ips[0] if ips else socket.getaddrinfo(dst, None, fam)[0][4][0].split('%')[0])
        except (OSError, ValueError):
            return {'error': 'name'}
        if dst.is_unspecified:
            res.update(allowed=False, dns=True, src=str(src), dst=str(dst))
            return res
    if src.version != dst.version:
        return {'error': 'version'}
    dport = int(port) if proto in ('tcp', 'udp') else None
    if proto == 'icmp' and src.version == 6:
        proto = 'icmp6'
    sport = 50000 if dport is not None else None
    desc = names()
    pf = rules('rules')
    from_me = NET.own(src)
    dev = dev if dev != 'auto' else NET.connected(src) or NET.route(src)
    if dev not in NET.addr:
        return {'error': 'interface'}

    def step(kind, d, rule, **more):
        ok = rule is None or rule.action == 'pass'
        text = desc.get(rule.label, '') if rule else ''
        res['steps'].append({'kind': kind, 'device': d, 'allowed': ok, 'label': rule.label if rule else '', 'name': text, 'rule': rule.line if rule else '', **more})
        res.update(allowed=ok, src=str(src), dst=str(dst), indev=dev)
        return ok

    routed = None
    if not from_me:
        for r in rules('nat'):
            if r.action in ('rdr', 'no') and r.matches('in', dev, src, dst, proto, sport, dport):
                if r.action == 'no':
                    break
                m = re.search(r'-> (\S+?)(?: port (\S+))?(?: |$)', r.line)
                target = m[1].strip('()') if m else ''
                if target.startswith('<'):
                    ips = run('/sbin/pfctl', '-q', '-t', target.strip('<>'), '-T', 'show')[1].split()
                    target = ips[0] if ips else ''
                try:
                    new = ipaddress.ip_address(target)
                except ValueError:
                    break
                if m[2] and dport is not None:
                    first = port_no(m[2].split(':')[0])
                    dport = first if first > 0 else dport
                res['forward'] = {'to': str(new), 'port': dport, 'name': desc.get((re.sub(r'.*port (?:= )?([\d:]+) ->.*', r'\1', r.line), target), '')}
                dst = new
                if 'pass' in r.t[:3]:
                    step('forward', dev, None)
                    return res
                break
        hit = decide(pf, 'in', dev, src, dst, proto, sport, dport)
        if not step('in', dev, hit):
            return res
        routed = hit.route_to if hit else None
    if NET.own(dst):
        res['self'] = True
        return res
    out = routed if routed in NET.addr else NET.route(dst)
    if not out:
        res.update(allowed=False, noroute=True)
        return res
    res['outdev'] = out
    # address translation comes before the outgoing rules
    osrc = src
    for r in rules('nat'):
        if r.action == 'nat' and r.matches('out', out, src, dst, proto, sport, dport):
            mine = [a.ip for a in NET.addr[out] if a.version == src.version and not a.ip.is_link_local]
            osrc = mine[0] if mine else src
            res['nat'] = str(osrc)
            break
        if r.action == 'no' and r.matches('out', out, src, dst, proto, sport, dport):
            break
    step('out', out, decide(pf, 'out', out, osrc, dst, proto, sport, dport))
    return res


if __name__ == '__main__':
    try:
        print(json.dumps(main()))
    except Exception as e:
        print(json.dumps({'error': 'internal', 'detail': str(e)[:200]}))
