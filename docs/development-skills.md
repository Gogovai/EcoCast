# Repository-local development skills

Nine selected free, open-source skills were installed on 2026-11-09 from the upstream maintainers. The existing frontend-design, brand-guidelines, and Sleek skills were preserved. Selection favors the Flutter application, local browser verification, Supabase/Postgres, and security review; it is a curated set, not a ranking of every skill online.

| Skill | Upstream | Pinned commit | License |
| --- | --- | --- | --- |
| flutter-apply-architecture-best-practices | [flutter/agent-plugins](https://github.com/flutter/agent-plugins/tree/b7d5a0be4195b82fe073620fb52f594b0809eacf/skills/flutter-apply-architecture-best-practices) | `b7d5a0be4195b82fe073620fb52f594b0809eacf` | BSD-3-Clause |
| flutter-build-responsive-layout | [flutter/agent-plugins](https://github.com/flutter/agent-plugins/tree/b7d5a0be4195b82fe073620fb52f594b0809eacf/skills/flutter-build-responsive-layout) | `b7d5a0be4195b82fe073620fb52f594b0809eacf` | BSD-3-Clause |
| flutter-fix-layout-issues | [flutter/agent-plugins](https://github.com/flutter/agent-plugins/tree/b7d5a0be4195b82fe073620fb52f594b0809eacf/skills/flutter-fix-layout-issues) | `b7d5a0be4195b82fe073620fb52f594b0809eacf` | BSD-3-Clause |
| flutter-add-widget-test | [flutter/agent-plugins](https://github.com/flutter/agent-plugins/tree/b7d5a0be4195b82fe073620fb52f594b0809eacf/skills/flutter-add-widget-test) | `b7d5a0be4195b82fe073620fb52f594b0809eacf` | BSD-3-Clause |
| webapp-testing | [anthropics/skills](https://github.com/anthropics/skills/tree/2c5958ecac7cee2b583967a2c4981d0f4a75c579/skills/webapp-testing) | `2c5958ecac7cee2b583967a2c4981d0f4a75c579` | Apache-2.0 |
| supabase | [supabase/agent-skills](https://github.com/supabase/agent-skills/tree/c9be0e931b7930f7d02126d04774d904c381e7d7/skills/supabase) | `c9be0e931b7930f7d02126d04774d904c381e7d7` | MIT |
| supabase-postgres-best-practices | [supabase/agent-skills](https://github.com/supabase/agent-skills/tree/c9be0e931b7930f7d02126d04774d904c381e7d7/skills/supabase-postgres-best-practices) | `c9be0e931b7930f7d02126d04774d904c381e7d7` | MIT |
| sharp-edges | [trailofbits/skills](https://github.com/trailofbits/skills/tree/e4dd0bb5b15535f7c5a0834187dffba6ac37e4ff/plugins/sharp-edges/skills/sharp-edges) | `e4dd0bb5b15535f7c5a0834187dffba6ac37e4ff` | CC-BY-SA-4.0 |
| differential-review | [trailofbits/skills](https://github.com/trailofbits/skills/tree/e4dd0bb5b15535f7c5a0834187dffba6ac37e4ff/plugins/differential-review/skills/differential-review) | `e4dd0bb5b15535f7c5a0834187dffba6ac37e4ff` | CC-BY-SA-4.0 |

## Scope and cost

The instruction files and bundled helpers are free to use under their included licenses. External services mentioned in instructions can have separate accounts, fees, or quotas. Installation does not activate subscriptions, cloud resources, API calls, or background processes. The pre-existing Sleek API uses credits; it was not invoked or treated as a free service. No global or home-directory skills were installed.

## Provenance and review

`.agents/skills-provenance.json` records immutable source URLs, commits, licenses, and SHA-256 hashes for every installed file. The tree digest hashes sorted `relative_path + NUL + file_sha256 + newline` records. Upstream file contents are preserved; root licenses were copied as `LICENSE.upstream` when the skill lacked a bundled license. The existing `skills-lock.json` is unchanged because these manually pinned installs have a separate integrity manifest.

Selected directories were inspected for symlinks, executables, install hooks, network clients, dynamic evaluation, and shell/process invocation. The Anthropic browser helper launches explicitly supplied local server commands; this is documented behavior, not an installation hook, and no helper was executed during installation. Security references contain intentionally unsafe example snippets; those are educational text, not code to run. Referenced Markdown and helpers were copied with each selected skill, rather than installing whole catalogs. No source repository hooks or installers were run.

Trail of Bits materials retain attribution and the CC-BY-SA-4.0 license. Redistributed adaptations of those skill materials must retain that license and attribution. This provenance document does not change the application license.

## Updating

Review the upstream diff and license before replacing a skill. Pin the new commit, copy the selected directory and license, and regenerate the per-file and tree hashes. Do not silently follow a moving branch.
