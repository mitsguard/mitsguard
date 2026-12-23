<!-- Generated from branding/templates/SECURITY.md by branding/apply-brand.ps1. Edit the template. -->
# Security policy

{{PRODUCT_NAME}} protects other people's networks, so security reports get top priority.

## Reporting a vulnerability

**Do not open a public issue.** Report privately:

- GitHub: **Security > Report a vulnerability** on {{GITHUB_URL}} (private advisory), or
- Email: **{{SECURITY_EMAIL}}**

Please include the {{PRODUCT_NAME}} version (`/usr/local/share/edition/VERSION` on the
firewall, also shown on the Overview page), what you found, steps to reproduce and the
impact you expect.

## What happens next

| When | What |
|---|---|
| Within 3 days | We confirm we received your report |
| Within 14 days | We share our assessment and a fix plan |
| Fix released | We publish an advisory and credit you (if you want) |

## Scope

| In scope (report to {{PRODUCT_NAME}}) | Report upstream instead |
|---|---|
| Edition plugin (overview page, security profiles, first-boot hook), theme | OPNsense core and plugins: https://opnsense.org/ |
| Build scripts, release pipeline, image integrity | FreeBSD base: https://www.freebsd.org/security/ |
| The {{WEBSITE_DOMAIN}} website | Suricata, CrowdSec, Squid and others: their own projects |

Not sure where something belongs? Report it to us and we will coordinate with upstream.

## Supported versions

Only the latest {{PRODUCT_NAME}} release is supported. Security patches for the system
and plugins come directly from the official OPNsense servers: keep the firewall updated
under **System > Firmware > Updates**.
