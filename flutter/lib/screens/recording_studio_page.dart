import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';

class RecordingStudioPage extends StatefulWidget {
  const RecordingStudioPage({super.key});

  @override
  State<RecordingStudioPage> createState() => _RecordingStudioPageState();
}

class _RecordingStudioPageState extends State<RecordingStudioPage>
    with SingleTickerProviderStateMixin {
  bool _isRecording = false;
  bool _isPaused = false;
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  /// Remote guests on the current take (§34 remote group recording). The
  /// host always appears first; each guest carries a live mic state so the
  /// strip can show who is talking.
  final List<RecordingGuest> _guests = [RecordingGuest.host()];
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _startRecording() {
    setState(() {
      _isRecording = true;
      _isPaused = false;
      _elapsed = Duration.zero;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_isPaused) {
        setState(() => _elapsed += const Duration(seconds: 1));
      }
    });
  }

  void _pauseRecording() {
    setState(() => _isPaused = !_isPaused);
  }

  void _stopRecording() {
    _timer?.cancel();
    setState(() {
      _isRecording = false;
      _isPaused = false;
    });
    _showSaveDialog();
  }

  Future<void> _inviteGuests() async {
    if (!_isRecording) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Start recording to bring guests on air.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final invited = await showModalBottomSheet<RecordingGuest>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _InviteGuestSheet(existing: _guests),
    );
    if (invited == null || !mounted) return;
    setState(() => _guests.add(invited));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${invited.name} joined the recording.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _toggleGuestMic(String id) {
    final index = _guests.indexWhere((g) => g.id == id);
    if (index <= 0) return; // the host's own mic is the main control
    setState(() => _guests[index] = _guests[index].copyWith(
          muted: !_guests[index].muted,
        ));
  }

  void _removeGuest(String id) {
    setState(() => _guests.removeWhere((g) => g.id == id && !g.isHost));
  }

  void _showSaveDialog() {
    final titleController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Recording'),
        content: TextField(
          controller: titleController,
          decoration: const InputDecoration(
            hintText: 'Episode title',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Recording saved as "${titleController.text}"'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Recording Studio'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
        actions: [
          // Remote group recording — invite guests onto the take (§34).
          IconButton(
            tooltip: 'Invite guests',
            icon: Badge(
              isLabelVisible: _guests.length > 1,
              label: Text('${_guests.length - 1}'),
              child: const Icon(Icons.group_add_outlined),
            ),
            onPressed: _inviteGuests,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 40),
              // Recording indicator
              AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _isRecording ? _pulseAnimation.value : 1.0,
                    child: child,
                  );
                },
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isRecording
                        ? AppColors.red.withValues(alpha: 0.1)
                        : AppColors.surfaceSubtle,
                    border: Border.all(
                      color: _isRecording ? AppColors.red : AppColors.border,
                      width: 3,
                    ),
                  ),
                  child: Center(
                    child: _isRecording
                        ? Icon(
                            _isPaused ? Icons.mic_off : Icons.mic,
                            size: 64,
                            color: AppColors.red,
                          )
                        : Icon(
                            Icons.mic,
                            size: 64,
                            color: AppColors.textDim,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              // Timer
              Text(
                _formatDuration(_elapsed),
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 48,
                  fontWeight: FontWeight.w800,
                  color: _isRecording ? AppColors.red : AppColors.textPrimary,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isRecording
                    ? (_isPaused ? 'Paused' : 'Recording...')
                    : 'Tap to start recording',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.textTertiary,
                ),
              ),
              const Spacer(),
              // Controls
              if (!_isRecording)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _startRecording,
                    icon: const Icon(Icons.mic),
                    label: const Text('Start Recording'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.red,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _stopRecording,
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.red,
                          side: BorderSide(color: AppColors.red),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _pauseRecording,
                        icon: Icon(_isPaused ? Icons.play_arrow : Icons.pause),
                        label: Text(_isPaused ? 'Resume' : 'Pause'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 32),
              // Background music hint
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Row(
                  children: [
                    Icon(Icons.music_note, color: AppColors.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Background Music',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Add ambient music to your recording',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: AppColors.textDim),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _GuestStrip(
                guests: _guests,
                onInvite: _inviteGuests,
                onToggleMic: _toggleGuestMic,
                onRemove: _removeGuest,
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// A remote participant in the current recording take.
@immutable
class RecordingGuest {
  const RecordingGuest({
    required this.id,
    required this.name,
    this.isHost = false,
    this.muted = false,
  });

  factory RecordingGuest.host() =>
      const RecordingGuest(id: 'host', name: 'You', isHost: true);

  final String id;
  final String name;
  final bool isHost;
  final bool muted;

  RecordingGuest copyWith({bool? muted}) => RecordingGuest(
        id: id,
        name: name,
        isHost: isHost,
        muted: muted ?? this.muted,
      );
}

class _GuestStrip extends StatelessWidget {
  const _GuestStrip({
    required this.guests,
    required this.onInvite,
    required this.onToggleMic,
    required this.onRemove,
  });

  final List<RecordingGuest> guests;
  final VoidCallback onInvite;
  final ValueChanged<String> onToggleMic;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.groups_rounded, size: 18, color: AppColors.accent),
              const SizedBox(width: 8),
              Text(
                'Guests (${guests.length - 1})',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onInvite,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Invite'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (guests.length == 1)
            Text(
              'Recording solo. Invite a remote guest to record together.',
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final guest in guests)
                  _GuestChip(
                    guest: guest,
                    onToggleMic: () => onToggleMic(guest.id),
                    onRemove: () => onRemove(guest.id),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _GuestChip extends StatelessWidget {
  const _GuestChip({
    required this.guest,
    required this.onToggleMic,
    required this.onRemove,
  });

  final RecordingGuest guest;
  final VoidCallback onToggleMic;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            guest.muted ? Icons.mic_off : Icons.mic,
            size: 14,
            color: guest.muted ? AppColors.textDim : AppColors.accent,
          ),
          const SizedBox(width: 6),
          Text(
            guest.isHost ? '${guest.name} (host)' : guest.name,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (!guest.isHost) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: onToggleMic,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  guest.muted ? Icons.volume_off : Icons.volume_up,
                  size: 14,
                  color: AppColors.textTertiary,
                ),
              ),
            ),
            GestureDetector(
              onTap: onRemove,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: AppColors.textTertiary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Picks a guest to invite. Uses the app's demo roster so the flow is
/// exercisable without a follow graph query.
class _InviteGuestSheet extends StatelessWidget {
  const _InviteGuestSheet({required this.existing});

  final List<RecordingGuest> existing;

  static const List<({String id, String name, String handle})> _roster = [
    (id: 'g-1', name: 'Priya Nair', handle: '@priyaontape'),
    (id: 'g-2', name: 'Marcus Vale', handle: '@marcusvale'),
    (id: 'g-3', name: 'Sana Iqbal', handle: '@sanatalks'),
    (id: 'g-4', name: 'Dev Okafor', handle: '@devokafor'),
    (id: 'g-5', name: 'Lena Fischer', handle: '@lenafischer'),
  ];

  @override
  Widget build(BuildContext context) {
    final taken = existing.map((g) => g.id).toSet();
    final available = _roster.where((r) => !taken.contains(r.id)).toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Text(
              'Invite a guest',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'They join the take in real time and can be muted here.',
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
            ),
            const SizedBox(height: 8),
            if (available.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Everyone you follow is already on this take.',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: available.length,
                  itemBuilder: (context, i) {
                    final person = available[i];
                    return ListTile(
                      leading: const Icon(
                        Icons.person_outline,
                        color: AppColors.textSecondary,
                      ),
                      title: Text(
                        person.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        person.handle,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textTertiary,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.add_circle_outline,
                        color: AppColors.accent,
                      ),
                      onTap: () => Navigator.of(context).pop(
                        RecordingGuest(id: person.id, name: person.name),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
