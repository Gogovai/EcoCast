import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_colors.dart'
    if (dart.library.js) '../../../core/theme/app_colors.dart';
import '../creator/design_tokens.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../live_host_provider.dart'
    if (dart.library.js) '../live_host_provider.dart';
import '../live_voice_service.dart';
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
  bool _isUploading = false;

  String? _customTrackName;

  /// Background music is a loop, not a podcast episode — keep uploads small
  /// enough to finish while the host is on air.
  static const int _maxUploadBytes = 25 * 1024 * 1024;

  static const XTypeGroup _audioTypes = XTypeGroup(
    label: 'Background music',
    extensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg'],
  );

  /// Uploads a track and publishes its URL and controls to the live room.
  Future<void> _uploadTrack() async {
    if (_isUploading) return;
    try {
      final file = await openFile(acceptedTypeGroups: const [_audioTypes]);
      if (file == null) return; // Cancelled.

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw StateError(
          'The selected audio file is empty. Please choose a different file.',
        );
      }
      if (bytes.length > _maxUploadBytes) {
        throw StateError('Audio file is too large. Maximum size is 25 MB.');
      }

      final client = SupabaseConfig.tryResolveClient();
      if (client == null) {
        throw StateError(
          'Uploads are unavailable right now. Check your connection and try again.',
        );
      }
      final userId = client.auth.currentUser?.id;
      if (userId == null) {
        throw StateError('Sign in to upload background music.');
      }

      if (mounted) setState(() => _isUploading = true);

      final extension = _extensionOf(file.name);
      final path =
          '$userId/bg-music/${DateTime.now().millisecondsSinceEpoch}.$extension';
      await client.storage
          .from('audio')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _contentTypeFor(extension)),
          );
      final url = client.storage.from('audio').getPublicUrl(path);
      final host = ref.read(liveHostProvider).host;
      await _setRoomAudio(
        url: url,
        volume: host?.backgroundAudioVolume ?? _volume ?? 0.35,
        isPlaying: true,
      );

      if (!mounted) return;
      setState(() {
        _customTrackName = file.name;
      });
    } catch (error) {
      debugPrint('[bg_music] upload failed: $error');
      if (mounted) _toast(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  static String _extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return 'mp3';
    return name.substring(dot + 1).toLowerCase();
  }

  static String _contentTypeFor(String extension) => switch (extension) {
    'mp3' => 'audio/mpeg',
    'wav' => 'audio/wav',
    'm4a' => 'audio/mp4',
    'aac' => 'audio/aac',
    'ogg' => 'audio/ogg',
    _ => 'audio/mpeg',
  };

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Bad state: ', '');
    return message.isEmpty
        ? 'Could not upload that track. Please try again.'
        : message;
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
    // Update the database for persistence and cross-device sync
    await ref
        .read(liveHostProvider.notifier)
        .setBackgroundAudio(url: url, volume: volume, isPlaying: isPlaying);
    final error = ref.read(liveHostProvider).error;
    if (error != null) throw StateError(error);

    // The current LiveKit Flutter SDK cannot publish arbitrary file audio.
    final voiceNotifier = ref.read(liveVoiceProvider.notifier);
    if (url != null && url.isNotEmpty && isPlaying) {
      await voiceNotifier.startBackgroundAudio(url: url, volume: volume);
    } else {
      await voiceNotifier.stopBackgroundAudio();
    }
  }

  Future<void> _togglePlayback() async {
    final host = ref.read(liveHostProvider).host;
    final url = host?.backgroundAudioUrl;
    if (host == null || url == null || url.isEmpty) return;
    try {
      final voiceNotifier = ref.read(liveVoiceProvider.notifier);
      if (host.backgroundAudioPlaying) {
        await voiceNotifier.pauseBackgroundAudio();
      } else {
        await voiceNotifier.resumeBackgroundAudio();
      }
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
      final voiceNotifier = ref.read(liveVoiceProvider.notifier);
      await voiceNotifier.stopBackgroundAudio();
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
      final voiceNotifier = ref.read(liveVoiceProvider.notifier);
      await voiceNotifier.setBackgroundAudioVolume(volume);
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
    final bgAudioAsync = ref.watch(backgroundAudioStateProvider);
    final currentTrack = host?.backgroundAudioUrl;
    final isPlaying = host?.backgroundAudioPlaying ?? false;
    final bgState = bgAudioAsync.value;
    final volume =
        bgState?.volume ?? _volume ?? host?.backgroundAudioVolume ?? 0.35;
    final trackName = _customTrackName ?? _trackName(currentTrack);
    final isLocalPlaying = bgState?.isPlaying ?? false;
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
                    if (!isLocalPlaying &&
                        currentTrack?.isNotEmpty == true &&
                        isPlaying)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 12,
                              color: AppColors.amber,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                'Publishing to listeners: ${kIsWeb ? "active" : "not supported on this platform"}',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.micro,
                                  color: AppColors.amber,
                                ),
                              ),
                            ),
                          ],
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
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: CR.primaryText,
                                  ),
                                )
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

String? _trackName(String? url) {
  final segments = Uri.tryParse(url ?? '')?.pathSegments;
  if (segments == null || segments.isEmpty) return null;
  return Uri.decodeComponent(segments.last);
}
