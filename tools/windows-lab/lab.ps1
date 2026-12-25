<#
.SYNOPSIS
  Build and test the firewall images on Windows: no GitHub, no admin rights.

.DESCRIPTION
  Runs a FreeBSD build VM in QEMU (portable, software emulation) and uses the
  same build/remaster.sh as the GitHub pipeline.

    setup  Download portable QEMU + 7-Zip, the FreeBSD build VM image (checksum
           verified), create a lab SSH key and the cloud-init seed disk.
    build  Copy this repository into the build VM, build the images listed in
           -Images, copy them back and convert the VM image to qcow2/vhdx/vmdk/ova.
    sources  Collect the source code of every shipped package (GPL compliance)
           into <lab>\out\sources, using the package list of the last build.
    test   Boot the built VM image with a LAN and a WAN adapter. The web GUI is
           forwarded to https://127.0.0.1:8443 ; console output goes to test-serial.log.
    stop   Stop the build and test VMs started by this script.
    ssh    Run a command in the build VM (-Command), or open a shell.

  Needs: Windows 10/11, PowerShell 5.1, Python 3 (for the seed disk), ~60 GB free.
  Software emulation is slow: a VM-image build takes roughly 30-60 minutes.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 setup
  powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 build
  powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 build -Images "nano vga serial dvd"
  powershell -ExecutionPolicy Bypass -File tools\windows-lab\lab.ps1 test
  $env:MG_LAB='D:\lab-iso'; lab.ps1 build -Images dvd -Port 2223   # a second lab in parallel
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)][ValidateSet('setup', 'build', 'sources', 'test', 'stop', 'ssh')][string]$Action,
    [string]$Images = 'nano',
    [string]$LabDir = $(if ($env:MG_LAB) { $env:MG_LAB } else { Join-Path (Split-Path (Split-Path (Split-Path $PSScriptRoot))) 'mitsguard-lab' }),
    [int]$Cpus = [Math]::Max(2, [Math]::Min(16, [int]([Environment]::ProcessorCount / 2))),
    [int]$MemoryGB = 8,
    [switch]$Gui,
    [int]$Port = 2222,
    [string]$Command
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path (Split-Path $PSScriptRoot)
$Utf8 = New-Object System.Text.UTF8Encoding $false

function Read-EnvFile([string]$Path) {
    $h = @{}
    foreach ($l in [IO.File]::ReadAllLines($Path)) { if ($l -match '^\s*([A-Z0-9_]+)="(.*)"') { $h[$Matches[1]] = $Matches[2] } }
    return $h
}
$Cfg   = Read-EnvFile (Join-Path $RepoRoot 'build\config.env')
$Brand = Read-EnvFile (Join-Path $RepoRoot 'branding\brand.env')
$Name  = "$($Brand.PRODUCT_NAME)-$($Cfg.MG_VERSION)"

$Tools   = Join-Path $LabDir 'tools'
$Dl      = Join-Path $LabDir 'dl'
$VmDir   = Join-Path $LabDir 'vm'
$OutDir  = Join-Path $LabDir 'out'
$SevenZ  = Join-Path $Tools '7zip\Files\7-Zip\7z.exe'
$Qemu    = Join-Path $Tools 'qemu\qemu-system-x86_64.exe'
$QemuImg = Join-Path $Tools 'qemu\qemu-img.exe'
$Key     = Join-Path $env:USERPROFILE '.ssh\mitsguard_lab'
$SshOpts = @('-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=NUL', '-o', 'LogLevel=ERROR', '-o', 'BatchMode=yes', '-o', 'ServerAliveInterval=30')
$BuildPort = $Port   # change with -Port to run several build labs side by side

function Say([string]$m) { Write-Host "==> $m" -ForegroundColor Cyan }

# Windows PowerShell 5.1 turns redirected stderr of a native program into a terminating
# error under 'Stop': a refused connection would end the wait loop instead of retrying.
function ssh { $ErrorActionPreference = 'Continue'; & ssh.exe @args }
function Get-File([string]$Url, [string]$Dest) {
    if (Test-Path $Dest) { return }
    Say "download $Url"
    curl.exe -fsSL --retry 3 -o "$Dest.part" $Url
    if ($LASTEXITCODE -ne 0) { throw "download failed: $Url" }
    Move-Item -Force "$Dest.part" $Dest
}

