# SPDX-License-Identifier: MIT
# Based on xiongnemo/hakios-alioth 624d7d2 and 9fa7025 devices/redmi-k40/kit/package/start.ps1.
param(
    [switch]$Check, [switch]$Storage, [switch]$Bluetooth, [switch]$InstallIPA, [switch]$LiveIPA, [switch]$NoJB,
    [switch]$Dsu, [switch]$Persist, [switch]$Archive, [switch]$UpdateDsu,
    [switch]$Apply, [switch]$DryRun, [string]$Serial = $env:ANDROID_SERIAL
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'apps-push.ps1')

$kitApps = $null
$kitSettings = @()
if (!$Check -and !$UpdateDsu -and !$Storage) {
    $kitApps = New-AppsPush -Root $PSScriptRoot
    $kitSettings = Read-KitSettings $PSScriptRoot
    if ($kitSettings.Count) { Write-Host ("Settings (settings.txt): " + (Hide-KitBootSecrets ($kitSettings -join ' '))) }
    $kitIdentity = Read-OrCreate-KitIdentity -Root $PSScriptRoot -NoCreate:$DryRun
    if ($kitIdentity) {
        $kitSettings = @($kitSettings) + @($kitIdentity)
        $hasDtSerial = @($kitSettings | Where-Object { ($_ -split '=', 2)[0] -ceq 'dt_serial' }).Count -gt 0
        if (!$hasDtSerial -and $kitIdentity -match '^munch_id=([^:]+):([0-9a-fA-F]{40})$') {
            $derivedSerial = Get-KitDerivedSerial -DeviceId $Matches[1] -HardwareHex $Matches[2]
            $kitSettings = @($kitSettings) + @(('dt_serial' + '=' + $derivedSerial))
        }
    }
    if (!$DryRun) {
        # This boot's session token, for fetch-phone-log.ps1 (alioth 6753306); the next start replaces it.
        Set-Content -LiteralPath (Join-Path $PSScriptRoot 'session-token.txt') -Value $kitApps.Token -Encoding ascii
    }
}
$name = if ($NoJB) { 'run-payload-nojb.bin' } else { 'run-payload.bin' }
$source = Join-Path $PSScriptRoot $name

