

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_colors.dart'
    if (dart.library.js) '../../../core/theme/app_colors.dart';
import '../creator/design_tokens.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../live_host_provider.dart'
    if (dart.library.js) '../live_host_provider.dart';
import '../live_music_file.dart';
import 'solid_panel.dart';

/// Opens the background music control sheet for a live room host.
void showBackgroundMusicSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const BackgroundMusicSheet(),
  );
}

class BackgroundMusicSheet extends ConsumerStatefulWidget {
  const BackgroundMusicSheet({super.key});

  @override
  ConsumerState<BackgroundMusicSheet> createState() =>
      _BackgroundMusicSheetState();
}

class _BackgroundMusicSheetState extends ConsumerState<BackgroundMusicSheet> {
  double? _volume;
  int _percent = 0;
  bool _isUploading = false;

  String? _customTrackName;
  String? _pendingTrackUrl;

  /// Uploads a track and publishes its URL and controls to the live room.
  Future<void> _uploadTrack() async {
    if (_isUploading) return;
    setState(() => _isUploading = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [liveMusicFileTypes],
      );
      if (file == null || !mounted) return;
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) throw StateError('No connection.');
      final hostController = ref.read(liveHostProvider.notifier);
      final id = hostController.activeRoomId;
      final url = await uploadLiveTrack(client,id,file,
          () => mounted && hostController.activeRoomId == id && ref.read(liveHostProvider).host?.isLive == true,
          (percent) => setState(() => _percent = percent));
      rememberLiveMusicName(url, file.name);
      if (!mounted) return;
      // The object is already uploaded; preserve its URL before asking the
      // independent LiveKit worker to start broadcasting the audio.
      if (mounted) {
        setState(() {
          _pendingTrackUrl = url;
          _customTrackName = file.name;
        });
      }
      final host = ref.read(liveHostProvider).host;
      await _setRoomAudio(
        url: url,
        volume: host?.backgroundAudioVolume ?? _volume ?? 0.35,
        isPlaying: true,
      );

