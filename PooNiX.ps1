<#
.SYNOPSIS
    Applies the Discord Phoenix byte patch (build 0.1.0.2208) with verification.

.DESCRIPTION
    Verifies the target EXE is the exact clean build, creates a verified backup,
    applies two byte patches, and verifies the final SHA-256. Rolls back on failure.

    Requires Administrator. Does NOT auto-elevate — if not elevated, it tells you
    to relaunch as admin and exits.

    Patch only. No restore, no notification fixes, no window-state fixes.

.PARAMETER Executable
    Path to app\Discord.exe. Defaults to %LOCALAPPDATA%\DiscordPhoenix\app\Discord.exe.

.EXAMPLE
    .\Patcher.ps1

.EXAMPLE
    .\Patcher.ps1 -Executable "D:\DiscordPhoenix\app\Discord.exe"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [string]$Executable
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# =========================================================================== #
# Console helpers (colors + banner + step logging)
# =========================================================================== #

function Write-Banner {
    $art = @(
        '    ____              _   ___ _  __'
		'   / __ \____  ____  / | / (_) |/ /'
		'  / /_/ / __ \/ __ \/  |/ / /|   / '
		' / ____/ /_/ / /_/ / /|  / //   |  '
		'/_/    \____/\____/_/ |_/_//_/|_|  '
		'             GitHUB: AggressiveUser'
		'Discord Patcher [Phoenix Without Nitro]'
    )
	
    $colors = @('Magenta','DarkMagenta','Cyan','DarkCyan','Blue','DarkBlue','Yellow')
    for ($i = 0; $i -lt $art.Count; $i++) {
        Write-Host $art[$i] -ForegroundColor $colors[$i]
    }
	Write-Host 'Note: Only Support Discord Build Version 0.1.0.2208'
	Write-Host ''
}

function Write-Step {
    param([string]$Text)
    Write-Host "  [*] " -NoNewline -ForegroundColor Cyan
    Write-Host $Text -ForegroundColor White
}

function Write-Ok {
    param([string]$Text)
    Write-Host "  [+] " -NoNewline -ForegroundColor Green
    Write-Host $Text -ForegroundColor Gray
}

function Write-Warn {
    param([string]$Text)
    Write-Host "  [!] " -NoNewline -ForegroundColor Yellow
    Write-Host $Text -ForegroundColor Yellow
}

function Write-Fail {
    param([string]$Text)
    Write-Host "  [x] " -NoNewline -ForegroundColor Red
    Write-Host $Text -ForegroundColor Red
}

function Write-Info {
    param([string]$Text)
    Write-Host "      " -NoNewline
    Write-Host $Text -ForegroundColor DarkGray
}

function Write-Divider {
    Write-Host ('  ' + ('-' * 66)) -ForegroundColor DarkGray
}

# =========================================================================== #
# Admin check (no auto-elevate)
# =========================================================================== #

Write-Banner

$currentPrincipal = New-Object Security.Principal.WindowsPrincipal(
    [Security.Principal.WindowsIdentity]::GetCurrent()
)
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Fail 'This script requires Administrator privileges.'
    Write-Host ''
    Write-Host '  How to run as Administrator:' -ForegroundColor Yellow
    Write-Host '    1. Close this window.' -ForegroundColor Gray
    Write-Host '    2. Right-click "PowerShell" in the Start menu.' -ForegroundColor Gray
    Write-Host '    3. Choose "Run as administrator".' -ForegroundColor Gray
    Write-Host '    4. Run the script again from the elevated window.' -ForegroundColor Gray
    Write-Host ''
    exit 1
}
Write-Ok 'Administrator privileges confirmed.'
Write-Host ''

# --------------------------------------------------------------------------- #
# Spec — must match the Python version exactly
# --------------------------------------------------------------------------- #

$ToolVersion    = '1.2.0-patch-only'
$SupportedBuild = '0.1.0.2208'
$FileSize       = 518388664
$CleanSha256    = 'F4186CF28CB5289C0E6764DE11EEF8F91CB205B72284050582AA29B3C0E5CA33'
$PatchedSha256  = '03F3F33A75A088FCCD6CAF1D86923BF35A6D1ED07DFD72816BED04186066BB67'

