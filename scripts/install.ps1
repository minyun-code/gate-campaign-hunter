[CmdletBinding()]
param(
    [string[]]$Target = @('auto'),
    [string]$HomeDir = $HOME,
    [switch]$Link,
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = $utf8NoBom

$repoRoot = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path
$skillSrc = Join-Path (Join-Path $repoRoot 'skills') 'gate-campaign-hunter'
$allHosts = @('agy', 'claude', 'codex', 'dsh', 'cursor', 'gemini', 'opencode')

function Remove-PathSafely([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        if ($item.PSIsContainer) {
            [System.IO.Directory]::Delete($item.FullName, $false)
        } else {
            [System.IO.File]::Delete($item.FullName)
        }
        return
    }
    $maxAttempts = 6
    for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
        try {
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            if (-not (Test-Path -LiteralPath $Path)) { return }
        } catch {
            if ($attempt -eq $maxAttempts) { throw }
            Start-Sleep -Milliseconds (150 * $attempt)
        }
    }
}

function Ensure-Directory([string]$DirPath) {
    if (-not (Test-Path -LiteralPath $DirPath)) {
        New-Item -ItemType Directory -Path $DirPath -Force | Out-Null
    }
}

function Copy-DirectoryClean([string]$Source, [string]$Destination) {
    Ensure-Directory -DirPath $Destination
    foreach ($it in (Get-ChildItem -LiteralPath $Source -Force)) {
        if ($it.Name -eq '__pycache__' -or $it.Name -eq 'local.config.json') { continue }
        $dstPath = Join-Path $Destination $it.Name
        if ($it.PSIsContainer) {
            Copy-DirectoryClean -Source $it.FullName -Destination $dstPath
        } else {
            Copy-Item -LiteralPath $it.FullName -Destination $dstPath -Force
        }
    }
}

function Get-DetectedHosts([string]$ResolvedHome) {
    $found = [System.Collections.Generic.List[string]]::new()
    if (Test-Path -LiteralPath (Join-Path (Join-Path $ResolvedHome '.gemini') 'config')) { $found.Add('agy') }
    if (Test-Path -LiteralPath (Join-Path $ResolvedHome '.claude')) { $found.Add('claude') }
    if (Test-Path -LiteralPath (Join-Path $ResolvedHome '.codex')) { $found.Add('codex') }
    if (Test-Path -LiteralPath (Join-Path $ResolvedHome '.dsh')) { $found.Add('dsh') }
    if (Test-Path -LiteralPath (Join-Path $ResolvedHome '.cursor')) { $found.Add('cursor') }
    $geminiDir = Join-Path $ResolvedHome '.gemini'
    if (
        (Test-Path -LiteralPath (Join-Path $geminiDir 'settings.json')) -or
        (Test-Path -LiteralPath (Join-Path $geminiDir 'GEMINI.md')) -or
        (Test-Path -LiteralPath (Join-Path $geminiDir 'skills'))
    ) {
        $found.Add('gemini')
    }
    if (Test-Path -LiteralPath (Join-Path (Join-Path $ResolvedHome '.config') 'opencode')) { $found.Add('opencode') }
    return @($found)
}

