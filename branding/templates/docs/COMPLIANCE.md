<!-- Generated from branding/templates/docs/COMPLIANCE.md by branding/apply-brand.ps1. Edit the template. -->
# Legal compliance checklist (maintainers)

This is a practical checklist, not legal advice. Have a lawyer review trademark
and licence questions before the first public release and when anything here
changes.

## Every release

- [ ] **Source code.** `build/collect-sources.sh` ran (CI does it; locally:
      `lab.ps1 sources`). `SOURCES.txt` says *Every package's source was
      collected*, or each missing package was fetched by hand and added.
- [ ] **Publish the source** with the images: `<release>-sources.tar.*`,
      `<release>-SOURCES.txt`, `<release>-LICENSES.txt`, `packages.tsv`.
      Keep a copy for at least **3 years** (the written offer in NOTICE.md).
- [ ] **Licence review.** Read the *Needs review* list in `LICENSES.txt`.
      Allowed: OSI open-source licences, plus the Intel/AMD microcode licences
      (redistribution in unmodified form). Anything else, such as SSPL, RSAL,
      BUSL, "non-commercial" or an EULA, must be removed before release.
- [ ] **NOTICE.md** lists every major component that was added.
- [ ] **PRIVACY.md** lists every service that is contacted by default.

## Once, before going public

- [ ] **Deciso B.V. (OPNsense).** Tell them about the project and ask whether
      they are fine with {{PRODUCT_NAME}} images using the official OPNsense update
      mirrors, and with the wording "based on OPNsense". Keep their answer.
- [ ] **Trademark search** for "{{PRODUCT_NAME}}" in your home country and main markets
      (e.g. WIPO Global Brand Database, USPTO, EUIPO). Consider registering it.
- [ ] **Other people's trademarks.** Never use the OPNsense, pfSense, FortiGate,
      Sophos or other logos. Name other products only in factual comparisons.
      Never call {{PRODUCT_NAME}} "OPNsense" or "pfSense".
- [ ] **No pfSense code or packages.** pfSense is Netgate's product: do not copy
      its code, packages, artwork or user interface.
- [ ] **Export controls and sanctions.** {{PRODUCT_NAME}} contains encryption. Publicly
      available open-source encryption is generally permitted, but check your own
      country's export rules, and do not knowingly supply sanctioned countries or
      parties. GitHub and Cloudflare restrict access from some regions by themselves.
- [ ] **Liability.** Releases carry the BSD licence's "as is" disclaimer; do not
      promise more on the website or in support offers.

## Adding a plugin or package

1. Check the licence of the plugin **and** of everything it pulls in
   (`packages.tsv` after a build).
2. GPL, LGPL or AGPL: fine, `collect-sources.sh` covers it automatically.
3. Not open source: do not add it (the microcode is the only exception).
4. Does it contact an outside service when switched on? Add it to PRIVACY.md.