$Patches = @(
    @{
        Name        = 'access_gate'
        Offset      = [int64]0x49B3DFB
        Original    = [byte[]](0x55, 0x56, 0x57)
        Replacement = [byte[]](0xB0, 0x02, 0xC3)
    },
    @{
        Name        = 'build_expiry'
        Offset      = [int64]0x7FE5B60
        Original    = [byte[]](0x0F, 0xB6, 0x42, 0x11, 0x48, 0x83, 0xF8, 0x03)
        Replacement = [byte[]](0x31, 0xC0, 0x89, 0x01, 0x48, 0x89, 0xC8, 0xC3)
    }
)

# --------------------------------------------------------------------------- #
# Helpers
# --------------------------------------------------------------------------- #

function Get-Sha256Hex {
    param([Parameter(Mandatory)][string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        try {
            $hash = $sha.ComputeHash($stream)
        } finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
    return ([System.BitConverter]::ToString($hash) -replace '-', '').ToUpperInvariant()
}

function Get-RunningPids {
    param([Parameter(Mandatory)][string]$ExePath)
    $target = [System.IO.Path]::GetFullPath($ExePath).ToLowerInvariant()
    $pids = [System.Collections.Generic.List[int]]::new()
    foreach ($proc in [System.Diagnostics.Process]::GetProcesses()) {
        try {
            if ($proc.MainModule -and $proc.MainModule.FileName) {
                $modPath = [System.IO.Path]::GetFullPath($proc.MainModule.FileName).ToLowerInvariant()
                if ($modPath -eq $target) { $pids.Add($proc.Id) }
            }
        } catch {
            # Access denied on processes owned by other users — skip.
        } finally {
            $proc.Dispose()
        }
    }
    return $pids.ToArray()
}

function Test-BackupValid {
    param([string]$BackupPath)
    if (-not (Test-Path -LiteralPath $BackupPath -PathType Leaf)) { return $false }
    return (Get-Sha256Hex -Path $BackupPath) -eq $CleanSha256
}

function New-VerifiedBackup {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$BackupPath
    )
    $backupDir = Split-Path -Parent $BackupPath
    if (-not (Test-Path -LiteralPath $backupDir)) {
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    }
    $temp = Join-Path $backupDir ("Discord.exe.{0}.tmp" -f [Guid]::NewGuid().ToString('N'))
    try {
        Copy-Item -LiteralPath $Source -Destination $temp -Force
        if ((Get-Sha256Hex -Path $temp) -ne $CleanSha256) {
            throw 'The backup failed SHA-256 verification; Phoenix was not changed.'
        }
        Move-Item -LiteralPath $temp -Destination $BackupPath -Force
    } finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
    }
}

function Write-Manifest {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Executable
    )
    if (Test-Path -LiteralPath $Path) { return }
    $manifest = [ordered]@{
        tool_version   = $ToolVersion
        created_utc    = (Get-Date).ToUniversalTime().ToString('o')
        build          = $SupportedBuild
        executable     = $Executable
        file_size      = $FileSize
        patches        = @($Patches | ForEach-Object {
            [ordered]@{
                name              = $_.Name
                offset            = ('0x{0:X}' -f $_.Offset)
                original_bytes    = ([System.BitConverter]::ToString($_.Original)    -replace '-', '').ToLowerInvariant()
                replacement_bytes = ([System.BitConverter]::ToString($_.Replacement) -replace '-', '').ToLowerInvariant()
            }
        })
        clean_sha256   = $CleanSha256
        patched_sha256 = $PatchedSha256
        backup_file    = 'Discord.exe'
    }
    $json = $manifest | ConvertTo-Json -Depth 6
    $temp = "$Path.$([Guid]::NewGuid().ToString('N')).tmp"
    try {
        [System.IO.File]::WriteAllText($temp, $json, [System.Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath $temp -Destination $Path -Force
    } finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
    }
}

