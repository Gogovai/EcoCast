<#
EcoCast - local Windows/VS Code web release gate.
Run from anywhere (repo branch fix/web-profile-privacy-rpc-20261107):
  powershell -ExecutionPolicy Bypass -File .\scripts\validate_ecocast_web.ps1
  pwsh -File .\scripts\validate_ecocast_web.ps1 -CheckLiveKitAgent

No payment, Supabase secret or Play Store credentials are required.
Build reads public production Supabase fallback. Explicit SUPABASE_URL and
SUPABASE_ANON_KEY, if supplied, must BOTH be set. Never use a service_role key.
This script does not deploy, push, merge, or create cloud resources.
#>
[CmdletBinding()]
param(
  [switch]$CheckLiveKitAgent,
  [switch]$SkipWebBuild
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$flutterRoot = Join-Path $repoRoot 'flutter'
$agentRoot = Join-Path $repoRoot 'services\livekit-background-audio'

function Invoke-Checked {
  param([string]$Tool, [string[]]$Arguments)
  Write-Host ("==> {0} {1}" -f $Tool, ($Arguments -join ' ')) -ForegroundColor Cyan
  & $Tool @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw ("{0} failed with exit code {1}" -f $Tool, $LASTEXITCODE)
  }
}

Write-Host "EcoCast local validation - NO deployment or credential changes" -ForegroundColor Green
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter is not installed or is missing from PATH. Install it in VS Code first.'
}
if (-not (Get-Command dart -ErrorAction SilentlyContinue)) {
  throw 'Dart is not on PATH. Use the Dart SDK bundled with Flutter.'
}
if (-not (Test-Path (Join-Path $flutterRoot 'pubspec.yaml'))) {
  throw 'Run the script from a valid EcoCast checkout.'
}
$overrideUrl = [Environment]::GetEnvironmentVariable('SUPABASE_URL')
$overrideKey = [Environment]::GetEnvironmentVariable('SUPABASE_ANON_KEY')
if ([bool][string]::IsNullOrWhiteSpace($overrideUrl) -ne [bool][string]::IsNullOrWhiteSpace($overrideKey)) {
  throw 'SUPABASE_URL and SUPABASE_ANON_KEY must be supplied as a pair, or both left blank.'
}

Push-Location $flutterRoot
try {
  Invoke-Checked 'flutter' @('--version')
  Invoke-Checked 'flutter' @('pub', 'get')

  # Format only the files changed in this security/UX pass, not the entire
  # legacy codebase. Local formatting changes must be reviewed before commit.
  $touched = @(
    'lib\main.dart',
    'lib\core\services\app_user.dart',
    'lib\core\config\supabase_config.dart',
    'lib\features\live\widgets\live_participant_grid.dart',
    'lib\features\live\widgets\podbean_live_room_layout.dart',
    'lib\features\live\widgets\live_invite_sheet.dart',
    'lib\features\live\comments\comment_widgets.dart',
    'lib\repositories\live_host_repository.dart',
    'lib\screens\profile_screen.dart',
    'lib\screens\profile_setup_page.dart',
    'lib\features\auth\login_screen.dart',
    'lib\features\auth\register_screen.dart',
    'test\live_participant_grid_responsive_test.dart',
    'test\live_comment_bubble_overflow_test.dart',
    'test\environment_config_test.dart',
    'test\app_user_identity_test.dart',
    'test\auth_form_validation_test.dart',
    'test\profile_setup_skip_test.dart'
  )
  Invoke-Checked 'dart' (@('format') + $touched)
  Invoke-Checked 'flutter' @('analyze')
  Invoke-Checked 'flutter' @('test')

  if (-not $SkipWebBuild) {
    $defines = @('--dart-define=APP_ENV=production')
    if (-not [string]::IsNullOrWhiteSpace($overrideUrl)) {
      $defines += "--dart-define=SUPABASE_URL=$overrideUrl"
      $defines += "--dart-define=SUPABASE_ANON_KEY=$overrideKey"
    }
    $livekitUrl = [Environment]::GetEnvironmentVariable('LIVEKIT_URL')
    if (-not [string]::IsNullOrWhiteSpace($livekitUrl)) {
      $defines += "--dart-define=LIVEKIT_URL=$livekitUrl"
    }
    # Omit public key printing: avoid accidentally echoing a mistakenly
    # supplied private credential in the console log.
    Write-Host '==> flutter build web (release, production) - defines hidden' -ForegroundColor Cyan
    & flutter build web --release --no-tree-shake-icons @defines
    if ($LASTEXITCODE -ne 0) {
      throw ("flutter build web failed with exit code {0}" -f $LASTEXITCODE)
    }
  }
}
finally {
  Pop-Location
}

if ($CheckLiveKitAgent) {
  if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw 'Python is required for -CheckLiveKitAgent.'
  }
  Push-Location $agentRoot
  try {
    Invoke-Checked 'python' @('-m', 'py_compile', 'agent.py')
    Invoke-Checked 'python' @('-m', 'unittest', 'test_agent.py')
  }
  finally {
    Pop-Location
  }
}

Write-Host 'Local static, widget and selected build gates passed.' -ForegroundColor Green
Write-Host 'Still REQUIRED: real Chrome host/listener audio E2E, OAuth/login, MP3 upload, LiveKit Cloud worker, stage invite, privacy cutover, staging financial tests and review before merge.' -ForegroundColor Yellow
