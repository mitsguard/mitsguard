<#
.SYNOPSIS
  Regenerates every branded file from branding\brand.env.

.DESCRIPTION
  - Renders all files under branding\templates\ into the repository, replacing
    {{KEY}} tokens with values from brand.env (file paths may contain tokens too).
  - Draws the shield icon as PNG (16-512 px) in the brand colours.
  - Applies your own logo files from branding\custom\ if present.
  - Removes files it generated last time (listed in branding\.generated), so a
    renamed product leaves no stale files behind.

  Runs on Windows PowerShell 5.1 with no extra tools:
    powershell -ExecutionPolicy Bypass -File branding\apply-brand.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$BrandDir  = $PSScriptRoot
$RepoRoot  = Split-Path -Parent $BrandDir
$Templates = Join-Path $BrandDir 'templates'
$Custom    = Join-Path $BrandDir 'custom'
$Manifest  = Join-Path $BrandDir '.generated'
$Utf8      = New-Object System.Text.UTF8Encoding $false

# ---------------------------------------------------------------- settings
function Read-BrandEnv([string]$Path) {
    $h = [ordered]@{}
    foreach ($line in [IO.File]::ReadAllLines($Path, $Utf8)) {
        if ($line -match '^\s*([A-Z0-9_]+)="(.*)"\s*$') { $h[$Matches[1]] = $Matches[2] }
    }
    return $h
}

$Brand = Read-BrandEnv (Join-Path $BrandDir 'brand.env')

$required = 'PRODUCT_NAME','NAME_BOLD','NAME_LIGHT','PRODUCT_SLUG','TAGLINE','DEFAULT_HOSTNAME',
            'COMPANY_NAME','COMPANY_URL','COPYRIGHT_YEAR','WEBSITE_DOMAIN','GITHUB_REPO','SECURITY_EMAIL',
            'COLOR_DARK','COLOR_DARK_2','COLOR_PRIMARY','COLOR_PRIMARY_DARK','COLOR_PRIMARY_LIGHT','COLOR_ACCENT','COLOR_MIST'
$problems = @()
foreach ($k in $required) { if (-not $Brand.Contains($k) -or [string]::IsNullOrWhiteSpace($Brand[$k])) { $problems += "missing $k" } }
foreach ($k in @($Brand.Keys)) {
    if ($Brand[$k] -match '[<>&"`$\\]') { $problems += "$k contains a character that is not allowed (< > & "" `` $ \)" }
}
if ($Brand.PRODUCT_SLUG -notmatch '^[a-z][a-z0-9]{1,30}$') { $problems += 'PRODUCT_SLUG must be 2-31 lowercase letters/digits, starting with a letter' }
if ($Brand.DEFAULT_HOSTNAME -notmatch '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$') { $problems += 'DEFAULT_HOSTNAME is not a valid host name' }
if ($Brand.WEBSITE_DOMAIN -notmatch '^[a-z0-9.-]+\.[a-z]{2,}$') { $problems += 'WEBSITE_DOMAIN looks wrong (example: mitsguard.org)' }
if ($Brand.GITHUB_REPO -notmatch '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$') { $problems += 'GITHUB_REPO must look like owner/repo' }
if ($Brand.COMPANY_URL -notmatch '^https://') { $problems += 'COMPANY_URL must start with https://' }
foreach ($k in @($Brand.Keys | Where-Object { $_ -like 'COLOR_*' })) {
    if ($Brand[$k] -notmatch '^#[0-9A-Fa-f]{6}$') { $problems += "$k must be a colour like #1F5EFF" }
}
if ($problems) { throw ("brand.env has problems:`n  - " + ($problems -join "`n  - ")) }

# Derived values available to templates
$Brand['SITE_URL']   = "https://$($Brand.WEBSITE_DOMAIN)/"
$Brand['GITHUB_URL'] = "https://github.com/$($Brand.GITHUB_REPO)"