function Read-FileBytes {
    param([string]$Path, [int64]$Offset, [int]$Length)
    $stream = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        $stream.Seek($Offset, 'Begin') | Out-Null
        $buffer = New-Object byte[] $Length
        $read = $stream.Read($buffer, 0, $Length)
        if ($read -ne $Length) { throw "Short read at 0x$('{0:X}' -f $Offset)" }
        return $buffer
    } finally { $stream.Dispose() }
}

function Write-FileBytes {
    param([string]$Path, [int64]$Offset, [byte[]]$Value)
    $stream = [System.IO.File]::Open($Path, 'Open', 'ReadWrite', 'ReadWrite')
    try {
        $stream.Seek($Offset, 'Begin') | Out-Null
        $stream.Write($Value, 0, $Value.Length)
        $stream.Flush($true)
    } finally { $stream.Dispose() }
}

function Test-BytesEqual {
    param([byte[]]$A, [byte[]]$B)
    if ($A.Length -ne $B.Length) { return $false }
    for ($i = 0; $i -lt $A.Length; $i++) {
        if ($A[$i] -ne $B[$i]) { return $false }
    }
    return $true
}

function Format-HexBytes {
    param([byte[]]$Bytes)
    return (($Bytes | ForEach-Object { '{0:X2}' -f $_ }) -join ' ')
}

# --------------------------------------------------------------------------- #
# Main
# --------------------------------------------------------------------------- #