# ------------------------------------------------------------------ VM helpers
function Test-Pid([string]$PidFile) {
    if (-not (Test-Path $PidFile)) { return $false }
    $p = Get-Process -Id ([int](Get-Content $PidFile)) -ErrorAction SilentlyContinue
    return [bool]($p -and $p.ProcessName -like 'qemu-system*')
}

function Invoke-Vm([string]$Script, [int]$Port = $BuildPort) {
    $tmp = Join-Path $env:TEMP ("labcmd-" + [guid]::NewGuid() + '.sh')
    [IO.File]::WriteAllText($tmp, ($Script -replace "`r", '') + "`n", $Utf8)
    scp -q -i $Key -P $Port @SshOpts $tmp root@127.0.0.1:/tmp/labcmd.sh
    Remove-Item $tmp
    if ($LASTEXITCODE -ne 0) { throw 'cannot reach the build VM over SSH' }
    ssh -i $Key -p $Port @SshOpts root@127.0.0.1 'sh /tmp/labcmd.sh'
    return $LASTEXITCODE
}

function Start-BuildVm {
    $pidFile = Join-Path $VmDir 'build.pid'
    if (-not (Test-Pid $pidFile)) {
        if (-not (Test-Path (Join-Path $VmDir 'build.qcow2'))) { throw "run 'lab.ps1 setup' first" }
        Say "starting the FreeBSD build VM ($Cpus CPUs, $MemoryGB GB)"
        $a = @('-machine', 'q35', '-accel', 'tcg,thread=multi,tb-size=1024', '-cpu', 'max', '-smp', "$Cpus", '-m', "$($MemoryGB)G",
               '-drive', "file=$VmDir\build.qcow2,if=virtio,cache=writeback,discard=unmap",
               '-drive', "file=$VmDir\seed-build.iso,media=cdrom",
               '-netdev', "user,id=n0,hostfwd=tcp:127.0.0.1:$BuildPort-:22", '-device', 'virtio-net-pci,netdev=n0',
               '-display', 'none', '-serial', "file:$VmDir\build-serial.log", '-monitor', 'none')
        $p = Start-Process -FilePath $Qemu -ArgumentList $a -WindowStyle Hidden -PassThru
        Set-Content -Path $pidFile -Value $p.Id -Encoding Ascii
    }
    Say 'waiting for SSH (the very first boot installs FreeBSD updates and takes a while)'
    $deadline = (Get-Date).AddMinutes(45)
    while ((Get-Date) -lt $deadline) {
        ssh -i $Key -p $BuildPort @SshOpts -o ConnectTimeout=8 root@127.0.0.1 'true' 2>$null
        if ($LASTEXITCODE -eq 0) { Say 'build VM is ready'; return }
        Start-Sleep 15
    }
    throw "build VM did not answer on SSH; see $VmDir\build-serial.log"
}