function Expand-Tokens([string]$Text, [string]$Where) {
    return [regex]::Replace($Text, '\{\{([A-Z0-9_]+)\}\}', {
        param($m)
        $key = $m.Groups[1].Value
        if (-not $Brand.Contains($key)) { throw "Unknown token {{$key}} in $Where" }
        return $Brand[$key]
    })
}

# ---------------------------------------------------- remove last outputs
if (Test-Path $Manifest) {
    foreach ($rel in [IO.File]::ReadAllLines($Manifest, $Utf8)) {
        if (-not $rel) { continue }
        $p = Join-Path $RepoRoot $rel
        if (Test-Path -LiteralPath $p -PathType Leaf) { Remove-Item -LiteralPath $p -Force }
    }
}
$generated = New-Object System.Collections.Generic.List[string]

function Write-Generated([string]$Rel, [string]$Text) {
    $out = Join-Path $RepoRoot $Rel
    New-Item -ItemType Directory -Force (Split-Path -Parent $out) | Out-Null
    [IO.File]::WriteAllText($out, $Text, $Utf8)
    $generated.Add($Rel.Replace('\', '/'))
}
function Copy-Generated([string]$Source, [string]$Rel) {
    $out = Join-Path $RepoRoot $Rel
    New-Item -ItemType Directory -Force (Split-Path -Parent $out) | Out-Null
    Copy-Item -LiteralPath $Source -Destination $out -Force
    if (-not $generated.Contains($Rel.Replace('\', '/'))) { $generated.Add($Rel.Replace('\', '/')) }
}

# ------------------------------------------------------- render templates
$count = 0
foreach ($f in Get-ChildItem -LiteralPath $Templates -Recurse -File) {
    $relTemplate = $f.FullName.Substring($Templates.Length + 1)
    $rel = Expand-Tokens $relTemplate $relTemplate
    $text = [IO.File]::ReadAllText($f.FullName, $Utf8)
    Write-Generated $rel (Expand-Tokens $text $relTemplate)
    $count++
}

# ---------------------------------------------------------- PNG icons
$slug     = $Brand.PRODUCT_SLUG
$themeImg = "theme\os-theme-$slug\src\opnsense\www\themes\$slug\build\images"

function New-ShieldBitmap([int]$Size) {
    $s   = $Size / 64.0
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g   = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode   = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $P = { param($x, $y) New-Object System.Drawing.PointF ([float]($x * $s)), ([float]($y * $s)) }

    $shield = New-Object System.Drawing.Drawing2D.GraphicsPath
    $shield.AddLine((& $P 32 3), (& $P 57 11.5))
    $shield.AddLine((& $P 57 11.5), (& $P 57 30))
    $shield.AddBezier((& $P 57 30), (& $P 57 46.5), (& $P 46.5 56.5), (& $P 32 61))
    $shield.AddBezier((& $P 32 61), (& $P 17.5 56.5), (& $P 7 46.5), (& $P 7 30))
    $shield.AddLine((& $P 7 30), (& $P 7 11.5))
    $shield.CloseFigure()

    $accent  = [System.Drawing.ColorTranslator]::FromHtml($Brand.COLOR_ACCENT)
    $primary = [System.Drawing.ColorTranslator]::FromHtml($Brand.COLOR_PRIMARY)
    $dark    = [System.Drawing.ColorTranslator]::FromHtml($Brand.COLOR_DARK)
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush (& $P 0 0), (& $P 64 64), $accent, $primary

    $g.FillPath((New-Object System.Drawing.SolidBrush $dark), $shield)
    $edge = New-Object System.Drawing.Pen $grad, ([float](3.5 * $s))
    $edge.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $g.DrawPath($edge, $shield)

    $m = New-Object System.Drawing.Pen $grad, ([float](5.5 * $s))
    $m.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $m.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $m.EndCap   = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawLines($m, [System.Drawing.PointF[]]@((& $P 20 44), (& $P 20 21), (& $P 32 33), (& $P 44 21), (& $P 44 44)))

    $r = 3.4 * $s
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $accent), [float](32 * $s - $r), [float](44 * $s - $r), [float](2 * $r), [float](2 * $r))
    $g.Dispose()
    return $bmp
}

function Resize-Bitmap([System.Drawing.Image]$Src, [int]$Size) {
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.DrawImage($Src, 0, 0, $Size, $Size)
    $g.Dispose()
    return $bmp
}

$customPng = Join-Path $Custom 'icon-512.png'
$customSrc = $null
if (Test-Path $customPng) { $customSrc = [System.Drawing.Image]::FromFile($customPng) }
$tmpPng = Join-Path ([IO.Path]::GetTempPath()) "brand-$([guid]::NewGuid()).png"
foreach ($size in 16, 32, 48, 64, 180, 192, 512) {
    if ($customSrc) { $bmp = Resize-Bitmap $customSrc $size } else { $bmp = New-ShieldBitmap $size }
    $bmp.Save($tmpPng, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    Copy-Generated $tmpPng "branding\png\icon-$size.png"
    switch ($size) {
        32  { Copy-Generated $tmpPng "$themeImg\favicon.png"; Copy-Generated $tmpPng 'website\assets\favicon-32.png' }
        180 { Copy-Generated $tmpPng 'website\assets\apple-touch-icon.png' }
        512 { Copy-Generated $tmpPng 'website\assets\icon-512.png' }
    }
}
Remove-Item $tmpPng -Force -ErrorAction SilentlyContinue
if ($customSrc) { $customSrc.Dispose() }

# ------------------------------------------- logos to website + custom
$logoMap = @{
    'icon.svg'       = @('branding\logo\icon.svg', 'website\assets\icon.svg', "$themeImg\icon-logo.svg")
    'logo.svg'       = @('branding\logo\logo.svg', 'website\assets\logo.svg')
    'logo-white.svg' = @('branding\logo\logo-white.svg', 'website\assets\logo-white.svg', "$themeImg\default-logo.svg")
}
foreach ($name in $logoMap.Keys) {
    $customFile = Join-Path $Custom $name
    $source = if (Test-Path $customFile) { $customFile } else { Join-Path $RepoRoot "branding\logo\$name" }
    foreach ($target in $logoMap[$name]) {
        if ((Resolve-Path -LiteralPath $source).Path -ne (Join-Path $RepoRoot $target)) { Copy-Generated $source $target }
    }
}

# ------------------------------- website: new address for changed files
# Cloudflare and browsers keep files for a week. A ?v= with the file's hash makes them fetch a changed file at once.
$indexPath = Join-Path $RepoRoot 'website\index.html'
$html = [IO.File]::ReadAllText($indexPath, $Utf8)
foreach ($asset in 'site.css', 'release.js', 'dashboard.png') {
    $v = (Get-FileHash -LiteralPath (Join-Path $RepoRoot "website\assets\$asset") -Algorithm SHA256).Hash.Substring(0, 8).ToLower()
    $html = $html.Replace("""assets/$asset""", """assets/${asset}?v=$v""")
}
[IO.File]::WriteAllText($indexPath, $html, $Utf8)

# ------------------------------------------------------------- finish
[IO.File]::WriteAllLines($Manifest, ($generated | Sort-Object -Unique), $Utf8)

# Remove directories left empty by a rename
foreach ($top in 'theme', 'plugin', 'website', 'docs', 'branding\logo', 'branding\png') {
    $dir = Join-Path $RepoRoot $top
    if (Test-Path $dir) {
        Get-ChildItem $dir -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending |
            Where-Object { -not (Get-ChildItem $_.FullName -Force) } | Remove-Item -Force
    }
}

Write-Output ("Brand applied: {0} by {1} ({2})" -f $Brand.PRODUCT_NAME, $Brand.COMPANY_NAME, $Brand.WEBSITE_DOMAIN)
Write-Output ("  {0} templates rendered, {1} files written. List: branding\.generated" -f $count, $generated.Count)
