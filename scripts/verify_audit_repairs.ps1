# EcoCast web-first audit validation. Read-only to GitHub/master and backend.
# Android only runs if explicitly requested with -IncludeAndroid.
# Creates an independent worktree; original local modifications remain intact.
param(
  [string]$RepoPath = "D:\Projects\EcoCast",
  [switch]$IncludeAndroid,
  [switch]$SkipWorker,
  [switch]$CommitAndPushLockfile
)
$ErrorActionPreference = "Stop"
$branch = "fix/general-audit-security-release-20261109"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$root = Join-Path (Split-Path $RepoPath -Parent) ("EcoCast-AuditQA-" + $stamp)
function Check-Exit([string]$task) {
  if ($LASTEXITCODE -ne 0) { throw "$task failed with exit code $LASTEXITCODE. Test checkout remains at $root" }
}
Set-Location $RepoPath
git fetch origin
Check-Exit "Git fetch"
git worktree add --detach $root "origin/$branch"
Check-Exit "Create independent QA worktree"
Set-Location $root
foreach ($source in @("index.ts", "recording_recovery.ts")) {
  $one = Get-FileHash "supabase\functions\finalize-live-recording\$source" -Algorithm SHA256
  $two = Get-FileHash "flutter\supabase\functions\finalize-live-recording\$source" -Algorithm SHA256
  if ($one.Hash -ne $two.Hash) { throw "Two recording-finalizer $source sources differ." }
}
Write-Host "Canonical and mirrored recording finalizers match." -ForegroundColor Green
npm exec --yes --package=deno@2.9.6 -- deno check --no-lock supabase/functions/finalize-live-recording/index.ts flutter/supabase/functions/finalize-live-recording/index.ts
Check-Exit "Recording finalizer TypeScript checks"
npm exec --yes --package=deno@2.9.6 -- deno test --node-modules-dir=none --no-lock supabase/functions/finalize-live-recording/recording_recovery_test.ts
Check-Exit "Recording recovery behavior"
node --check flutter/tool/generate_web_associations.mjs
Check-Exit "Mobile link generator syntax"
node --check flutter/web/firebase-messaging-sw.js
Check-Exit "Web push worker syntax"
node --test scripts/test_firebase_messaging_worker.cjs
Check-Exit "Web push notification behavior"
Set-Location (Join-Path $root "flutter")
flutter pub get
Check-Exit "Flutter pub get"
flutter analyze
Check-Exit "Flutter analysis"
flutter test
Check-Exit "Complete Flutter test suite"
flutter build web --release --no-tree-shake-icons --dart-define=APP_ENV=production
Check-Exit "Flutter web release build"
if ($IncludeAndroid) {
  flutter build apk --debug
  Check-Exit "Flutter Android debug APK build"
}
if (-not $SkipWorker) {
  Set-Location (Join-Path $root "services\livekit-background-audio")
  python -m unittest test_agent.py
  Check-Exit "LiveKit worker unit tests"
}
Set-Location $root
Write-Host "Review changed dependency lockfile below (DO NOT discard):" -ForegroundColor Yellow
git status --short
git diff -- flutter/pubspec.lock

# Explicit opt-in: commit and fast-forward push only the generated lockfile,
# only after web analysis, tests and release compilation all passed.
if ($CommitAndPushLockfile) {
  $expectedHead = (& git rev-parse "origin/$branch").Trim()
  $actualHead = (& git rev-parse HEAD).Trim()
  if ($expectedHead -ne $actualHead) {
    throw "Repair branch moved since QA began. Fetch and retest before pushing."
  }
  git add -- flutter/pubspec.lock
  Check-Exit "Stage generated Flutter lockfile"
  git diff --cached --check
  Check-Exit "Check staged lockfile whitespace"
  git diff --cached --quiet -- flutter/pubspec.lock
  if ($LASTEXITCODE -eq 1) {
    git commit -m "Lock Flutter web dependencies from verified QA run"
    Check-Exit "Commit dependency lockfile"
    git push origin "HEAD:refs/heads/$branch"
    Check-Exit "Fast-forward push lockfile into repair branch"
    Write-Host "PR repair branch now has the tested lockfile." -ForegroundColor Green
  } elseif ($LASTEXITCODE -eq 0) {
    Write-Host "Flutter dependency lockfile is already current." -ForegroundColor Green
  } else {
    throw "Unable to inspect dependency lockfile."
  }
}
Write-Host "Automated web QA completed. Follow browser and real-service test plan." -ForegroundColor Green
Write-Host "Independent QA checkout: $root" -ForegroundColor Cyan
