<!-- Generated from branding/templates/branding/BRAND.md by branding/apply-brand.ps1. Edit the template. -->
# {{PRODUCT_NAME}} brand guide

**Name:** {{PRODUCT_NAME}}, written with the wordmark parts **{{NAME_BOLD}}** (bold) +
**{{NAME_LIGHT}}** (primary colour). Lowercase `{{PRODUCT_SLUG}}` only in URLs,
file names and code.

**Short description:** {{TAGLINE}}.
**Maker line:** by {{COMPANY_NAME}}.
**Website:** {{SITE_URL}}

## How to change the branding

Everything below comes from one file: **`branding/brand.env`**.

1. Edit `branding/brand.env`: product name, wordmark parts, slug, tagline, company,
   domain, GitHub repository, security e-mail and the seven brand colours.
2. Run:
   ```
   powershell -ExecutionPolicy Bypass -File branding\apply-brand.ps1
   ```
3. The script checks your values, then regenerates the logos, PNG icons, the firewall
   theme, the edition plugin's names, the website, the README and docs. Files from
   an old name are removed automatically (`branding/.generated` lists them).

**Your own logo:** put any of these into `branding/custom/` and run the script again.
Custom files always win:

| File | Used for |
|---|---|
| `icon.svg` | Square icon: favicon, firewall menu, overview page |
| `logo.svg` | Logo on light backgrounds (website header, README) |
| `logo-white.svg` | Logo on dark backgrounds (firewall top bar) |
| `icon-512.png` | Source for all PNG icons (512 x 512, transparent background) |

To change wording, edit the files under `branding/templates/`, never the generated
copies. Templates use the brand.env key names in double curly braces as placeholders
(for example PRODUCT_NAME or COLOR_PRIMARY).

## Logo files

| File | Use |
|---|---|
| `logo/logo.svg` | Main logo on white or light backgrounds |
| `logo/logo-white.svg` | On dark backgrounds |
| `logo/icon.svg` | App icon, favicon, social avatar |
| `png/icon-*.png` | Raster icons, 16 to 512 px |

The mark is a shield whose "M" forms a gate, with a lock point beneath it.

- Keep clear space around the logo equal to the height of the "M" in the icon.
- Minimum size: icon 16 px, full logo 120 px wide.
- Don't stretch, recolour, rotate or add effects.
- The wordmark uses Space Grotesk. Before printing, convert text to paths
  (Inkscape: *Path > Object to Path*).

## Colours

| Role | Hex |
|---|---|
| Dark (text, navigation) | `{{COLOR_DARK}}` |
| Dark 2 (side menu, panels) | `{{COLOR_DARK_2}}` |
| Primary (buttons, links, hero) | `{{COLOR_PRIMARY}}` |
| Primary, pressed | `{{COLOR_PRIMARY_DARK}}` |
| Primary on dark | `{{COLOR_PRIMARY_LIGHT}}` |
| Accent (status OK, focus) | `{{COLOR_ACCENT}}` |
| Light background | `{{COLOR_MIST}}` |

Use the accent sparingly. Status colours: OK = accent, warning `#FFB020`, danger `#FF4D5E`.

## Typography

| Role | Font | Fallback |
|---|---|---|
| Headings, wordmark | Space Grotesk 500 to 700 | Segoe UI, system-ui |
| Body, UI | Inter 400 to 600 | Segoe UI, system-ui |
| Code | JetBrains Mono | Consolas, monospace |

All free (SIL Open Font License) on Google Fonts.

## Voice

Plain, confident, helpful. Say what something does for the user. Never overclaim:
no "unhackable", no invented numbers or reviews. Credit OPNsense and FreeBSD wherever
the product is described in depth.
