# Name: Install KOReaderTW for Kobo
# Author: aminztw
# Standalone USB one-click installer and repair tool for KOReaderTW + NickelMenu
# on Kobo e-readers (Windows PowerShell 5.1+ / PowerShell 7+).

[CmdletBinding()]
param(
    [ValidateSet("stable", "nightly", "development")]
    [string]$Channel = "stable",
    [switch]$RepairOnly,
    [switch]$NoRebootPatch,
    [string]$Mount = "",
    [ValidateSet("", "kobo", "kobov5")]
    [string]$Target = "",
    [string]$Repository = "aminztw/koreader-tategumi",
    [string]$ArchiveUrl = "",
    [string]$NickelMenuUrl = ""
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if ($Channel -eq "development") {
    $Channel = "nightly"
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8LfFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $normalized = ($Content -replace "`r`n", "`n")
    if (-not $normalized.EndsWith("`n")) {
        $normalized += "`n"
    }
    [System.IO.File]::WriteAllText($Path, $normalized, $utf8NoBom)
}

if ([string]::IsNullOrWhiteSpace($Mount)) {
    $drives = [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady }
    $match = $drives | Where-Object {
        $_.VolumeLabel -eq "KOBOeReader" -and (Test-Path -LiteralPath (Join-Path $_.RootDirectory.FullName ".kobo"))
    } | Select-Object -First 1

    if (-not $match) {
        $match = $drives | Where-Object {
            Test-Path -LiteralPath (Join-Path $_.RootDirectory.FullName ".kobo")
        } | Select-Object -First 1
    }

    if (-not $match) {
        throw "Could not find a mounted Kobo e-reader (expected .kobo folder). Connect your Kobo via USB and tap Connect, or pass -Mount <drive>."
    }
    $Mount = $match.RootDirectory.FullName
}

$KoboMount = $Mount.TrimEnd('\', '/')
if ($KoboMount -match '^[A-Za-z]:$') {
    $KoboMount = "$KoboMount\"
}

$KoboDir = Join-Path $KoboMount ".kobo"
if (-not (Test-Path -LiteralPath $KoboDir -PathType Container)) {
    throw "$KoboMount does not look like a Kobo drive (missing .kobo directory)."
}

function Get-FirmwareMajor {
    param([string]$VersionFile)
    if (-not (Test-Path -LiteralPath $VersionFile -PathType Leaf)) {
        return 4
    }
    $firstLine = Get-Content -LiteralPath $VersionFile -TotalCount 1 -ErrorAction SilentlyContinue
    if ([string]::IsNullOrWhiteSpace($firstLine)) {
        return 4
    }
    $parts = $firstLine -split ','
    if ($parts.Length -lt 3) {
        return 4
    }
    $majorText = ($parts[2].Trim() -split '\.')[0]
    $majorNum = 0
    if ([int]::TryParse($majorText, [ref]$majorNum)) {
        return $majorNum
    }
    return 4
}

$fwMajor = Get-FirmwareMajor -VersionFile (Join-Path $KoboDir "version")
if ([string]::IsNullOrWhiteSpace($Target)) {
    if ($fwMajor -ge 5) {
        $Target = "kobov5"
    } else {
        $Target = "kobo"
    }
}

if ($Target -eq "kobov5") {
    $nmFilename = "Kobo.tgz"
    $defaultNmUrl = "https://github.com/nicoverbruggen/NickelMenu/releases/latest/download/Kobo.tgz"
} else {
    $nmFilename = "KoboRoot.tgz"
    $defaultNmUrl = "https://github.com/pgaskin/NickelMenu/releases/latest/download/KoboRoot.tgz"
}

if ([string]::IsNullOrWhiteSpace($ArchiveUrl)) {
    if ($Channel -eq "nightly") {
        $ArchiveUrl = "https://github.com/$Repository/releases/download/nightly/koreader-$Target-latest-nightly.zip"
    } else {
        $ArchiveUrl = "https://github.com/$Repository/releases/latest/download/koreader-$Target-latest-stable.zip"
    }
}

if ([string]::IsNullOrWhiteSpace($NickelMenuUrl)) {
    $NickelMenuUrl = $defaultNmUrl
}

$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("koreader-kobo-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

try {
    $addsDir = Join-Path $KoboMount ".adds"
    $nmDir = Join-Path $addsDir "nm"

    if (-not $RepairOnly) {
        $tmpArchive = Join-Path $tmpDir "koreader.zip"
        Write-Host "Downloading KOReaderTW ($Channel, $Target)..."
        Invoke-WebRequest -Uri $ArchiveUrl -OutFile $tmpArchive -UseBasicParsing

        Write-Host "Verifying KOReaderTW archive..."
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [System.IO.Compression.ZipFile]::OpenRead($tmpArchive)
        try {
            if ($zip.Entries.Count -eq 0) {
                throw "Downloaded KOReaderTW archive is empty."
            }
        } finally {
            $zip.Dispose()
        }

        Write-Host "Extracting KOReaderTW to $addsDir..."
        if (-not (Test-Path -LiteralPath $addsDir -PathType Container)) {
            New-Item -ItemType Directory -Path $addsDir -Force | Out-Null
        }
        Expand-Archive -LiteralPath $tmpArchive -DestinationPath $addsDir -Force
    }

    $tmpNm = Join-Path $tmpDir $nmFilename
    Write-Host "Downloading NickelMenu ($nmFilename)..."
    Invoke-WebRequest -Uri $NickelMenuUrl -OutFile $tmpNm -UseBasicParsing

    Write-Host "Verifying NickelMenu archive..."
    $nmBytes = [System.IO.File]::ReadAllBytes($tmpNm)
    if ($nmBytes.Length -lt 10 -or $nmBytes[0] -ne 0x1F -or $nmBytes[1] -ne 0x8B) {
        throw "Downloaded NickelMenu file is not a valid gzip archive."
    }
    $tarCmd = Get-Command tar.exe -ErrorAction SilentlyContinue
    if ($tarCmd) {
        & $tarCmd.Source -tzf $tmpNm *> $null
        if ($LASTEXITCODE -ne 0) {
            throw "NickelMenu archive failed tar verification."
        }
    }

    if (-not (Test-Path -LiteralPath $nmDir -PathType Container)) {
        New-Item -ItemType Directory -Path $nmDir -Force | Out-Null
    }
    $uninstallFile = Join-Path $nmDir "uninstall"
    if (Test-Path -LiteralPath $uninstallFile) {
        Remove-Item -LiteralPath $uninstallFile -Force
    }

    $hasConfig = $false
    foreach ($file in (Get-ChildItem -LiteralPath $nmDir -Force -File -ErrorAction SilentlyContinue)) {
        if ($file.Name -eq "doc" -or $file.Name -eq "uninstall" -or $file.Name.StartsWith("._")) {
            continue
        }
        $hasConfig = $true
        break
    }

    if (-not $hasConfig) {
        $misplacedConfig = Join-Path $addsDir "config"
        $targetConfig = Join-Path $nmDir "config"
        if (Test-Path -LiteralPath $misplacedConfig -PathType Leaf) {
            Write-Host "Migrating misplaced $misplacedConfig to $targetConfig..."
            Move-Item -LiteralPath $misplacedConfig -Destination $targetConfig -Force
        } else {
            Write-Host "Creating default NickelMenu config at $targetConfig..."
            $defaultConfig = @(
                "menu_item : main : KOReader : cmd_spawn : quiet : exec /mnt/onboard/.adds/koreader/koreader.sh"
                "menu_item : main : 重新掃描書庫 : nickel_misc : rescan_books_full"
                "menu_item : main : 切換深色模式 : nickel_setting : toggle : dark_mode"
                "menu_item : main : 重新開機 : power : reboot"
            ) -join "`n"
            Write-Utf8LfFile -Path $targetConfig -Content $defaultConfig
        }
    }

    $excludeLine = 'ExcludeSyncFolders=(\\.(?!kobo|adobe).+|([^.][^/]*/)+\\..+)'
    $confDir = Join-Path $KoboDir "Kobo"
    if (-not (Test-Path -LiteralPath $confDir -PathType Container)) {
        New-Item -ItemType Directory -Path $confDir -Force | Out-Null
    }
    $confFile = Join-Path $confDir "Kobo eReader.conf"

    if (-not (Test-Path -LiteralPath $confFile -PathType Leaf)) {
        Write-Utf8LfFile -Path $confFile -Content "[FeatureSettings]`n$excludeLine"
    } else {
        $rawConf = [System.IO.File]::ReadAllText($confFile, $utf8NoBom)
        $lines = ($rawConf -replace "`r`n", "`n") -split "`n"
        if ($lines.Length -gt 0 -and $lines[$lines.Length - 1] -eq "") {
            if ($lines.Length -eq 1) {
                $lines = @()
            } else {
                $lines = $lines[0..($lines.Length - 2)]
            }
        }

        $outLines = New-Object System.Collections.Generic.List[string]
        $replaced = $false
        $inFeature = $false
        $inserted = $false

        foreach ($line in $lines) {
            if ($line -match '^ExcludeSyncFolders=') {
                if (-not $replaced) {
                    $outLines.Add($excludeLine)
                    $replaced = $true
                }
                continue
            }
            if ($line -eq '[FeatureSettings]') {
                $outLines.Add($line)
                $inFeature = $true
                continue
            }
            if ($inFeature -and ($line -match '^\[') -and (-not $replaced) -and (-not $inserted)) {
                $outLines.Add($excludeLine)
                $inserted = $true
                $inFeature = $false
            }
            $outLines.Add($line)
        }

        if (-not $replaced -and -not $inserted) {
            if (-not $inFeature) {
                $outLines.Add("")
                $outLines.Add("[FeatureSettings]")
            }
            $outLines.Add($excludeLine)
        }

        Write-Utf8LfFile -Path $confFile -Content ($outLines -join "`n")
    }

    $koreaderDir = Join-Path $addsDir "koreader"
    if (-not $NoRebootPatch -and (Test-Path -LiteralPath $koreaderDir -PathType Container)) {
        $patchDir = Join-Path $koreaderDir "patches"
        if (-not (Test-Path -LiteralPath $patchDir -PathType Container)) {
            New-Item -ItemType Directory -Path $patchDir -Force | Out-Null
        }
        $patchPath = Join-Path $patchDir "9-exit-to-reboot.lua"
        $patchContent = @'
-- Safety net for Kobo firmware 4.45+/4.46+ Bluetooth + soft-exit crash that triggers NickelMenu failsafe.
-- Converts soft exits back to Nickel (exit code 0 or nil) into a clean device reboot (exit code 88),
-- while preserving Restart KOReader (85), USBMS (86), and Reboot/PowerOff (88).
local Device = require("device")
local UIManager = require("ui/uimanager")
local logger = require("logger")

if Device:isKobo() and Device:canReboot() then
    local rc = UIManager._exit_code
    if rc == nil or rc == 0 then
        logger.info("9-exit-to-reboot: converting exit code", rc, "to clean reboot")
        Device:reboot()
        os.exit(88, true)
    end
end
'@
        Write-Utf8LfFile -Path $patchPath -Content $patchContent
    }

    Copy-Item -LiteralPath $tmpNm -Destination (Join-Path $KoboDir $nmFilename) -Force

    Write-Host ""
    Write-Host "Kobo setup complete ($KoboMount, target=$Target)."
    Write-Host "1. Safely eject $KoboMount before unplugging USB."
    Write-Host "2. Let your Kobo reboot automatically to install $nmFilename."
    Write-Host "3. After reaching the home screen, wait at least 30 seconds before interacting or rebooting."
} finally {
    if (Test-Path -LiteralPath $tmpDir) {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
