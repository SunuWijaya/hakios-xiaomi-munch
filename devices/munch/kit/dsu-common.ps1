# SPDX-License-Identifier: MIT
# Based on xiongnemo/hakios-alioth 624d7d2 devices/redmi-k40/kit/package/dsu.ps1.

$DsuSystemBytes = [int64]4GB
$DsuMinimumData = [int64]12GB
$DsuKeepFree = [int64]10GB
$DsuImage = Join-Path $PSScriptRoot 'system.apfs'
$DsuAdb = Join-Path $PSScriptRoot 'bin\adb.exe'
$DsuFastboot = Join-Path $PSScriptRoot 'bin\fastboot.exe'
$DsuCacheFile = Join-Path $PSScriptRoot 'dsu-binding.json'

function Invoke-DsuTool([string]$Tool, [string[]]$Arguments, [int]$Timeout = 30) {
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Tool
    # Quote Windows argv, including literal quotes inside the Android shell argument.
    $start.Arguments = ($Arguments | ForEach-Object {
        '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
    }) -join ' '
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    if ($start.EnvironmentVariables.ContainsKey('ANDROID_SERIAL')) {
        $start.EnvironmentVariables.Remove('ANDROID_SERIAL')
    }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(1000 * $Timeout)) {
            $process.Kill()
            throw "The platform tool timed out after $Timeout seconds."
        }
        if ($process.ExitCode -ne 0) {
            # Platform tools can put identifiers or Android service details in their error output.
            # Forward only short, safe fastboot remote reasons (e.g. from xnuloader).
            if ($Tool -eq $DsuFastboot) {
                $errOut = $errors.Result + "`n" + $output.Result
                $remote = [regex]::Match($errOut, "FAILED \(remote:\s*'?([A-Za-z0-9 _,.;:/()-]{1,120}?)'?\)")
                if ($remote.Success) {
                    $reason = $remote.Groups[1].Value.Trim()
                    if ($reason -and $reason -notmatch '(?i)serial' -and $reason -notmatch '[0-9a-fA-F]{8,}') {
                        throw "The platform tool reported exit code $($process.ExitCode) ($reason)."
                    }
                }
            }
            throw "The platform tool reported exit code $($process.ExitCode)."
        }
        return ($output.Result + "`n" + $errors.Result).Trim()
    } finally {
        $process.Dispose()
    }
}

$script:DsuAdbDevice = ''

function Resolve-DsuAdbDevice {
    if ($script:DsuAdbDevice) {
        return $script:DsuAdbDevice
    }
    $wanted = $script:Serial
    if (![string]::IsNullOrWhiteSpace($wanted) -and $wanted -cnotmatch '^[a-zA-Z0-9_-]{1,80}$') {
        throw 'Supply a valid USB Android device with -Serial or ANDROID_SERIAL.'
    }
    $list = Invoke-DsuTool $DsuAdb @('devices')
    $devs = @([regex]::Matches($list, '(?m)^([A-Za-z0-9_-]+)\s+device\s*$') | ForEach-Object { $_.Groups[1].Value })
    if ($wanted) {
        if ($wanted -cin $devs) {
            $script:DsuAdbDevice = $wanted
            return $script:DsuAdbDevice
        }
        if ($env:ANDROID_SERIAL -and $wanted -ceq $env:ANDROID_SERIAL -and $devs.Count -eq 1) {
            $script:DsuAdbDevice = $devs[0]
            return $script:DsuAdbDevice
        }
        if ($devs.Count -eq 0) {
            throw 'No Android USB device found. Connect the POCO F4 in Android with USB debugging enabled.'
        }
        throw 'The specified Android USB device was not found in adb devices.'
    }
    if ($devs.Count -eq 0) {
        throw 'No Android USB device found. Connect the POCO F4 in Android with USB debugging enabled.'
    }
    if ($devs.Count -ne 1) {
        throw 'Multiple Android USB devices found. Supply one with -Serial or ANDROID_SERIAL.'
    }
    $script:DsuAdbDevice = $devs[0]
    return $script:DsuAdbDevice
}

function Invoke-DsuAdb([string[]]$Arguments, [int]$Timeout = 30) {
    $dev = Resolve-DsuAdbDevice
    Invoke-DsuTool $DsuAdb (@('-s', $dev) + $Arguments) $Timeout
}

function Invoke-DsuAndroid([string]$Command, [int]$Timeout = 30) {
    if ($Command.Contains("'")) { throw 'Invalid Android command.' }
    Invoke-DsuAdb @('shell', "su -c '$Command'") $Timeout
}

