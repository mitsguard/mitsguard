<!-- Generated from branding/templates/docs/HARDENING.md by branding/apply-brand.ps1. Edit the template. -->
# {{PRODUCT_NAME}} hardening checklist

The fastest way: open **{{PRODUCT_NAME}} > Overview** in the web GUI. It scores your
firewall, lists what still needs attention with a link to each setting, and applies a
complete **security profile** in one click.

## What {{PRODUCT_NAME}} does out of the box

- VM images get a **unique root password** on first boot (no shared default).
- The admin web GUI uses **HTTPS** and listens on **LAN only**.
- **SSH is off.**
- WAN drops **private and bogon** addresses.
- **CrowdSec** (community blocklists) is on. It shares the IP addresses that attack you with CrowdSec; see [PRIVACY.md](PRIVACY.md).
- All packages come from the official OPNsense repository and are **signature-checked**.
- No {{PRODUCT_NAME}} telemetry and no proprietary add-ons (the only closed component is the CPU microcode, used on bare metal).

## Security profiles

| | Home | Office | School | Strict |
|---|---|---|---|---|
| Suricata IPS on WAN (drop) | Malware, botnets, phishing, known attackers | + exploits, scans, web and SQL attacks, DoS | + peer-to-peer, Tor | + remote-access tools, adware, DNS abuse |
| DNS blocklists | Threat intel + ads/trackers | Threat intel + scams + badware hosts | + adult, gambling, filter bypass, unsafe search | + aggressive ads/trackers, dynamic DNS |
| CrowdSec | On | On | On | On |

Profiles use the open ET Open rules and well-known public blocklists. Switching
profiles switches off rule sets the previous profile enabled; rule sets you enabled
yourself stay as they are. Every setting stays editable on the regular pages
(*Services > Intrusion Detection*, *Services > Unbound DNS > Blocklists*, *Services > CrowdSec*).

## Do these on day one

1. **Change the root password**: *System > Access > Users > root* (16+ characters).
2. **Create your own admin account** for daily use: *System > Access > Users > Add*, group `admins`.
3. **Turn on two-factor login (TOTP)**: *System > Access > Servers > Add*
   (type *Local + Timebased One Time Password*), add an OTP seed to your user, then select
   that server under *System > Settings > Administration > Authentication*.
4. **Keep the GUI on LAN** (default) and enable **HTTP Strict Transport Security**:
   *System > Settings > Administration*.
5. **Keep SSH off.** If you need it: LAN only, keys only. Untick *Permit password login*
   and *Permit root user login*.
6. **Update**: *System > Firmware > Updates*. Repeat weekly.
7. **Back up the configuration, encrypted**: *System > Configuration > Backups*, tick
   *Encrypt*. Keep the file and its password off the firewall.

## More protection

| Layer | Where | Settings |
|---|---|---|
| Country blocking | *Firewall > Aliases* (type GeoIP) | Needs a free MaxMind licence key (or a DB-IP Lite URL); use the alias in WAN block rules |
| Web proxy + antivirus | *Services > Squid Web Proxy*, *Services > C-ICAP*, *Services > ClamAV* | For schools: category filtering and download scanning |
| Logging | *System > Settings > Logging* | Add a remote syslog / SIEM target |
| Guest and IoT networks | *Interfaces > Devices > VLAN* | Separate VLANs; block access to LAN and the GUI |

## Good habits

- Never expose the web GUI, SSH or the console to the internet.
- Use separate VLANs for management, guests and IoT devices.
- Review IPS alerts and firewall logs weekly.
- Remove rules and services you no longer use.