      if (!mounted) return;
      setState(() => _pendingTrackUrl = null);
    } catch (error) {
      debugPrint('[bg_music] upload failed: $error');
      if (mounted) _toast(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _retryPendingTrack() async {
    final url = _pendingTrackUrl;
    if (_isUploading || url == null) return;
    setState(() => _isUploading = true);
    try {
      final host = ref.read(liveHostProvider).host;
      await _setRoomAudio(
        url: url,
        volume: host?.backgroundAudioVolume ?? _volume ?? 0.35,
        isPlaying: true,
      );
      if (mounted) {
        setState(() => _pendingTrackUrl = null);
        _toast('Music playback started for the room.');
      }
    } catch (error) {
      debugPrint('[bg_music] retry playback failed: $error');
      if (mounted) _toast(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String _friendlyError(Object error) {
    if(error is FormatException && error.message.startsWith('Select audio')) return 'Choose an audio file up to 500 MB.';
    debugPrint('[live_room] action failed: $error');
    return 'Something went wrong. Please try again.';
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _setRoomAudio({
    required String? url,
    required double volume,
    required bool isPlaying,
  }) async {
    // Other live controls use a single-flight guard. If we call while busy
    // it silently does nothing; that used to look like a successful upload.
    for (var retry = 0; retry < 100; retry++) {
      if (!mounted) return;
      if (!ref.read(liveHostProvider).busy) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    if (ref.read(liveHostProvider).busy) {
      throw StateError(
        'Another live-room action is still running. Retry the music control.',
      );
    }
    await ref
        .read(liveHostProvider.notifier)
        .setBackgroundAudio(url: url, volume: volume, isPlaying: isPlaying);
    if (!mounted) return;
    final latest = ref.read(liveHostProvider);
    final error = latest.error;
    if (error != null) throw StateError(error);
    if (latest.host?.backgroundAudioUrl != url ||
        latest.host?.backgroundAudioPlaying != isPlaying) {
      throw StateError(
        'LiveKit did not confirm the room music state. Retry playback.',
      );
    }
  }

  Future<void> _togglePlayback() async {
    final host = ref.read(liveHostProvider).host;
    final url = host?.backgroundAudioUrl;
    if (host == null || url == null || url.isEmpty) return;
    try {
      await _setRoomAudio(
        url: url,
        volume: host.backgroundAudioVolume,
        isPlaying: !host.backgroundAudioPlaying,
      );
    } catch (error) {
      if (mounted) _toast(_friendlyError(error));
    }
  }

  Future<void> _stopRoomAudio() async {
    final host = ref.read(liveHostProvider).host;
    try {
      await _setRoomAudio(
        url: null,
        volume: host?.backgroundAudioVolume ?? _volume ?? 0.35,
        isPlaying: false,
      );
      if (mounted) setState(() => _customTrackName = null);
    } catch (error) {
      if (mounted) _toast(_friendlyError(error));
    }
  }

  Future<void> _saveRoomVolume(double volume) async {
    final host = ref.read(liveHostProvider).host;
    final url = host?.backgroundAudioUrl;
    if (url == null || url.isEmpty) return;
    try {
      await _setRoomAudio(
        url: url,
        volume: volume,
        isPlaying: host!.backgroundAudioPlaying,
      );
    } catch (error) {
      if (mounted) _toast(_friendlyError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(liveHostProvider).host;
    final currentTrack = host?.backgroundAudioUrl;
    final isPlaying = host?.backgroundAudioPlaying ?? false;
    final volume = _volume ?? host?.backgroundAudioVolume ?? 0.35;
    final trackName = _customTrackName ?? liveMusicDisplayName(currentTrack);
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.8,
      builder: (context, scrollController) {
        return SolidPanel(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxl),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xxl),
            ),
            child: ListView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.s,
                AppSpacing.xl,
                MediaQuery.paddingOf(context).bottom + AppSpacing.l,
              ),
              children: [
                // ── Handle ────────────────────────────────────────
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: AppSpacing.l),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(AppRadius.micro),
                    ),
                  ),
                ),

                // ── Header ────────────────────────────────────────
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: CR.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: const Icon(
                        Icons.music_note_rounded,
                        size: 14,
                        color: CR.primaryText,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sPlus),
                    const Expanded(
                      child: Text(
                        'Background Music',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.section,
                          fontWeight: FontWeight.w700,
                          color: AppColors.onImage,
                        ),
                      ),
                    ),
                    if (currentTrack?.isNotEmpty == true) ...[
                      IconButton(
                        tooltip: isPlaying
                            ? 'Pause room music'
                            : 'Resume room music',
                        onPressed: _togglePlayback,
                        icon: Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: AppColors.onImage,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _stopRoomAudio,
                        icon: const Icon(Icons.stop_rounded, size: 16),
                        label: const Text('Stop'),
                        style: TextButton.styleFrom(
                          foregroundColor: CR.primaryText,
                          minimumSize: const Size(44, 44),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.l),

                // ── Volume control ────────────────────────────────
                _GlassCard(
                  children: [
                    Row(
                      children: [
                        Icon(
                          volume == 0
                              ? Icons.volume_off_rounded
                              : (volume < 0.5
                                    ? Icons.volume_down_rounded
                                    : Icons.volume_up_rounded),
                          size: 18,
                          color: AppColors.onImageSecondary,
                        ),
                        const SizedBox(width: AppSpacing.m),
                        const Expanded(
                          child: Text(
                            'Volume',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              fontWeight: FontWeight.w600,
                              color: AppColors.onImage,
                            ),
                          ),
                        ),
                        Text(
                          '${(volume * 100).round()}%',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w700,
                            color: CR.primaryText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s),
                    SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: CR.primary,
                        inactiveTrackColor: AppColors.surfaceSubtle,
                        thumbColor: CR.primary,
                        overlayColor: CR.primary.withValues(alpha: 0.12),
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 7,
                        ),
                      ),
                      child: Slider(
                        value: volume,
                        min: 0,
                        max: 1,
                        onChanged: (v) {
                          setState(() => _volume = v);
                        },
                        onChangeEnd: _saveRoomVolume,
                      ),
                    ),
                    Text(
                      'Music volume for everyone in this room',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        color: AppColors.onImageTertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.m),

                // ── Upload custom track ───────────────────────────
                GestureDetector(
                  onTap: _isUploading ? null : _uploadTrack,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.m,
                      vertical: AppSpacing.m,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: CR.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: _isUploading
                              ? Text('$_percent%', style: const TextStyle(fontSize:11))
                              : const Icon(
                                  Icons.upload_rounded,
                                  size: 15,
                                  color: CR.primaryText,
                                ),
                        ),
                        const SizedBox(width: AppSpacing.m),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Upload custom track',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.body,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.onImage,
                                ),
                              ),
                              Text(
                                trackName ?? 'MP3, WAV, or M4A',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.micro,
                                  color: AppColors.onImageTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.onImageTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_pendingTrackUrl != null && !_isUploading) ...[
                  const SizedBox(height: AppSpacing.m),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.m),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      border: Border.all(
                        color: CR.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Track uploaded — playback not confirmed',
                          style: TextStyle(
                            color: AppColors.onImage,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        const Text(
                          'Something went wrong. Please try again.',
                          style: TextStyle(color: AppColors.onImageSecondary),
                        ),
                        const SizedBox(height: AppSpacing.s),
                        TextButton.icon(
                          onPressed: _isUploading ? null : _retryPendingTrack,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Retry playback'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.l),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(AppRadius.m),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