function Resolve-TargetHosts([string[]]$RawTargets, [string]$ResolvedHome) {
    $flat = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $RawTargets) {
        if ([string]::IsNullOrWhiteSpace($entry)) { continue }
        foreach ($part in ($entry -split ',')) {
            $norm = $part.Trim().ToLowerInvariant()
            if ($norm) { $flat.Add($norm) }
        }
    }

    $valid = @('auto', 'detected', 'all') + $allHosts
    foreach ($t in $flat) {
        if ($valid -notcontains $t) {
            throw "Invalid -Target '$t'. Allowed: auto, detected, all, $($allHosts -join ', ')."
        }
    }

    if ($flat.Contains('all')) { return $allHosts }

    if ($flat.Contains('detected')) {
        $detected = Get-DetectedHosts -ResolvedHome $ResolvedHome
        if ($detected.Count -eq 0) {
            throw "No supported agent directories detected under $ResolvedHome. Specify -Target <host> or -Target all."
        }
        return $detected
    }

    if ($flat.Count -eq 0 -or $flat.Contains('auto')) {
        $envHosts = [System.Collections.Generic.List[string]]::new()
        if ($env:ANTIGRAVITY_LS_ADDRESS -or $env:ANTIGRAVITY_CSRF_TOKEN) { $envHosts.Add('agy') }
        if ($env:CLAUDECODE -or $env:CLAUDE_CODE_ENTRYPOINT) { $envHosts.Add('claude') }
        if ($env:CODEX_THREAD_ID -or $env:CODEX_SANDBOX) { $envHosts.Add('codex') }
        if ($env:DSH_PERMISSION_MODE -or $env:DSH_PROFILE -or $env:DSH_SESSION_ID) { $envHosts.Add('dsh') }
        if ($env:CURSOR_TRACE_ID) { $envHosts.Add('cursor') }
        if ($env:GEMINI_CLI) { $envHosts.Add('gemini') }
        if ($env:OPENCODE) { $envHosts.Add('opencode') }

        if ($envHosts.Count -eq 1) {
            Write-Host "[gate-campaign-hunter] Auto-detected active host: $($envHosts[0])" -ForegroundColor Cyan
            return @($envHosts[0])
        }

        $detected = Get-DetectedHosts -ResolvedHome $ResolvedHome
        if ($detected.Count -eq 1) {
            Write-Host "[gate-campaign-hunter] Auto-detected single installed host: $($detected[0])" -ForegroundColor Cyan
            return @($detected[0])
        }
        if ($detected.Count -gt 1) {
            [Console]::Error.WriteLine("[gate-campaign-hunter] Multiple hosts detected ($($detected -join ', ')). Re-run with -Target <host>, -Target detected, or -Target all.")
            exit 2
        }

        [Console]::Error.WriteLine("[gate-campaign-hunter] Could not auto-detect target host under $ResolvedHome. Specify -Target <host> or -Target all.")
        exit 2
    }

    $dedup = [System.Collections.Generic.List[string]]::new()
    foreach ($t in $flat) {
        if (-not $dedup.Contains($t)) { $dedup.Add($t) }
    }
    return @($dedup)
}

function Get-SkillDestination([string]$HostName, [string]$ResolvedHome) {
    switch ($HostName) {
        'claude'   { return Join-Path (Join-Path (Join-Path $ResolvedHome '.claude') 'skills') 'gate-campaign-hunter' }
        'codex'    { return Join-Path (Join-Path (Join-Path $ResolvedHome '.codex') 'skills') 'gate-campaign-hunter' }
        'dsh'      { return Join-Path (Join-Path (Join-Path $ResolvedHome '.dsh') 'skills') 'gate-campaign-hunter' }
        'cursor'   { return Join-Path (Join-Path (Join-Path $ResolvedHome '.cursor') 'skills') 'gate-campaign-hunter' }
        'gemini'   { return Join-Path (Join-Path (Join-Path $ResolvedHome '.gemini') 'skills') 'gate-campaign-hunter' }
        'opencode' { return Join-Path (Join-Path (Join-Path (Join-Path $ResolvedHome '.config') 'opencode') 'skills') 'gate-campaign-hunter' }
        default    { throw "Unsupported skill host: $HostName" }
    }
}