function Get-DsuStatus {
    $text = Invoke-DsuAndroid 'gsi_tool status' 60
    $lines = @($text -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $slots = @($lines | Where-Object { $_ -match '^\[\d+\]\s+' })
    $images = @($lines | Where-Object { $_ -match '^installed:\s+' } | ForEach-Object { $_ -replace '^installed:\s+', '' })
    return @{
        Normal = ($lines -contains 'normal' -and $slots.Count -eq 0 -and $images.Count -eq 0)
        Installed = ($lines -contains 'installed')
        Disabled = ($lines -contains 'disabled')
        Enabled = ($lines -contains 'enabled')
        Running = ($lines -contains 'running')
        Single = ($slots.Count -eq 1 -and $slots[0] -match '^\[0\]\s+dsu(?:\s|$)' -and
            'system_gsi' -in $images -and 'userdata_gsi' -in $images -and $images.Count -eq 2)
    }
}

function Assert-DsuAndroid {
    if ((Invoke-DsuAdb @('shell', 'getprop', 'ro.product.device')) -cne 'munch') {
        throw 'Android must be running on the selected POCO F4.'
    }
    if ((Invoke-DsuAndroid 'id -u') -ne '0') {
        throw 'Allow USB Shell root in KernelSU and try again.'
    }
    $null = Invoke-DsuAndroid 'test -x /system/bin/gsi_tool'
    if ((Invoke-DsuAndroid 'pidof gsi_tool; true')) {
        throw 'A DSU operation is already running in Android.'
    }
}

function Assert-DsuInstalled($State, [switch]$AllowEnabled) {
    if ($State.Normal) {
        throw 'DSU is not installed yet. Run Menu 4 (DSU: install) first, or use Menu 1 to boot in RAM.'
    }
    if ($State.Running -or !$State.Installed -or !$State.Single -or
        (!$State.Disabled -and !($AllowEnabled -and $State.Enabled))) {
        throw 'Expected a single installed dsu slot containing system_gsi and userdata_gsi, with Android boot disabled.'
    }
}

function Get-DsuImageSizes {
    # Count only numbered payload pieces (*.img.0000, ...) when libfiemap uses a split image header
    # (*.img), otherwise count the single *.img file. Support both /data/gsi/dsu/dsu/ and /data/gsi/dsu/.
    $cmd = 'if test -f /data/gsi/dsu/dsu/system_gsi.img || test -f /data/gsi/dsu/dsu/system_gsi.img.0000; then d=/data/gsi/dsu/dsu; ' +
        'elif test -f /data/gsi/dsu/system_gsi.img || test -f /data/gsi/dsu/system_gsi.img.0000; then d=/data/gsi/dsu; else exit 1; fi; ' +
        'for n in system_gsi userdata_gsi; do b="$d/$n.img"; ' +
        'set -- "$b".*; if [ ! -f "$1" ]; then test -f "$b" || exit 1; set -- "$b"; fi; ' +
        'for f in "$@"; do stat -c "%s %n" "$f" || exit 1; done; done'
    $sizes = @{ system_gsi = [int64]0; userdata_gsi = [int64]0 }
    foreach ($line in ((Invoke-DsuAndroid $cmd 60) -split "`r?`n")) {
        $trimmed = $line.Trim()
        if (!$trimmed) { continue }
        if ($trimmed -notmatch '^(\d+)\s+/data/gsi/dsu/(?:dsu/)?(system_gsi|userdata_gsi)\.img(?:\.\d+)?$') {
            throw 'Could not read the sizes of both Android DSU images.'
        }
        $sizes[$Matches[2]] += [int64]$Matches[1]
    }
    if ($sizes.system_gsi -ne $DsuSystemBytes -or $sizes.userdata_gsi -notin @(2GB, 16GB, 32GB, 48GB)) {
        throw "The installed images do not have the Munch kit DSU sizes (system_gsi=$($sizes.system_gsi), userdata_gsi=$($sizes.userdata_gsi))."
    }
    return $sizes
}

function Get-DsuBinding {
    $device = Invoke-DsuAndroid 'p=$(readlink -f /dev/block/by-name/userdata || readlink -f /dev/block/bootdevice/by-name/userdata); test -b "$p" && basename "$p"'
    if ($device -cnotmatch '^(sd[a-z]\d{1,5}|userdata)$') {
        throw 'Android did not resolve userdata to an expected UFS partition.'
    }
    $hashCmd = 'if test -f /metadata/gsi/dsu/dsu/lp_metadata; then sha256sum /metadata/gsi/dsu/dsu/lp_metadata; ' +
        'elif test -f /metadata/gsi/dsu/lp_metadata; then sha256sum /metadata/gsi/dsu/lp_metadata; else exit 1; fi'
    $hashLine = Invoke-DsuAndroid $hashCmd
    if ($hashLine -cnotmatch '^([a-f0-9]{64})\s+/metadata/gsi/dsu/(?:dsu/)?lp_metadata$') {
        throw 'Could not fingerprint the installed DSU mapping in Android.'
    }
    return @($Matches[1].Substring(0, 32), $device)
}

function Save-DsuBindingCache([string[]]$Binding, [hashtable]$Sizes) {
    if (!$Binding -or $Binding.Count -ne 2 -or !$Sizes) { return }
    $obj = [ordered]@{
        hash = [string]$Binding[0]
        device = [string]$Binding[1]
        system_gsi = [int64]$Sizes.system_gsi
        userdata_gsi = [int64]$Sizes.userdata_gsi
    }
    $json = $obj | ConvertTo-Json -Depth 2
    [IO.File]::WriteAllText($DsuCacheFile, $json + "`n", [Text.Encoding]::ASCII)
}

function Read-DsuBindingCache {
    if (!(Test-Path -LiteralPath $DsuCacheFile -PathType Leaf)) { return $null }
    try {
        $obj = Get-Content -LiteralPath $DsuCacheFile -Raw -Encoding ascii | ConvertFrom-Json
    } catch {
        return $null
    }
    if (!$obj -or ([string]$obj.hash) -cnotmatch '^[a-f0-9]{32}$' -or
        ([string]$obj.device) -cnotmatch '^(sd[a-z]\d{1,5}|userdata)$') {
        return $null
    }
    $sys = [int64]$obj.system_gsi
    $ud = [int64]$obj.userdata_gsi
    if ($sys -ne $DsuSystemBytes -or $ud -notin @(2GB, 16GB, 32GB, 48GB)) {
        return $null
    }
    return @{
        Binding = @([string]$obj.hash, [string]$obj.device)
        Sizes = @{ system_gsi = $sys; userdata_gsi = $ud }
    }
}

function Remove-DsuBindingCache {
    if (Test-Path -LiteralPath $DsuCacheFile -PathType Leaf) {
        Remove-Item -LiteralPath $DsuCacheFile -Force -ErrorAction SilentlyContinue
    }
}

function Confirm-Dsu([string]$Word) {
    if ((Read-Host "Type $Word to continue") -cne $Word) { throw 'Cancelled.' }
}

function Get-DsuLocalSize {
    $size = (Get-Item -LiteralPath $DsuImage).Length
    if ($size -lt 4096 -or $size -ge $DsuSystemBytes -or $size % 4096) {
        throw 'system.apfs must be an aligned APFS image smaller than 4 GiB.'
    }
    $first = New-Object byte[] 4096
    $stream = [IO.File]::OpenRead($DsuImage)
    try {
        if ($stream.Read($first, 0, $first.Length) -ne $first.Length -or [Text.Encoding]::ASCII.GetString($first, 32, 4) -ne 'NXSB') {
            throw 'system.apfs does not have an APFS container header.'
        }
        $block = [BitConverter]::ToUInt32($first, 36)
        $count = [BitConverter]::ToUInt64($first, 40)
        if ($block -lt 4096 -or $block -gt 65536 -or ($block -band ($block - 1)) -ne 0 -or
            $size % $block -ne 0 -or $count -ne $size / $block) {
            throw 'system.apfs length differs from the APFS container geometry.'
        }
    } finally {
        $stream.Dispose()
    }
    return $size
}

function Get-DsuFastbootDevice {
    $list = Invoke-DsuTool $DsuFastboot @('devices')
    $matchesInList = [regex]::Matches($list, '(?m)^([A-Za-z0-9_-]+)\s+fastboot\s*$')
    if ($matchesInList.Count -eq 0) { return '' }
    if ($matchesInList.Count -ne 1) { throw 'Connect only the selected Munch phone.' }
    return $matchesInList[0].Groups[1].Value
}

function Invoke-DsuFastboot([string]$Target, [string[]]$Arguments, [int]$Timeout = 30) {
    $targetList = @('-s', $Target) + $Arguments
    Invoke-DsuTool $DsuFastboot $targetList $Timeout
}

function Wait-DsuFastboot([string]$Product, [int]$Timeout) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $target = Get-DsuFastbootDevice
        if ($target) {
            try { $productReply = Invoke-DsuFastboot $target @('getvar', 'product') 5 } catch { $productReply = '' }
            if ($productReply -match "(?m)\bproduct:\s*$Product\s*$") { return $target }
        }
        Start-Sleep -Seconds 1
    } while ($timer.Elapsed.TotalSeconds -lt $Timeout)
    throw "The selected phone did not enter $Product mode."
}

function Assert-DsuVerify([string]$Target) {
    $expected = (Get-FileHash -Algorithm SHA256 -LiteralPath $DsuImage).Hash
    $verify = Invoke-DsuFastboot $Target @('oem', 'verify') 180
    $a = [regex]::Match($verify, '(?m)\bsha256-0 ([0-9a-f]{32})\b')
    $b = [regex]::Match($verify, '(?m)\bsha256-1 ([0-9a-f]{32})\b')
    if (!$a.Success -or !$b.Success -or ($a.Groups[1].Value + $b.Groups[1].Value) -ne $expected) {
        throw 'Resident image SHA-256 differs from the kit system.apfs.'
    }
    Write-Host 'Resident SHA-256 matches system.apfs.'
}
