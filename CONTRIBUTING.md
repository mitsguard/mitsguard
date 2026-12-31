<!-- Generated from branding/templates/CONTRIBUTING.md by branding/apply-brand.ps1. Edit the template. -->
# Help to improve MITSGuard

Bug reports, ideas, translations of the guide and code are all welcome.

- **Something is broken:** open a [bug report](https://github.com/mitsguard/mitsguard/issues/new/choose). Say what you did, what you expected and
  what happened, and add a screenshot. Never post passwords, keys or a backup file.
- **A question or an idea:** use [Discussions](https://github.com/mitsguard/mitsguard/discussions).
- **A security problem:** never in public. See [SECURITY.md](SECURITY.md).

## Changing the code

1. `plugin/`, `theme/`, `website/`, `docs/` and the main text files are generated. Change the file in
   `branding/templates/` and run `powershell -ExecutionPolicy Bypass -File branding\apply-brand.ps1`.
2. Build and start an image on your own PC: [docs/BUILDING.md](docs/BUILDING.md).
3. Say in the pull request what you changed and how you tested it.

Your work is published under the [BSD 2-Clause licence](LICENSE). Problems in OPNsense itself are best reported
to the [OPNsense project](https://github.com/opnsense), so that everybody gets the fix.