function Install-Agy([string]$ResolvedHome) {
    $pluginsRoot = Join-Path (Join-Path (Join-Path $ResolvedHome '.gemini') 'config') 'plugins'
    $destPlugin = Join-Path $pluginsRoot 'gate-campaign-hunter'
    Ensure-Directory -DirPath $pluginsRoot

    if ($Link) {
        Remove-PathSafely -Path $destPlugin
        New-Item -ItemType Junction -Path $destPlugin -Target $repoRoot | Out-Null
        Write-Host "[AGY] Linked plugin -> $destPlugin (junction to $repoRoot)" -ForegroundColor Green
        return
    }

    if ((Test-Path -LiteralPath $destPlugin) -and ((Get-Item -LiteralPath $destPlugin -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
        Remove-PathSafely -Path $destPlugin
    }
    Ensure-Directory -DirPath $destPlugin
    Copy-Item -LiteralPath (Join-Path $repoRoot 'plugin.json') -Destination (Join-Path $destPlugin 'plugin.json') -Force
    Copy-Item -LiteralPath (Join-Path $repoRoot 'README.md') -Destination (Join-Path $destPlugin 'README.md') -Force
    Copy-DirectoryClean -Source (Join-Path $repoRoot 'skills') -Destination (Join-Path $destPlugin 'skills')
    $assetsSrc = Join-Path $repoRoot 'assets'
    if (Test-Path -LiteralPath $assetsSrc) {
        Copy-DirectoryClean -Source $assetsSrc -Destination (Join-Path $destPlugin 'assets')
    }
    Write-Host "[AGY] Installed plugin -> $destPlugin" -ForegroundColor Green
}

function Uninstall-Agy([string]$ResolvedHome) {
    $destPlugin = Join-Path (Join-Path (Join-Path (Join-Path $ResolvedHome '.gemini') 'config') 'plugins') 'gate-campaign-hunter'
    if (Test-Path -LiteralPath $destPlugin) {
        Remove-PathSafely -Path $destPlugin
        Write-Host "[AGY] Removed plugin: $destPlugin" -ForegroundColor Yellow
    } else {
        Write-Host "[AGY] Not installed: $destPlugin" -ForegroundColor DarkGray
    }
}

function Install-SkillHost([string]$HostName, [string]$ResolvedHome) {
    $destSkill = Get-SkillDestination -HostName $HostName -ResolvedHome $ResolvedHome
    Ensure-Directory -DirPath (Split-Path -Parent $destSkill)

    if ($Link) {
        Remove-PathSafely -Path $destSkill
        New-Item -ItemType Junction -Path $destSkill -Target $skillSrc | Out-Null
        Write-Host "[$HostName] Linked skill -> $destSkill (junction to $skillSrc)" -ForegroundColor Green
        return
    }

    if ((Test-Path -LiteralPath $destSkill) -and ((Get-Item -LiteralPath $destSkill -Force).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
        Remove-PathSafely -Path $destSkill
    }
    Copy-DirectoryClean -Source $skillSrc -Destination $destSkill
    Write-Host "[$HostName] Installed skill -> $destSkill" -ForegroundColor Green
}

function Uninstall-SkillHost([string]$HostName, [string]$ResolvedHome) {
    $destSkill = Get-SkillDestination -HostName $HostName -ResolvedHome $ResolvedHome
    if (Test-Path -LiteralPath $destSkill) {
        Remove-PathSafely -Path $destSkill
        Write-Host "[$HostName] Removed skill: $destSkill" -ForegroundColor Yellow
    } else {
        Write-Host "[$HostName] Not installed: $destSkill" -ForegroundColor DarkGray
    }
}

$resolvedHome = if (Test-Path -LiteralPath $HomeDir) { (Resolve-Path -LiteralPath $HomeDir).Path } else { $HomeDir }
$targets = Resolve-TargetHosts -RawTargets $Target -ResolvedHome $resolvedHome

foreach ($t in $targets) {
    if ($Uninstall) {
        if ($t -eq 'agy') { Uninstall-Agy -ResolvedHome $resolvedHome }
        else { Uninstall-SkillHost -HostName $t -ResolvedHome $resolvedHome }
    } else {
        if ($t -eq 'agy') { Install-Agy -ResolvedHome $resolvedHome }
        else { Install-SkillHost -HostName $t -ResolvedHome $resolvedHome }
    }
}
