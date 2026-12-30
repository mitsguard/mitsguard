# Notices and credits

{{PRODUCT_NAME}} is an independent, free edition of OPNsense by {{COMPANY_NAME}}.
{{PRODUCT_NAME}}'s own files (theme, edition plugin, branding, build scripts, website,
docs) are under the BSD 2-Clause licence in `LICENSE`.

## OPNsense

OPNsense is Copyright (c) 2014-2026 Deciso B.V. and its contributors, under the
BSD 2-Clause licence. All its copyright notices stay in place. The complete
copyright list, conditions and disclaimer are in
[licenses/OPNsense-LICENSE.txt](licenses/OPNsense-LICENSE.txt).

## Components

The {{PRODUCT_NAME}} images contain software from many other projects. Each keeps
its own copyright and licence; the licence texts are included inside the images
(under `/usr/local/share/licenses/` and in the FreeBSD base system). Every
release lists every package with its licence in `packages.tsv` and
`<release>-LICENSES.txt`. Main components:

| Component | Licence | Project |
|---|---|---|
| OPNsense (core and plugins) | BSD 2-Clause | https://opnsense.org/ |
| FreeBSD | BSD | https://www.freebsd.org/ |
| Suricata | GPL-2.0 | https://suricata.io/ |
| CrowdSec | MIT | https://www.crowdsec.net/ |
| Squid | GPL-2.0 | https://www.squid-cache.org/ |
| c-icap | LGPL-2.1 | https://c-icap.sourceforge.net/ |
| ClamAV | GPL-2.0 | https://www.clamav.net/ |
| ntopng (Community) | GPL-3.0 | https://www.ntop.org/ |
| FRRouting | GPL-2.0 | https://frrouting.org/ |
| HAProxy | GPL-2.0 / LGPL-2.1 | https://www.haproxy.org/ |
| FreeRADIUS | GPL-2.0 | https://freeradius.org/ |
| Postfix | IPL-1.0 / EPL-2.0 | https://www.postfix.org/ |
| Rspamd | Apache-2.0 | https://rspamd.com/ |
| Redis 7.2 | BSD 3-Clause | https://redis.io/ |
| Monit | AGPL-3.0 | https://mmonit.com/monit/ |
| Zabbix agent | AGPL-3.0 | https://www.zabbix.com/ |
| Wazuh agent | GPL-2.0 | https://wazuh.com/ |
| Tailscale | BSD 3-Clause | https://tailscale.com/ |
| Net-SNMP | BSD-style | http://www.net-snmp.org/ |
| Network UPS Tools | GPL-2.0 | https://networkupstools.org/ |
| smartmontools | GPL-2.0 | https://www.smartmontools.org/ |
| ddclient | GPL-2.0 | https://ddclient.net/ |
| WireGuard tools | GPL-2.0 / MIT | https://www.wireguard.com/ |
| OpenVPN | GPL-2.0 | https://openvpn.net/ |
| strongSwan | GPL-2.0 | https://www.strongswan.org/ |
| Unbound | BSD 3-Clause | https://nlnetlabs.nl/projects/unbound/ |
| open-vm-tools | LGPL-2.1 / GPL-2.0 | https://github.com/vmware/open-vm-tools |

**CPU microcode is not open source.** The Intel and AMD microcode packages
contain firmware that Intel and AMD allow to be redistributed in unmodified form
under their own licences (included in the images). It fixes CPU security flaws
on bare metal and is ignored inside virtual machines.

**No licence in the package data.** `packages.tsv` shows three packages as
`UNKNOWN`. Their source was checked by hand: `ntp` (NTP licence and BSD 2-Clause),
`xe-guest-utilities` (BSD 2-Clause) and `cpustats` (part of the OPNsense ports
collection, BSD 2-Clause).

## Source code

For every release, the complete corresponding source code of every package in
the images is published next to the images as `<release>-sources.tar.*`
(join the parts with `cat`). It contains the OPNsense core, plugins, ports and
src repositories at the matching release tag and the original source archive of
every package. `<release>-SOURCES.txt` describes it.

**Written offer.** For at least three years after we distribute a release, and
for as long as we offer spare parts or support for it, {{COMPANY_NAME}} will give
anyone who asks a complete machine-readable copy of the corresponding source code
of the GPL, LGPL and AGPL software in that release, for no more than the cost of
physically performing the distribution. Write to {{SECURITY_EMAIL}} and name the
release.

## Trademarks

OPNsense® is a registered trademark of Deciso B.V.
FreeBSD® is a registered trademark of The FreeBSD Foundation.
All other trademarks belong to their owners. Their use here identifies the
software {{PRODUCT_NAME}} is built on, or compares it with other products, and does
not imply endorsement. {{PRODUCT_NAME}} is not affiliated with Deciso B.V., The
FreeBSD Foundation, Netgate, Fortinet or Sophos.
