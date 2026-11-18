# Run EcoCast's web-first release checks locally when GitHub Actions runners are unavailable.
# Usage: pwsh -File scripts/qa-web-release.ps1 [-Offline] [-SkipWebBuild]
# Run from a clean, reviewed worktree. This script does not commit, push or deploy.
[CmdletBinding()]
param(
    [switch]$Offline,
    [switch]$SkipWebBuild,
    [switch]$SkipLiveKitTests
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$flutterRoot = Join-Path $repoRoot 'flutter'
$agentRoot = Join-Path $repoRoot 'services/livekit-background-audio'

function Invoke-Checked([string]$Description, [scriptblock]$Action) {
    Write-Host ""
    Write-Host "=== $Description ===" -ForegroundColor Cyan
    $global:LASTEXITCODE = 0
    & $Action
    if ($LASTEXITCODE -ne 0) {
        throw "$Description failed (exit code $LASTEXITCODE). No deployment was attempted."
    }
}

function Assert-MirroredFunction([string]$Name) {
    $rootPath = Join-Path $repoRoot "supabase/functions/$Name/index.ts"
    $mirrorPath = Join-Path $repoRoot "flutter/supabase/functions/$Name/index.ts"
    if (-not (Test-Path -LiteralPath $rootPath) -or -not (Test-Path -LiteralPath $mirrorPath)) {
        throw "Missing mirrored Edge Function: $Name"
    }
    $a = [System.IO.File]::ReadAllText($rootPath).Replace("`r`n", "`n")
    $b = [System.IO.File]::ReadAllText($mirrorPath).Replace("`r`n", "`n")
    if ($a -cne $b) { throw "Edge Function source mismatch: $Name" }
    Write-Host "OK: $Name mirrored files match" -ForegroundColor Green
}

try {
    foreach ($command in @('git', 'flutter', 'node')) {
        if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
            throw "Required command not found: $command"
        }
    }
    if (-not $SkipLiveKitTests -and -not (Get-Command python -ErrorAction SilentlyContinue)) {
        throw "Python is required for the LiveKit worker tests."
    }

    Push-Location $repoRoot
    try {
        Invoke-Checked 'Git revision' { git log -1 --oneline }
        Invoke-Checked 'JavaScript route/retry regression tests' {
            node --test scripts/test_web_routes.js scripts/test_audio_dispatch_retry_policy.test.mjs
        }
        foreach ($name in @(
            'livekit-token',
            'livekit-room-recording',
            'livekit-background-audio',
            'livekit-sync-participant-role',
            'finalize-live-recording',
            'rss-feed'
        )) {
            Assert-MirroredFunction $name
        }
        $rootRecovery = Join-Path $repoRoot 'supabase/functions/finalize-live-recording/recording_recovery.ts'
        $flutterRecovery = Join-Path $repoRoot 'flutter/supabase/functions/finalize-live-recording/recording_recovery.ts'
        if ((Test-Path $rootRecovery) -xor (Test-Path $flutterRecovery)) {
            throw 'Only one of the mirrored recording recovery helpers exists.'
        }
        if (Test-Path $rootRecovery) {
            $a = [System.IO.File]::ReadAllText($rootRecovery).Replace("`r`n", "`n")
            $b = [System.IO.File]::ReadAllText($flutterRecovery).Replace("`r`n", "`n")
            if ($a -cne $b) { throw 'Recording recovery helper mirror mismatch.' }
        }
    } finally {
        Pop-Location
    }

    Push-Location $flutterRoot
    try {
        if (-not $Offline) {
            Invoke-Checked 'Resolve Flutter packages' { flutter pub get }
        }
        Invoke-Checked 'Flutter static analysis' { flutter analyze --no-pub }
        Invoke-Checked 'All Flutter tests' { flutter test --no-pub }
        if (-not $SkipWebBuild) {
            Invoke-Checked 'Production Web release build' {
                flutter build web --release --no-pub --no-tree-shake-icons
            }
        }
    } finally {
        Pop-Location
    }

    if (-not $SkipLiveKitTests) {
        Push-Location $agentRoot
        try {
            Invoke-Checked 'LiveKit worker unit tests' { python -m unittest discover -v }
            Invoke-Checked 'LiveKit worker syntax check' {
                python -c "import ast, pathlib; ast.parse(pathlib.Path('agent.py').read_text(encoding='utf-8'))"
            }
        } finally {
            Pop-Location
        }
    }

    Write-Host ""
    Write-Host 'All selected local release checks passed.' -ForegroundColor Green
    Write-Host 'Browser/device audio tests and external deployment health remain separate release gates.'
} catch {
    Write-Error "EcoCast release checks failed: $_"
    exit 1
}
