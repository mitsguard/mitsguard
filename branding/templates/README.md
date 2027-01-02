<!-- Generated from branding/templates/README.md by branding/apply-brand.ps1. Edit the template. -->
<p align="center"><img src="branding/logo/logo.svg" alt="{{PRODUCT_NAME}}" width="330"></p>

<p align="center"><b>{{TAGLINE}}.</b><br>
A free, open-source next-generation firewall for every hypervisor and bare metal,<br>
from <a href="{{COMPANY_URL}}">{{COMPANY_NAME}}</a> for the community. Free forever.</p>

<p align="center"><img src="website/assets/dashboard.png" alt="{{PRODUCT_NAME}} status dashboard, shown with sample data" width="900"></p>

---

{{PRODUCT_NAME}} is a ready-to-run edition of [OPNsense](https://opnsense.org/) (FreeBSD) with:

- **One-click security profiles** (Home, Gaming, Office, School, Strict) that set up intrusion
  prevention, DNS filtering and community blocklists together.
- **Its own simple web interface:** dashboards, firewall policies, network, VPN, users, logs and
  updates in one clear menu. All other OPNsense pages stay available under *Advanced settings*.
- **Several protection levels at once**, with a list of everything that is included.
- **A rule tester** that shows if a connection is allowed and which policy decides, and *Block* buttons
  on the traffic page.
- **Reports and alerts by email:** a daily or weekly PDF, and a message when something stops working.
- **Ready-made networks** for work, home, guests, smart devices and gaming, with VLAN, DHCP and policies.
- **A setup guide** that asks everything first and then sets the firewall up with one click.
- **A security page** with a score and a list of what to fix, each item with a link to its setting.
- **Safer factory defaults:** a unique first password on every VM image that must be changed at
  the first login, admin access
  on LAN only over HTTPS, SSH off, CrowdSec on.
- **A gaming page** for open NAT and low delay on consoles and gaming PCs.
- **30+ plugins preinstalled** (open source, all off until you set them up): CrowdSec,
  ntopng, web proxy with ClamAV, dynamic routing (FRR), HAProxy, FreeRADIUS, mail filtering,
  Tailscale, SNMP/Zabbix, UPS support, automatic backups, guest tools for every hypervisor.
- **Images for every platform:** OVA, qcow2, VHDX, VHD, VMDK, ISO and USB.

The system and every plugin update and receive security patches **directly from the
official OPNsense servers**. {{PRODUCT_NAME}}'s own files (interface, theme, profiles) update
from this repository, signed with our release key. One button on *System > Updates* does both,
and saves a backup of your settings on your computer first.

## Features

| Area | What you get |
|---|---|
| Firewall | Stateful firewall, NAT, aliases, GeoIP blocking, IPv6 |
| Threat prevention | Suricata IPS (inline), CrowdSec community blocklists, Wazuh SIEM agent, CPU microcode fixes |
| VPN and access | WireGuard, OpenVPN, IPsec, Tailscale zero-trust access, two-factor login, FreeRADIUS (802.1X), captive portal, Dynamic DNS |
| Filtering | DNS blocklists (Unbound), web proxy (Squid) with ClamAV scanning and AD single sign-on, mail filtering (Postfix + Rspamd) |
| Visibility | ntopng, traffic reports, NetFlow, logs, SNMP, Zabbix, LLDP, disk health |
| Networking | Multi-WAN failover (SD-WAN), dynamic routing (BGP, OSPF, RIP, BFD), HAProxy load balancer, traffic shaping, high availability (CARP), VLANs, mDNS/broadcast relay, IPTV multicast |
| Management | HTTPS web interface with setup guide and dashboards, REST API, Let's Encrypt, automatic backups (SFTP, Nextcloud, Git), Monit watchdog, UPS shutdown (NUT) |
| Platforms | VMware, Proxmox/KVM, Hyper-V, VirtualBox, XCP-ng, Nutanix, bare metal |

## Downloads

Each release on the [Releases page]({{GITHUB_URL}}/releases) contains:

| File | Use for |
|---|---|
| `{{PRODUCT_NAME}}-<ver>.ova` | VMware ESXi / Workstation, VirtualBox |
| `{{PRODUCT_NAME}}-<ver>.qcow2` | Proxmox VE, KVM/QEMU, OpenStack, Nutanix AHV |
| `{{PRODUCT_NAME}}-<ver>.vhdx.xz` | Microsoft Hyper-V |
| `{{PRODUCT_NAME}}-<ver>.vhd.xz` | XCP-ng / XenServer |
| `{{PRODUCT_NAME}}-<ver>.vmdk` | VMware, manual import |
| `{{PRODUCT_NAME}}-<ver>.iso.xz` | Installer ISO for any hypervisor or server |
| `{{PRODUCT_NAME}}-<ver>-usb.img.xz` | USB installer for bare metal |
| `{{PRODUCT_NAME}}-<ver>-serial.img.xz` | USB installer with serial console |
| `SHA256SUMS`, `build-report.txt` | Checksums, verified upstream versions, plugin list |

**Always verify a download:**

```sh
sha256sum -c SHA256SUMS --ignore-missing
gh attestation verify {{PRODUCT_NAME}}-<ver>.qcow2 --repo {{GITHUB_REPO}}
```

- Install guide for each platform: [docs/INSTALL.md](docs/INSTALL.md)
- How to use every page: [user guide](docs/USER-GUIDE.md) ([PDF with pictures](docs/USER-GUIDE.pdf))
- Every menu, page and field: [list of functions](docs/FEATURES.md)
- Screen and keyboard of the firewall, step by step: [console guide](docs/CONSOLE.md)
- [Hardening checklist](docs/HARDENING.md)

## How it is built

```
official OPNsense images ─► verify: signed checksum list, checksum, image signature
(pkg.opnsense.org)            against the pinned OPNsense release key
                          ─► add theme, edition plugin, safe defaults, plugins
                          ─► ISO, USB, serial images + qcow2 / ova / vmdk / vhdx / vhd
                          ─► SHA256SUMS + signed build provenance ─► GitHub Release
```

- **GitHub:** pushing to the branch `build` [builds every image and tests it](.github/workflows/build.yml) in virtual
  machines. [The nightly test](.github/workflows/publish.yml) publishes a build on its release date, if all tests pass.
- **Windows, locally:** `tools\windows-lab\lab.ps1` builds and boots images on your own PC,
  with no admin rights needed. See [docs/BUILDING.md](docs/BUILDING.md).

## Change the branding

All names, colours, the domain and contacts live in **[branding/brand.env](branding/brand.env)**.
Edit it, run `powershell -ExecutionPolicy Bypass -File branding\apply-brand.ps1`, and every
logo, icon, the firewall theme, the website and these docs are regenerated.
Your own logo files go into `branding\custom\`. See [branding/BRAND.md](branding/BRAND.md).

## Repository layout

```
branding/          brand.env (edit me), templates, apply-brand.ps1, logos, icons
plugin/            edition plugin: interface back end, protection levels, first-boot hook
theme/             web interface and theme
build/             remaster + convert scripts, plugin list, OVA template, settings
tools/windows-lab/ local build and test lab for Windows (QEMU, no admin)
website/           {{WEBSITE_DOMAIN}} (static site, hosted on Hostinger)
docs/              install, user guide, hardening, building and release guides
```

`plugin/`, `theme/`, `website/`, the logos and the docs are generated from
`branding/templates/`. Edit the templates, then run `apply-brand.ps1`.

## Privacy

{{PRODUCT_NAME}} has no telemetry. CrowdSec (on by default) shares attacking IP addresses with
the CrowdSec network. Full list of outside services: [docs/PRIVACY.md](docs/PRIVACY.md).

## Help and ideas

Questions and ideas: [Discussions]({{GITHUB_URL}}/discussions). Bugs: [Issues]({{GITHUB_URL}}/issues).
Want to help? See [CONTRIBUTING.md](CONTRIBUTING.md).

## Security

Please report vulnerabilities privately. See [SECURITY.md](SECURITY.md).

## Licence and credits

{{PRODUCT_NAME}}'s own files are under the [BSD 2-Clause licence](LICENSE).
{{PRODUCT_NAME}} is built on OPNsense®, FreeBSD® and many other open-source projects. See [NOTICE.md](NOTICE.md).
{{PRODUCT_NAME}} is independent and not affiliated with or endorsed by Deciso B.V. or The FreeBSD Foundation.