function Invoke-Patch {
    param([Parameter(Mandatory)][string]$ExePath)

    Write-Step "Target executable:"
    Write-Info $ExePath
    Write-Host ''

    if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
        Write-Fail "Executable not found: $ExePath"
        throw "Executable not found: $ExePath"
    }

    # --- Running process check with kill prompt --------------------------- #
    Write-Step 'Checking if Discord Phoenix is running...'
    $running = @(Get-RunningPids -ExePath $ExePath)
    if ($running.Count -gt 0) {
        Write-Warn "Discord Phoenix is running (PID: $($running -join ', '))."
        Write-Host ''
        $answer = Read-Host '  Do you want to terminate it and continue? (y/N)'
        if ($answer -notmatch '^(y|yes)$') {
            Write-Fail 'Aborted by user. Discord Phoenix was not patched.'
            throw 'User declined to terminate Discord Phoenix.'
        }
        Write-Step 'Terminating Discord Phoenix...'
        foreach ($pidValue in $running) {
            try {
                Stop-Process -Id $pidValue -Force -ErrorAction Stop
                Write-Ok "Killed PID $pidValue"
            } catch {
                Write-Fail "Failed to kill PID $pidValue : $($_.Exception.Message)"
                throw "Could not terminate Discord Phoenix (PID $pidValue). Close it manually and retry."
            }
        }
        Start-Sleep -Milliseconds 800
        $still = @(Get-RunningPids -ExePath $ExePath)
        if ($still.Count -gt 0) {
            Write-Fail "Discord Phoenix is still running (PID: $($still -join ', '))."
            throw "Discord Phoenix did not exit. Close it manually and retry."
        }
        Write-Ok 'Discord Phoenix fully terminated.'
    } else {
        Write-Ok 'Discord Phoenix is not running.'
    }
    Write-Host ''

    # --- Size + hash verification ----------------------------------------- #
    Write-Step 'Verifying file size...'
    $size = (Get-Item -LiteralPath $ExePath).Length
    Write-Info "Actual:   $size bytes"
    Write-Info "Expected: $FileSize bytes"
    if ($size -ne $FileSize) {
        Write-Fail "Unexpected file size. Supported build: $SupportedBuild."
        throw "Unexpected file size $size (expected $FileSize). Supported build: $SupportedBuild. No bytes were changed."
    }
    Write-Ok 'File size matches.'
    Write-Host ''

    Write-Step 'Computing SHA-256 (this may take a few seconds)...'
    $digest = Get-Sha256Hex -Path $ExePath
    Write-Info "Actual: $digest"
    if ($digest -eq $PatchedSha256) {
        Write-Ok 'Phoenix is already patched. Nothing to do.'
        return @{ Changed = $false; Message = 'Phoenix fixes are already applied.' }
    }
    if ($digest -ne $CleanSha256) {
        Write-Fail 'This EXE does not match the supported clean build.'
        Write-Info "Expected clean: $CleanSha256"
        throw "This EXE does not match the supported clean build. Supported build: $SupportedBuild. Actual SHA-256: $digest. No bytes were changed."
    }
    Write-Ok 'SHA-256 matches the supported clean build.'
    Write-Host ''

    # --- Per-patch byte check --------------------------------------------- #
    Write-Step 'Checking patch signatures before writing anything...'
    foreach ($p in $Patches) {
        $actual = Read-FileBytes -Path $ExePath -Offset $p.Offset -Length $p.Original.Length
        Write-Info ("{0}: offset 0x{1:X}" -f $p.Name, $p.Offset)
        Write-Info ("  found:    {0}" -f (Format-HexBytes $actual))
        Write-Info ("  expected: {0}" -f (Format-HexBytes $p.Original))
        if (-not (Test-BytesEqual -A $actual -B $p.Original)) {
            Write-Fail "Patch signature mismatch for '$($p.Name)' at 0x$('{0:X}' -f $p.Offset)."
            throw "Patch signature mismatch at 0x$('{0:X}' -f $p.Offset); no bytes were changed."
        }
        Write-Ok "  '$($p.Name)' signature OK."
    }
    Write-Host ''

    # --- Backup ----------------------------------------------------------- #
    $installRoot = Split-Path -Parent (Split-Path -Parent $ExePath)
    if ((Split-Path -Leaf (Split-Path -Parent $ExePath)).ToLowerInvariant() -ne 'app') {
        $installRoot = Split-Path -Parent $ExePath
    }
    $backupDir    = Join-Path $installRoot ('patcher-backups\' + $CleanSha256.Substring(0, 16))
    $backupPath   = Join-Path $backupDir 'Discord.exe'
    $manifestPath = Join-Path $backupDir 'manifest.json'

    Write-Step 'Preparing verified backup of the original EXE...'
    Write-Info "Backup location: $backupPath"
    if (Test-BackupValid -BackupPath $backupPath) {
        Write-Ok 'Existing backup is valid; reusing it.'
    } else {
        Write-Info 'Creating new backup...'
        New-VerifiedBackup -Source $ExePath -BackupPath $backupPath
        Write-Ok 'Backup created and SHA-256 verified.'
    }
    Write-Manifest -Path $manifestPath -Executable $ExePath
    Write-Ok "Backup path: $backupPath"
    Write-Host ''

    # --- Apply patches ---------------------------------------------------- #
    Write-Step 'Applying byte patches...'
    $initialSize = (Get-Item -LiteralPath $ExePath).Length
    $attempted = [System.Collections.Generic.List[hashtable]]::new()
    try {
        foreach ($p in $Patches) {
            $currentSize = (Get-Item -LiteralPath $ExePath).Length
            if ($currentSize -ne $initialSize) {
                throw 'The executable changed on disk mid-patch. Aborting.'
            }
            $attempted.Add($p)
            Write-Info ("Writing '{0}' at 0x{1:X}: {2} -> {3}" -f $p.Name, $p.Offset, (Format-HexBytes $p.Original), (Format-HexBytes $p.Replacement))
            Write-FileBytes -Path $ExePath -Offset $p.Offset -Value $p.Replacement
        }

        Write-Step 'Verifying final SHA-256...'
        $final = Get-Sha256Hex -Path $ExePath
        Write-Info "Actual:   $final"
        Write-Info "Expected: $PatchedSha256"
        if ($final -ne $PatchedSha256) {
            throw "Post-patch SHA-256 verification failed (got $final, expected $PatchedSha256)."
        }
        Write-Ok 'Final SHA-256 matches the expected patched build.'
    } catch {
        Write-Fail "Patching failed: $($_.Exception.Message)"
        Write-Step 'Rolling back changes...'
        $rollbackFailures = [System.Collections.Generic.List[string]]::new()
        try {
            $currentSize = (Get-Item -LiteralPath $ExePath).Length
            $rollbackOk = ($currentSize -eq $FileSize)
        } catch {
            $rollbackOk = $false
        }
        if ($rollbackOk) {
            for ($i = $attempted.Count - 1; $i -ge 0; $i--) {
                $p = $attempted[$i]
                try {
                    Write-FileBytes -Path $ExePath -Offset $p.Offset -Value $p.Original
                    Write-Ok "Reverted '$($p.Name)'."
                } catch {
                    $rollbackFailures.Add("$($p.Name): $($_.Exception.Message)")
                    Write-Fail "Could not revert '$($p.Name)': $($_.Exception.Message)"
                }
            }
        } else {
            $rollbackFailures.Add('executable size changed; rollback skipped to avoid corruption')
            Write-Fail 'Executable size changed; rollback skipped to avoid corruption.'
        }
        if ($rollbackFailures.Count -gt 0) {
            throw "Patch failed and rollback was incomplete: $($rollbackFailures -join '; ')"
        }
        throw
    }

    return @{
        Changed       = $true
        Message       = "Fixes applied permanently."
        PatchedSha256 = $final
        BackupPath    = $backupPath
    }
}