# ----------------------------------------------------------------------- setup
function Invoke-Setup {
    New-Item -ItemType Directory -Force $Tools, $Dl, $VmDir, $OutDir | Out-Null

    if (-not (Test-Path $SevenZ)) {
        $msi = Join-Path $Tools '7z.msi'
        Get-File 'https://www.7-zip.org/a/7z2301-x64.msi' $msi
        Say 'unpacking 7-Zip (no installation)'
        Start-Process msiexec.exe -ArgumentList '/a', "`"$msi`"", '/qn', "TARGETDIR=`"$Tools\7zip`"" -Wait
    }

    if (-not (Test-Path $Qemu)) {
        $index = curl.exe -fsSL https://qemu.weilnetz.de/w64/
        $setup = ([regex]::Matches($index, 'qemu-w64-setup-\d+\.exe') | ForEach-Object { $_.Value } | Sort-Object -Unique | Select-Object -Last 1)
        if (-not $setup) { throw 'could not find the QEMU for Windows installer' }
        $exe = Join-Path $Tools $setup
        Get-File "https://qemu.weilnetz.de/w64/$setup" $exe
        Say 'unpacking QEMU (no installation)'
        & $SevenZ x $exe "-o$Tools\qemu" -y | Out-Null
    }

    $fbVer = $Cfg.FREEBSD_VERSION
    $fbBase = "https://download.freebsd.org/releases/VM-IMAGES/$fbVer-RELEASE/amd64/Latest"
    $fbFile = "FreeBSD-$fbVer-RELEASE-amd64-BASIC-CLOUDINIT-ufs.qcow2.xz"
    if (-not (Test-Path (Join-Path $VmDir 'build.qcow2'))) {
        Get-File "$fbBase/CHECKSUM.SHA256" (Join-Path $Dl "FreeBSD-$fbVer-CHECKSUM.SHA256")
        Get-File "$fbBase/$fbFile" (Join-Path $Dl $fbFile)
        $want = ((Select-String -Path (Join-Path $Dl "FreeBSD-$fbVer-CHECKSUM.SHA256") -SimpleMatch "($fbFile)").Line -split '= ')[-1].Trim()
        $have = (Get-FileHash (Join-Path $Dl $fbFile) -Algorithm SHA256).Hash.ToLower()
        if ($want -ne $have) { throw "checksum mismatch for $fbFile" }
        Say "FreeBSD $fbVer image verified"
        & $SevenZ e (Join-Path $Dl $fbFile) "-o$VmDir" -y | Out-Null
        Move-Item -Force (Join-Path $VmDir ($fbFile -replace '\.xz$', '')) (Join-Path $VmDir 'build.qcow2')
        & $QemuImg resize (Join-Path $VmDir 'build.qcow2') 100G | Out-Null
    }

    if (-not (Test-Path $Key)) {
        New-Item -ItemType Directory -Force (Split-Path $Key) | Out-Null
        ssh-keygen -q -t ed25519 -N '""' -C mitsguard-lab -f $Key
    }

    if (-not (Test-Path (Join-Path $VmDir 'seed-build.iso'))) {
        python -m pip install --user --quiet pycdlib
        python (Join-Path $PSScriptRoot 'make_seed.py') "$Key.pub" (Join-Path $VmDir 'seed-build.iso') mgbuild
    }
    Say "lab ready in $LabDir"
}

