<!-- Generated from branding/templates/docs/PRIVACY.md by branding/apply-brand.ps1. Edit the template. -->
# Privacy: what a {{PRODUCT_NAME}} firewall sends, and where

{{PRODUCT_NAME}} itself collects **nothing**: there is no {{PRODUCT_NAME}} telemetry, no
account and no licence check. {{COMPANY_NAME}} receives no data from your firewall.

Some built-in features contact outside services. Your public IP address is
visible to each of them. In the EU and many other places an IP address counts
as personal data, so if you run {{PRODUCT_NAME}} for an organisation, mention these
services in your own privacy notice.

## On by default

| Feature | Service | What is sent | Turn off |
|---|---|---|---|
| **CrowdSec** community blocklists | CrowdSec SAS (France): Central API | The IP addresses that attacked your firewall, the attack type and time ("signals"). In return your firewall downloads the community blocklist. | *Services > CrowdSec > Settings*: switch off the agent and the bouncer (you lose the community blocklist too) |
| Firmware and plugin updates | OPNsense mirrors (Deciso B.V. and mirror operators) | Normal download requests: IP address, firmware version | *System > Firmware > Settings* (not recommended: you stop getting security fixes) |
| Time | NTP pool servers | Normal time requests | *Services > Network Time* |

## Only when you press *Check for updates*

| Feature | Service | What is sent |
|---|---|---|
| {{PRODUCT_NAME}} updates (*{{PRODUCT_NAME}} > Updates*) | GitHub (Microsoft) | A normal download request: IP address. No firewall details, no identifier |

The firewall never checks for {{PRODUCT_NAME}} updates by itself.

## Only when you switch them on

| Feature | Service |
|---|---|
| Suricata rule downloads (security profiles), every night | Rule set publishers, e.g. Proofpoint Emerging Threats Open, abuse.ch |
| DNS blocklists, every night | The list publishers you choose |
| ClamAV antivirus | ClamAV signature mirrors (Cisco Talos) |
| Let's Encrypt certificates | Let's Encrypt (ISRG) |
| Tailscale | Tailscale Inc. coordination servers |
| Dynamic DNS | The DNS provider you choose |
| Wazuh, Zabbix, SNMP, NetFlow | Only the servers you configure |
| Reports and alerts by email | Only your own mail server. Reports contain device names, addresses and names of blocked websites |
| Off-box backups | Only the SFTP, Nextcloud or Git server you configure |
| Crash reporter | Only if you press *Submit* on the crash report page (sent to OPNsense) |

## The website

{{WEBSITE_DOMAIN}} is a static site hosted by Hostinger, with DNS and protection from
Cloudflare. We add no cookies, analytics or trackers. Hostinger and Cloudflare
process connection data (such as IP addresses) to deliver and protect the site.
Fonts load from Google Fonts, so Google also sees your visitors' IP addresses.
The page asks GitHub for the newest version number and download links, so GitHub sees them too.

Questions: {{SECURITY_EMAIL}}