if (!$Dsu -and !$Persist -and !$UpdateDsu -and !$Archive) {
    if ($DryRun) {
        Write-Host 'PLAN: boot the existing RAM loader, upload system.apfs and run the kernel in RAM.'
        if ($kitApps -and (Test-Path -LiteralPath $source -PathType Leaf)) {
            $preview = Update-KitPayload -Bytes ([IO.File]::ReadAllBytes($source)) -AppsToken $kitApps.Token -BootSettings $kitSettings
            Write-Host ('  [dry run] ' + (Hide-KitBootSecrets $preview.CommandLine))
        }
        exit 0
    }
    & (Join-Path $PSScriptRoot 'boot-ios-ram.ps1') -Check:$Check -Storage:$Storage -Bluetooth:$Bluetooth `
        -InstallIPA:$InstallIPA -LiveIPA:$LiveIPA -NoJB:$NoJB
    exit $LASTEXITCODE
}

. (Join-Path $PSScriptRoot 'dsu-common.ps1')

$temp = $null
$target = ''
$started = $false
try {
    if ($Storage -or $Bluetooth -or $InstallIPA -or $LiveIPA -or
        ($Archive -and !$Persist) -or ($UpdateDsu -and ($Persist -or $Dsu)) -or ($Dsu -and $Persist)) {
        throw 'Choose one DSU mode.'
    }
    if ($DryRun -or $Check -or (($Persist -or $UpdateDsu) -and !$Apply)) {
        Write-Host 'PLAN: check the disabled DSU in Android, boot the Munch loader into RAM, and bind the active Android DSU map.'
        if ($UpdateDsu) {
            Write-Host 'PLAN: stage and verify system.apfs in RAM, then list all system_gsi write ranges before confirming UPDATE.'
        } elseif ($Persist) {
            $mode = if ($Archive) { 'archive slots at offsets 8 GiB and 10 GiB' } else { 'HFS+ from offset 1 MiB' }
            Write-Host "PLAN: load and verify system_gsi, then list userdata_gsi claim marker and $mode before confirming KEEP."
        } else {
            Write-Host 'PLAN: load and verify system_gsi into RAM, and automatically keep /private/var on userdata_gsi when a DSU data area is installed (otherwise RAM-backed).'
            if ($DryRun -and $kitApps -and (Test-Path -LiteralPath $source -PathType Leaf)) {
                $preview = Update-KitPayload -Bytes ([IO.File]::ReadAllBytes($source)) -Dsu -AppsToken $kitApps.Token -BootSettings $kitSettings
                Write-Host ('  [dry run] ' + (Hide-KitBootSecrets $preview.CommandLine))
            }
        }
        exit 0
    }

    $size = Get-DsuLocalSize
    $loader = Join-Path $PSScriptRoot 'xnu-usb.img'
    if (!(Test-Path -LiteralPath $loader -PathType Leaf)) { throw 'xnu-usb.img is missing.' }
    $hasDataReady = Test-Path -LiteralPath (Join-Path $PSScriptRoot 'dsu-data-ready.txt') -PathType Leaf
    if ($Persist -and !$hasDataReady) {
        throw 'This package needs a DSU-enabled kernel and userland prebuilts for keep-data.'
    }

    $stock = ''
    $coldBoot = $false
    if (!$UpdateDsu) {
        $stock = Get-DsuFastbootDevice
    }
    if ($stock) {
        $cached = Read-DsuBindingCache
        if (!$cached) {
            throw 'Phone is in fastboot, but no saved DSU binding (dsu-binding.json) was found. Boot into Android once and run Menu 3 (DSU: status) or Menu 2 from Android to cache it.'
        }
        $sizes = $cached.Sizes
        $binding = $cached.Binding
        $coldBoot = $true
        Write-Host 'Cold boot from fastboot using cached DSU binding (dsu-binding.json).'
    } else {
        Assert-DsuAndroid
        Assert-DsuInstalled (Get-DsuStatus)
        $sizes = Get-DsuImageSizes
        if ((Get-DsuFastbootDevice)) { throw 'Disconnect other fastboot devices before rebooting Munch.' }
        $binding = Get-DsuBinding
        Save-DsuBindingCache $binding $sizes
    }

    $hasDataArea = ($sizes.userdata_gsi -ge $DsuMinimumData)
    if ($Persist) {
        $mode = if ($Archive) { 2 } else { 1 }
        if (!$hasDataArea) { throw 'This DSU has no iOS data area.' }
    } elseif ($Dsu -and $hasDataArea -and $hasDataReady) {
        $mode = 1
        Write-Host ("DSU data area detected (" + [Math]::Round($sizes.userdata_gsi / 1GB, 1) + " GiB): booting with keep-data (HFS+).")
    } else {
        $mode = 0
        if ($Dsu) { Write-Host 'DSU system-only: booting with RAM-backed /private/var.' }
    }
    if (!$UpdateDsu) {
        $payload = Update-KitPayload -Bytes ([IO.File]::ReadAllBytes($source)) -Dsu -DataMode $mode -AppsToken $kitApps.Token -BootSettings $kitSettings
        $temp = [IO.Path]::GetTempFileName()
        [IO.File]::WriteAllBytes($temp, $payload.Bytes)
    }

    if (!$coldBoot) {
        try { $null = Invoke-DsuAdb @('reboot', 'bootloader') 15 } catch { }
        $stock = Wait-DsuFastboot 'munch' 75
    } else {
        $productReply = ''
        try { $productReply = Invoke-DsuFastboot $stock @('getvar', 'product') 5 } catch { }
        if ($productReply -match '(?m)\bproduct:\s*xnuloader\s*$') {
            $state = ''
            try { $state = Invoke-DsuFastboot $stock @('getvar', 'result') 5 } catch { }
            if ($state -match '\bresult:\s+running\b') {
                Write-Host 'HakiOS is already running.'
                exit 0
            }
            if ($state -notmatch '(?m)\bresult:\s+(?:idle|returned\s+\d+\s+0)\s*$') {
                throw "The loader is not ready. Go back to the phone's own fastboot and run Menu 2 again."
            }
            Write-Host 'Mu-Silicium (xnuloader) is already running.'
            $target = $stock
            try { $null = Invoke-DsuFastboot $target @('oem', 'dsu', 'unbind') 5 } catch { }
        } elseif ($productReply -notmatch '(?m)\bproduct:\s*munch\s*$') {
            throw 'The connected fastboot device is not the POCO F4 (munch).'
        }
    }
    if (!$target) {
        Write-Host 'Booting Mu-Silicium (xnuloader) into RAM...'
        for ($attempt = 1; $attempt -le 2; $attempt++) {
            $bootErr = $null
            try {
                $null = Invoke-DsuFastboot $stock @('boot', $loader) 20
            } catch {
                $bootErr = $_.Exception.Message
                Write-Host 'USB dropped during loader boot. Checking whether Mu-Silicium came up...'
            }
            try {
                $target = Wait-DsuFastboot 'xnuloader' 45
                break
            } catch {
                $stillStock = Get-DsuFastbootDevice
                $stillMunch = $false
                if ($stillStock) {
                    try {
                        $stillMunch = (Invoke-DsuFastboot $stillStock @('getvar', 'product') 5) -match '(?m)\bproduct:\s*munch\s*$'
                    } catch { }
                }
                if ($attempt -eq 2 -or !$stillMunch) {
                    if ($bootErr) { throw "$bootErr $($_.Exception.Message)" }
                    throw
                }
                $stock = $stillStock
                Write-Host 'The phone is still in its own fastboot. Booting Mu-Silicium once more...'
            }
        }
    }
    try {
        $null = Invoke-DsuFastboot $target (@('oem', 'dsu', 'bind') + $binding) 120
    } catch {
        if ($coldBoot -and $_.Exception.Message -match 'DSU map|SHA-256|not found') {
            throw "Cached dsu-binding.json does not match the phone's current DSU ($($_.Exception.Message)). Boot into Android and run Menu 3 (DSU: status) to refresh it."
        }
        throw
    }

    if ($UpdateDsu) {
        $null = Invoke-DsuFastboot $target @('oem', 'ramdisk') 15
        $null = Invoke-DsuFastboot $target @('stage', $DsuImage) 300
        Assert-DsuVerify $target
        Write-Host (Invoke-DsuFastboot $target @('oem', 'dsu', 'plan', 'write') 120)
        Confirm-Dsu 'UPDATE'
        $null = Invoke-DsuFastboot $target @('oem', 'dsu', 'write') 300
        Write-Host 'system_gsi updated and read back successfully. Returning to Android.'
        $null = Invoke-DsuFastboot $target @('reboot') 15
    } else {
        $null = Invoke-DsuFastboot $target @('stage', $temp) 60
        Remove-Item -LiteralPath $temp -Force
        $temp = $null
        $hex = $size.ToString('x')
        try {
            $null = Invoke-DsuFastboot $target @('oem', 'dsu', 'load', $hex) 120
            Assert-DsuVerify $target
        } catch {
            $msg = $_.Exception.Message
            if ($msg -match 'DSU image size or RAM window mismatch|Resident image SHA-256 differs') {
                throw "Installed DSU system_gsi differs from this kit's system.apfs ($msg). Boot into Android and run Menu 5 (DSU: update) first."
            }
            throw
        }
        if ($mode -ne 0) {
            $plan = if ($mode -eq 2) { 'archive' } else { 'hfs' }
            Write-Host (Invoke-DsuFastboot $target @('oem', 'dsu', 'plan', $plan) 120)
            Write-Host 'The kernel may write in these userdata_gsi ranges for the session.'
            Confirm-Dsu 'KEEP'
        }
        $null = Invoke-DsuFastboot $target @('oem', 'run')
        $started = $true
        Start-Sleep -Seconds 2
        if ((Invoke-DsuFastboot $target @('getvar', 'result')) -notmatch '\bresult:\s+running\b') {
            throw 'The kernel did not start. Check the loader log without publishing device identifiers.'
        }
        Write-Host 'The kernel started. Allow about 30-45 seconds for iOS to appear.'
        Send-KitApps $kitApps
    }
    exit 0
} catch {
    if ($target -and !$started) {
        try { $null = Invoke-DsuFastboot $target @('oem', 'dsu', 'unbind') 5 } catch { }
    }
    Write-Host ("DSU boot stopped. " + $_.Exception.Message) -ForegroundColor Red
    exit 1
} finally {
    if ($temp) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
}
