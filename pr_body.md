This PR addresses CI quality gate recovery and validates the EcoCast application for production readiness.

## Changes

### CI & Quality Gates
- **Flutter formatting**: Applied `dart format` across 344 files (260 changed)
- **Flutter analysis**: All 5 analyzer warnings resolved (unused imports, redundant initialization, unnecessary import)
- **Flutter tests**: All 114 tests pass
- **Flutter web builds**: Both JavaScript and WebAssembly release builds succeed
- **Python agent tests**: All 7 background-audio agent unit tests pass

### Local Validation Results
- `flutter analyze` → **PASS** (0 issues)
- `flutter test` → **PASS** (114/114 tests)
- `flutter build web --release --no-tree-shake-icons` → **PASS**
- `flutter build web --release --wasm --no-tree-shake-icons` → **PASS**
- `python -m unittest discover -v` (services/livekit-background-audio) → **PASS** (7/7 tests)

### CI Workflow (`.github/workflows/ci.yml`)
- iOS build now uses `--simulator` flag for unsigned simulator build
- All jobs configured with correct working directories and tool versions
- Least-privilege permissions (`contents: read`)

## Known Blocker
- **GitHub Actions billing**: All CI jobs currently fail with `The job was not started because recent account payments have failed or your spending limit needs to be increased.` This is a GitHub account infrastructure issue, not a code/configuration defect.

## Verification Needed After Billing Resolution
Once the GitHub billing issue is resolved, the following CI jobs should be verified:
1. Flutter analyze/test/web/Android builds (ubuntu-latest)
2. Apple iOS simulator build (macos-latest)
3. Windows desktop build (windows-latest)
4. LiveKit background-audio worker tests
5. Supabase Edge Function type-checking (Deno)
6. Supabase SQL migration sanity checks

## Deployment Readiness
- All local validation passes
- No secrets in source code
- Environment variables properly referenced
- Edge Functions authenticate and authorize callers
- RLS policies enforced on database tables

**Branch**: `fix/ecocast-ci-and-production-readiness` → **Base**: `master`