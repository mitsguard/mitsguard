<!-- Generated from branding/templates/docs/RELEASING.md by branding/apply-brand.ps1. Edit the template. -->
# Releasing {{PRODUCT_NAME}} (maintainer guide)

Almost everything is free: GitHub (public repository, Actions, Releases) and Cloudflare
(DNS, Email Routing). The paid items are the domain {{WEBSITE_DOMAIN}} and the
Hostinger plan that hosts the website.

## 1. Secure the accounts first

Whoever controls the repository, the domain or the pipeline controls what people install.

- [ ] GitHub: **two-factor authentication** (security key or authenticator app) for every maintainer.
- [ ] GitHub organisation: *Settings > Authentication security > Require two-factor authentication*.
- [ ] Hostinger: 2FA.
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
4. **Pin every action to a commit SHA** in `.github/workflows/`.
   Dependabot keeps the pins up to date.

## 3. When a new OPNsense release comes out (January and July)

1. Read the release notes; note its FreeBSD version.
2. Update `OPNSENSE_VERSION`, `FREEBSD_VERSION` and `OPNSENSE_PUBKEY_SHA256` in
   `build/config.env`. Get the key's SHA-256 from `OPNsense-<version>.pub` on
   https://pkg.opnsense.org/releases/ and cross-check the key with the official
   documentation or release announcement.
3. Set `release:` in `.github/workflows/build.yml` to the same FreeBSD version.
4. Build and test (below).

Between image releases, users get every OPNsense update directly from the OPNsense servers.

### Updates of {{PRODUCT_NAME}}'s own files

*{{PRODUCT_NAME}} > Updates* on the firewall has one button for both parts: first our own
files (theme, overview page, profiles, boot hooks), then OPNsense. A part without a new
version is skipped. Our part is a small signed file in `updates/` on the `main` branch:

1. Raise `MG_VERSION` in `build/config.env`.
2. `bash build/make-update.sh <release-key.pem> "What changed, in one line" release/update`
3. Commit and push `release/update/`. It waits there. Firewalls read only `updates/`; the release
   workflow moves the files there on the release date (see part 5).

**The release key** is the only thing that lets code onto installed firewalls. Keep it off
GitHub, protected by a passphrase, with a second copy offline. The images contain only the
public half (`share/edition/update.pub`). If the key is lost, installed firewalls can no
longer be updated this way; if it is stolen, publish an update with a new `update.pub` at once.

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

A release waits at least a week between the build and its publication.

1. Merge the change into `main`, then build it: `git push origin main:build`. The workflow *Build and test*
   builds every image, attests provenance and tests the finished files in virtual machines (`tests/vm/`).
2. Write the number of that run, the commit and the release date into `release/candidate.env`, and push the
   signed update (`release/update/`) to `main`.
3. *Nightly test and release* tests the same files every night. On the release date, and only if every test
   passed, it publishes exactly those files and then the signed update. GitHub sends an email when a test fails.

Do not change `.github/workflows/` while a build waits: GitHub then refuses to create the release tag.
To stop a release, empty `RUN_ID` in `release/candidate.env`.

Virtual machines cannot replace a real computer: try the USB image on one before the release date.

## 6. Website ({{WEBSITE_DOMAIN}} on Hostinger, DNS on Cloudflare)

Publish the GitHub repository first: the website links to it.

1. Hostinger hPanel: add `{{WEBSITE_DOMAIN}}` as a website (empty/custom site, no
   WordPress) and note the plan's IP address. Keep the nameservers on Cloudflare.
2. Cloudflare DNS: `A` record `@` to that IP address and `CNAME` `www` to
   `{{WEBSITE_DOMAIN}}`, both *DNS only* (grey cloud) for now.
3. hPanel: upload the contents of `website/` to `public_html`, including the
   hidden `.htaccess` and `.well-known`. Install the free SSL certificate.
4. When https works: switch both records to *Proxied* and set SSL/TLS to
   *Full (strict)*. Never use *Flexible*. If the certificate fails to renew,
   go back to *DNS only* and reinstall it.
5. Cloudflare *Email Routing*: create `{{SECURITY_EMAIL}}` and forward it to your inbox.
6. Renew `website/.well-known/security.txt` (the `Expires` line) every year.
7. Check the headers at https://securityheaders.com after the first deploy.

## 7. Optional: get the theme into official OPNsense plugins

Community themes are accepted into https://github.com/opnsense/plugins. Once
`theme/os-theme-{{PRODUCT_SLUG}}` is merged there (as `misc/theme-{{PRODUCT_SLUG}}`), the
theme also updates from the OPNsense servers.