# --------------------------------------------------------------------- sources
function Invoke-Sources {
    Start-BuildVm
    Say 'copying the repository into the build VM'
    $tar = Join-Path $env:TEMP "mg-src-$BuildPort.tar"
    tar.exe -cf $tar -C $RepoRoot --exclude=work --exclude=out --exclude=dist --exclude=.git .
    scp -q -i $Key -P $BuildPort @SshOpts $tar root@127.0.0.1:/build/src.tar
    Remove-Item $tar
    # Uses the package list of the last build, or reads it from the last built image.
    $null = Invoke-Vm @'
set -e
rm -rf /build/src; mkdir -p /build/src; cd /build/src; tar -xf ../src.tar
in=/build/out/packages.tsv
[ -s "$in" ] || in=$(ls /build/out/*.img /build/out/*.iso 2>/dev/null | head -1)
if [ -z "$in" ]; then echo 'ERROR: no packages.tsv or image in /build/out: run build first' > /build/sources.log; exit 0; fi
WORK=/build/work OUT=/build/srcout nohup sh build/collect-sources.sh "$in" > /build/sources.log 2>&1 &
'@
    Say 'collecting the source code (follow /build/sources.log)'
    $shown = 0
    do {
        Start-Sleep 20
        $log = ssh -i $Key -p $BuildPort @SshOpts root@127.0.0.1 'cat /build/sources.log; pgrep -f build/collect-sources.sh >/dev/null && echo __RUNNING__' 2>$null
        $lines = @($log | Where-Object { $_ -ne '__RUNNING__' })
        if ($lines.Count -gt $shown) { $lines[$shown..($lines.Count - 1)] | ForEach-Object { Write-Host $_ }; $shown = $lines.Count }
    } while ($log -contains '__RUNNING__')
    if (-not ($lines | Where-Object { $_ -like '==> done*' })) { throw 'collecting the sources failed; see the log above' }
    # One archive, as in a release: some upstream file names (e.g. with '?') are not valid on Windows.
    Say 'packing the sources'
    $null = Invoke-Vm "set -e; cd /build/srcout; tar -cf /build/srcout/$Name-sources.tar sources"
    New-Item -ItemType Directory -Force $OutDir | Out-Null
    Say "copying the sources to $OutDir"
    scp -q -i $Key -P $BuildPort @SshOpts "root@127.0.0.1:/build/srcout/$Name-sources.tar" $OutDir
    foreach ($f in 'SOURCES.txt', 'LICENSES.txt') {
        scp -q -i $Key -P $BuildPort @SshOpts "root@127.0.0.1:/build/srcout/sources/$f" (Join-Path $OutDir "$Name-$f")
    }
    $null = Invoke-Vm "rm -f /build/srcout/$Name-sources.tar"
    Get-Content (Join-Path $OutDir "$Name-SOURCES.txt") | Select-Object -First 12
}

# ----------------------------------------------------------------------- build
function Invoke-Build {
    Start-BuildVm
    Say 'copying the repository into the build VM'
    $tar = Join-Path $env:TEMP "mg-src-$BuildPort.tar"   # one per lab: parallel labs must not share it
    tar.exe -cf $tar -C $RepoRoot --exclude=work --exclude=out --exclude=dist --exclude=.git .
    scp -q -i $Key -P $BuildPort @SshOpts $tar root@127.0.0.1:/build/src.tar
    Remove-Item $tar
    $null = Invoke-Vm @"
set -e
mkdir -p /build/work/dl /build/out
rm -rf /build/src /build/out/*; mkdir -p /build/src; cd /build/src; tar -xf ../src.tar
printf 'MG_IMAGES="$Images"\nMG_COMPRESS=0\n' > build/local.env
rm -f /build/remaster.log
WORK=/build/work OUT=/build/out nohup sh build/remaster.sh > /build/remaster.log 2>&1 &
"@
    Say "building: $Images (follow /build/remaster.log)"
    $shown = 0
    do {
        Start-Sleep 20
        $log = ssh -i $Key -p $BuildPort @SshOpts root@127.0.0.1 'cat /build/remaster.log; pgrep -f build/remaster.sh >/dev/null && echo __RUNNING__' 2>$null
        $lines = @($log | Where-Object { $_ -ne '__RUNNING__' })
        if ($lines.Count -gt $shown) { $lines[$shown..($lines.Count - 1)] | ForEach-Object { Write-Host $_ }; $shown = $lines.Count }
    } while ($log -contains '__RUNNING__')
    if (-not ($lines | Where-Object { $_ -like '==> done*' })) { throw 'the build failed; see the log above' }

    Say 'copying images back'
    New-Item -ItemType Directory -Force $OutDir | Out-Null
    scp -q -i $Key -P $BuildPort @SshOpts 'root@127.0.0.1:/build/out/*' $OutDir
    $raw = Join-Path $OutDir "$Name-vm.img"
    if (Test-Path $raw) {
        Say 'converting the VM image'
        $sized = Join-Path $OutDir 'disk.raw'
        Move-Item -Force $raw $sized
        & $QemuImg resize -f raw $sized $Cfg.VM_DISK_SIZE | Out-Null
        & $QemuImg convert -f raw -O qcow2 -c $sized (Join-Path $OutDir "$Name.qcow2")
        & $QemuImg convert -f raw -O vhdx -o subformat=dynamic $sized (Join-Path $OutDir "$Name.vhdx")
        & $QemuImg convert -f raw -O vpc -o subformat=dynamic,force_size=on $sized (Join-Path $OutDir "$Name.vhd")
        & $QemuImg convert -f raw -O vmdk -o subformat=streamOptimized,adapter_type=lsilogic $sized (Join-Path $OutDir "$Name-disk1.vmdk")
        $capacity = (Get-Item $sized).Length
        $vmdk = Get-Item (Join-Path $OutDir "$Name-disk1.vmdk")
        $ovf = [IO.File]::ReadAllText((Join-Path $RepoRoot 'build\appliance.ovf.in'), $Utf8)
        $map = @{ NAME = $Name; PRODUCT = $Brand.PRODUCT_NAME; VENDOR = $Brand.COMPANY_NAME; SITE_URL = "https://$($Brand.WEBSITE_DOMAIN)/";
                  COMPANY_URL = $Brand.COMPANY_URL; VERSION = $Cfg.MG_VERSION; VMDK = $vmdk.Name; VMDK_SIZE = $vmdk.Length; CAPACITY = $capacity }
        foreach ($k in $map.Keys) { $ovf = $ovf.Replace("@$k@", [string]$map[$k]) }
        [IO.File]::WriteAllText((Join-Path $OutDir "$Name.ovf"), $ovf, $Utf8)
        $mf = "SHA256($Name.ovf)= " + (Get-FileHash (Join-Path $OutDir "$Name.ovf")).Hash.ToLower() + "`n" +
              "SHA256($($vmdk.Name))= " + (Get-FileHash $vmdk.FullName).Hash.ToLower() + "`n"
        [IO.File]::WriteAllText((Join-Path $OutDir "$Name.mf"), $mf, $Utf8)
        tar.exe --format=ustar -cf (Join-Path $OutDir "$Name.ova") -C $OutDir "$Name.ovf" "$Name.mf" $vmdk.Name
        Remove-Item $sized, (Join-Path $OutDir "$Name.ovf"), (Join-Path $OutDir "$Name.mf")
    }
    Get-ChildItem $OutDir -File | ForEach-Object { '{0,-40} {1,8:N0} MB' -f $_.Name, ($_.Length / 1MB) }
    Say "images are in $OutDir"
}

# ------------------------------------------------------------------------ test
function Invoke-Test {
    $base = Join-Path $OutDir "$Name.qcow2"
    if (-not (Test-Path $base)) { throw "no $Name.qcow2 yet: run 'lab.ps1 build' first" }
    $pidFile = Join-Path $VmDir 'test.pid'
    if (Test-Pid $pidFile) { Say 'test VM already running'; return }
    $disk = Join-Path $VmDir 'test.qcow2'
    Remove-Item $disk -ErrorAction SilentlyContinue
    & $QemuImg create -q -f qcow2 -b $base -F qcow2 $disk
    $serial = Join-Path $VmDir 'test-serial.log'
    Remove-Item $serial -ErrorAction SilentlyContinue
    # First adapter = LAN (192.168.1.1), second = WAN (DHCP from QEMU).
    $a = @('-machine', 'q35', '-accel', 'tcg,thread=multi,tb-size=1024', '-cpu', 'max', '-smp', '4', '-m', '4G',
           '-drive', "file=$disk,if=virtio,cache=writeback",
           '-netdev', 'user,id=lan,net=192.168.1.0/24,host=192.168.1.2,dhcpstart=192.168.1.200,hostfwd=tcp:127.0.0.1:8443-192.168.1.1:443',
           '-device', 'virtio-net-pci,netdev=lan',
           '-netdev', 'user,id=wan', '-device', 'virtio-net-pci,netdev=wan',
           '-serial', "file:$serial", '-monitor', 'none')
    if (-not $Gui) { $a += @('-display', 'none') }
    $p = Start-Process -FilePath $Qemu -ArgumentList $a -WindowStyle Hidden -PassThru
    Set-Content -Path $pidFile -Value $p.Id -Encoding Ascii
    Say 'test VM started (LAN first, WAN second)'
    Write-Host "   Console log : $serial  (first boot prints the unique root password)"
    Write-Host '   Web GUI     : https://127.0.0.1:8443  (allow a few minutes for boot; accept the self-signed certificate)'
}

function Invoke-Stop {
    foreach ($n in 'test', 'build') {
        $pidFile = Join-Path $VmDir "$n.pid"
        if (Test-Pid $pidFile) {
            if ($n -eq 'build') { $null = Invoke-Vm 'shutdown -p now' 2>$null; Start-Sleep 20 }
            if (Test-Pid $pidFile) { Stop-Process -Id ([int](Get-Content $pidFile)) -Force }
            Say "$n VM stopped"
        }
        Remove-Item $pidFile -ErrorAction SilentlyContinue
    }
}

switch ($Action) {
    'setup' { Invoke-Setup }
    'build' { Invoke-Build }
    'sources' { Invoke-Sources }
    'test'  { Invoke-Test }
    'stop'  { Invoke-Stop }
    'ssh'   {
        if ($Command) { exit (Invoke-Vm $Command) }
        ssh -i $Key -p $BuildPort -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL root@127.0.0.1
    }
}
