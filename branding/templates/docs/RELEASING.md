<!-- Generated from branding/templates/docs/RELEASING.md by branding/apply-brand.ps1. Edit the template. -->
# Releasing {{PRODUCT_NAME}} (maintainer guide)

Everything is free: GitHub (public repository, Actions, Releases) and Cloudflare
(Pages, DNS, Email Routing). The only paid item is the domain {{WEBSITE_DOMAIN}}.

## 1. Secure the accounts first

Whoever controls the repository, the domain or the pipeline controls what people install.

- [ ] GitHub: **two-factor authentication** (security key or authenticator app) for every maintainer.
- [ ] GitHub organisation: *Settings > Authentication security > Require two-factor authentication*.
- [ ] Cloudflare: 2FA, **DNSSEC** on, registrar lock on, auto-renew on.
- [ ] Cloudflare SSL/TLS: *Full (strict)*, *Always Use HTTPS*, minimum TLS 1.2.
- [ ] Never commit secrets. The build needs none: it uses GitHub's short-lived token.

## 2. Create the repository

1. Create the GitHub repository **{{GITHUB_REPO}}** (public).
2. Push this folder to it.
3. Repository settings:
   - *Code security*: **Private vulnerability reporting**, Dependabot alerts, secret scanning.
   - *Rules > Rulesets*: protect `main` (pull requests, no force-push, no deletion) and
     tags `v*` (maintainers only).
   - *Actions > General*: allow GitHub actions and `vmactions/freebsd-vm`; default
     workflow permissions **read-only**.
   - *Features*: enable **Discussions** (the website links to it).
4. **Pin every action to a commit SHA** in `.github/workflows/release.yml`.
   Dependabot keeps the pins up to date.

## 3. When a new OPNsense release comes out (January and July)

1. Read the release notes; note its FreeBSD version.
2. Update `OPNSENSE_VERSION`, `FREEBSD_VERSION` and `OPNSENSE_PUBKEY_SHA256` in
   `build/config.env`. Get the key's SHA-256 from `OPNsense-<version>.pub` on
   https://pkg.opnsense.org/releases/ and cross-check the key with the official
   documentation or release announcement.
3. Set `release:` in `.github/workflows/release.yml` to the same FreeBSD version.
4. Build and test (below).

Between image releases, users get every update directly from the OPNsense servers.

## 4. Test before every release

Build locally (`tools\windows-lab\lab.ps1 build -Images "nano vga serial dvd"`) or with
a manual GitHub run, read `build-report.txt`, then check:

| Check | Proxmox | ESXi | Hyper-V | VirtualBox | XCP-ng | Bare metal |
|---|---|---|---|---|---|---|
| Boots, disk grows | | | | | | |
| Unique root password on console (VM images) | | | | | | n/a |
| Installer asks for root password (ISO/USB) | | | | | | |
| GUI on LAN with the {{PRODUCT_NAME}} theme and Overview page | | | | | | |
| GUI **not** reachable from WAN, SSH closed | | | | | | |
| A security profile applies and Suricata runs | | | | | | |
| Firmware update from OPNsense works; theme stays | | | | | | |

Then work through the **Every release** list in [COMPLIANCE.md](COMPLIANCE.md):
source code collected (`lab.ps1 sources` locally; CI does it automatically),
licences reviewed, NOTICE.md and PRIVACY.md up to date.

## 5. Release

```sh
git tag -s v1.0.0 -m "{{PRODUCT_NAME}} 1.0.0"
git push origin v1.0.0
```

The workflow builds every image, attests provenance and publishes the GitHub Release.

## 6. Website ({{WEBSITE_DOMAIN}} on Cloudflare Pages)

1. *Workers & Pages > Create > Pages > Connect to Git*, choose the repository.
2. Build command: none. Build output directory: `website`.
3. *Custom domains*: add `{{WEBSITE_DOMAIN}}` (and `www`, redirected to it).
4. *Email Routing*: create `{{SECURITY_EMAIL}}` and forward it to your inbox.
5. Renew `website/.well-known/security.txt` (the `Expires` line) every year.
6. Check the headers at https://securityheaders.com after the first deploy.

## 7. Optional: get the theme into official OPNsense plugins

Community themes are accepted into https://github.com/opnsense/plugins. Once
`theme/os-theme-{{PRODUCT_SLUG}}` is merged there (as `misc/theme-{{PRODUCT_SLUG}}`), the
theme also updates from the OPNsense servers.