# =========================================================================== #
# Entry point
# =========================================================================== #

if (-not $Executable) {
    $Executable = Join-Path $env:LOCALAPPDATA 'DiscordPhoenix\app\Discord.exe'
    if (-not (Test-Path -LiteralPath $Executable)) {
        $alt = Join-Path $env:LOCALAPPDATA 'Programs\DiscordPhoenix\app\Discord.exe'
        if (Test-Path -LiteralPath $alt) { $Executable = $alt }
    }
}

if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) {
    Write-Fail 'Discord Phoenix was not found.'
    Write-Info 'Usage: .\Patcher.ps1 [-Executable <path\to\app\Discord.exe>]'
    exit 2
}

try {
    $result = Invoke-Patch -ExePath $Executable
    Write-Host ''
    Write-Divider
    if ($result.Changed) {
        Write-Host '  SUCCESS' -ForegroundColor Green
        Write-Divider
        Write-Host "  $($result.Message)" -ForegroundColor Gray
        if ($result.ContainsKey('BackupPath')) {
            Write-Host "  Backup: " -NoNewline -ForegroundColor Gray
            Write-Host $result.BackupPath -ForegroundColor Cyan
        }
        Write-Divider
    } else {
        Write-Host '  ALREADY PATCHED' -ForegroundColor Yellow
        Write-Divider
        Write-Host "  $($result.Message)" -ForegroundColor Gray
        Write-Divider
    }
    exit 0
} catch {
    $msg = $_.Exception.Message
    Write-Host ''
    Write-Divider
    if ($msg -like 'Discord Phoenix is still running*' -or $msg -like 'Discord Phoenix did not exit*' -or $msg -like 'Could not terminate*') {
        Write-Host '  BLOCKED' -ForegroundColor Yellow
        Write-Divider
        Write-Host "  $msg" -ForegroundColor Gray
        Write-Divider
        exit 3
    } elseif ($msg -like 'This EXE does not match*' -or $msg -like 'Unexpected file size*' -or $msg -like 'Patch signature mismatch*') {
        Write-Host '  UNSUPPORTED BUILD' -ForegroundColor Red
        Write-Divider
        Write-Host "  $msg" -ForegroundColor Gray
        Write-Divider
        exit 4
    } elseif ($msg -like 'The backup failed*') {
        Write-Host '  BACKUP FAILED' -ForegroundColor Red
        Write-Divider
        Write-Host "  $msg" -ForegroundColor Gray
        Write-Divider
        exit 5
    } elseif ($msg -like 'User declined*' -or $msg -like 'Aborted by user*') {
        Write-Host '  CANCELLED' -ForegroundColor Yellow
        Write-Divider
        Write-Host "  $msg" -ForegroundColor Gray
        Write-Divider
        exit 6
    } else {
        Write-Host '  FAILED' -ForegroundColor Red
        Write-Divider
        Write-Host "  $msg" -ForegroundColor Gray
        Write-Divider
        exit 1
    }
}
