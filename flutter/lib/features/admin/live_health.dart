import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/config/supabase_config.dart';
import '../../core/theme/app_colors.dart';

class RoomHealth {
  RoomHealth(this.data);
  final Map<String, dynamic> data;
  int number(String key) => (data[key] as num?)?.toInt() ?? 0;
  String get title => (data['title'] as String?)?.trim().isNotEmpty == true
      ? data['title'] as String
      : 'Untitled live';
  bool get late => number('heartbeat') >= 90;
  bool get problem =>
      late ||
      number('errors') > 0 ||
      number('mic_errors') > 0 ||
      number('weak') > 0 ||
      data['host_state'] == 'connecting';
  String get label => late
      ? 'Host overdue'
      : problem
      ? 'Check audio'
      : data['host_state'] != 'connected'
      ? 'Awaiting host data'
      : 'Host connected';
}

class LiveHealth extends StatefulWidget {
  const LiveHealth({super.key});
  @override
  State<LiveHealth> createState() => _LiveHealthState();
}

class _LiveHealthState extends State<LiveHealth> with WidgetsBindingObserver {
  List<RoomHealth>? rooms;
  Timer? timer;
  bool busy = false, stale = false;
  int latency = 0;
  DateTime? checked;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true)
        unawaited(refresh());
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true)
      unawaited(refresh());
  }

  Future<void> refresh() async {
    if (busy || !mounted) return;
    setState(() => busy = true);
    final watch = Stopwatch()..start();
    try {
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) throw StateError('Offline');
      final result = await client
          .rpc('admin_room_health')
          .timeout(const Duration(seconds: 8));
      final items = (result as List)
          .map((v) => RoomHealth(Map<String, dynamic>.from(v as Map)))
          .toList();
      items.sort((a, b) => (b.problem ? 1 : 0).compareTo(a.problem ? 1 : 0));
      if (!mounted) return;
      rooms = items;
      latency = watch.elapsedMilliseconds;
      checked = DateTime.now();
      stale = false;
    } catch (_) {
      stale = true;
      rooms = null;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = rooms;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 16),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor.withValues(alpha: .3)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.monitor_heart_outlined,
                size: 21,
                color: AppColors.evergreen,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Live room health',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              IconButton(
                tooltip: 'Refresh room health',
                onPressed: busy ? null : refresh,
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          if (stale)
            const Text('Health check unavailable. Tap refresh to retry.')
          else if (data == null)
            const LinearProgressIndicator(minHeight: 2)
          else ...[
            Text(
              'Updated ${TimeOfDay.fromDateTime(checked!).format(context)}  ·  Server round trip ${latency} ms',
              style: theme.textTheme.bodySmall,
            ),
            if (data.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('No live rooms right now.'),
              ),
            for (final room in data) LiveHealthRow(room: room),
            if (data.isNotEmpty)
              Text(
                'Updates every 30 seconds. Audio reports cover the last 100 seconds. Retries count attempts since joining on reporting devices.',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ],
      ),
    );
  }
}

class LiveHealthRow extends StatelessWidget {
  const LiveHealthRow({super.key, required this.room});
  final RoomHealth room;
  @override
  Widget build(BuildContext context) {
    final n = room.number;
    final style = Theme.of(context).textTheme;
    final color = room.problem
        ? Theme.of(context).colorScheme.error
        : room.data['host_state'] == 'connected'
        ? AppColors.evergreen
        : style.bodySmall?.color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Text(
          room.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 5),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(
              room.label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
            Text("Heartbeat ${n('heartbeat')}s ago", style: style.bodySmall),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            Text("${n('listeners')} listeners"),
            Text("${n('stage')} guests on stage"),
            if (n('samples') > 0) ...[
              Text("${n('connected')}/${n('samples')} connected"),
              Text("${n('publishing')} live mics"),
              Text("${n('weak')} weak connections"),
              Text("${n('errors')} audio issues"),
              Text("${n('mic_errors')} mic issues"),
              Text("${n('retries')} retries"),
            ] else
              const Text('No recent device reports'),
          ],
        ),
        if (room.data['host_mic'] != null)
          Text("Host mic · ${room.data['host_mic']}", style: style.bodySmall),
        const SizedBox(height: 14),
      ],
    );
  }
}
