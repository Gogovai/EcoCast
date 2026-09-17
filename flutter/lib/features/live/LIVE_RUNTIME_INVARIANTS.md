# Live runtime invariants

- Production live audio uses the configured LiveKit transport; simulated transport is limited to unconfigured test/demo environments.
- Production live-room state is sourced from Supabase realtime and RPCs.
- Listener rooms render from the resolved live-room row before transport work completes.
- Recording finalization stores the real audio asset before creator metadata publishing.
- Flutter desktop scaffolding includes Windows support and CI validates the Windows release build.
