import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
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
  ConsumerState<BackgroundMusicSheet> createState() => _BackgroundMusicSheetState();
}

class _BackgroundMusicSheetState extends ConsumerState<BackgroundMusicSheet> {
  final AudioPlayer _player = AudioPlayer();
  double _volume = 50;
  bool _isPlaying = false;
  String? _currentTrack;
  bool _isUploading = false;

  /// File name of the host's uploaded track, shown while it is active.
  String? _customTrackName;

  /// Background music is a loop, not a podcast episode — keep uploads small
  /// enough to finish while the host is on air.
  static const int _maxUploadBytes = 25 * 1024 * 1024;

  static const XTypeGroup _audioTypes = XTypeGroup(
    label: 'Background music',
    extensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg'],
  );

  static const _ambientTracks = [
    _AmbientTrack(name: 'Rain', icon: Icons.water_drop_outlined, asset: 'ambient_rain'),
    _AmbientTrack(name: 'Coffee Shop', icon: Icons.coffee_outlined, asset: 'ambient_coffee'),
    _AmbientTrack(name: 'Ocean Waves', icon: Icons.waves_outlined, asset: 'ambient_ocean'),
    _AmbientTrack(name: 'Fireplace', icon: Icons.local_fire_department_outlined, asset: 'ambient_fire'),
    _AmbientTrack(name: 'Forest', icon: Icons.forest_outlined, asset: 'ambient_forest'),
    _AmbientTrack(name: 'White Noise', icon: Icons.noise_aware_outlined, asset: 'ambient_noise'),
  ];

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  /// Picks an audio file, uploads it to the `audio` bucket under the host's
  /// own folder (the bucket policy keys on `auth.uid()`), then plays it
  /// through the sheet's player.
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
      await client.storage.from('audio').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _contentTypeFor(extension)),
          );
      final url = client.storage.from('audio').getPublicUrl(path);

      // Start it straight away so the host hears what the room will play.
      await _player.setUrl(url);
      await _player.setVolume(_volume);
      await _player.play();

      if (!mounted) return;
      setState(() {
        _currentTrack = url;
        _customTrackName = file.name;
        _isPlaying = true;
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

  Future<void> _playAmbient(_AmbientTrack track) async {
    try {
      if (_currentTrack == track.asset && _isPlaying) {
        await _player.pause();
        setState(() => _isPlaying = false);
        return;
      }
      // In production, these would be bundled assets or streaming URLs.
      // For now, we show the selection state.
      setState(() {
        _currentTrack = track.asset;
        _isPlaying = true;
      });
      // await _player.setUrl('https://your-cdn.com/${track.asset}.mp3');
      // await _player.setVolume(_volume);
      // await _player.play();
    } catch (e) {
      debugPrint('[bg_music] Failed to play ${track.asset}: $e');
    }
  }

  Future<void> _stop() async {
    await _player.stop();
    setState(() {
      _isPlaying = false;
      _currentTrack = null;
      _customTrackName = null;
    });
  }

  @override
  Widget build(BuildContext context) {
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
                        color: AppColors.violet.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: const Icon(Icons.music_note_rounded, size: 14, color: AppColors.violet),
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
                    if (_isPlaying)
                      GestureDetector(
                        onTap: _stop,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.coral.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(AppRadius.circle),
                            border: Border.all(color: AppColors.coral.withValues(alpha: 0.4)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.stop_rounded, size: 14, color: AppColors.coral),
                              SizedBox(width: 4),
                              Text(
                                'Stop',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.micro,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.coral,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.l),

                // ── Volume control ────────────────────────────────
                _GlassCard(
                  children: [
                    Row(
                      children: [
                        Icon(
                          _volume == 0
                              ? Icons.volume_off_rounded
                              : (_volume < 50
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
                          '${_volume.round()}%',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w700,
                            color: AppColors.violet,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s),
                    SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: AppColors.violet,
                        inactiveTrackColor: AppColors.surfaceSubtle,
                        thumbColor: AppColors.violet,
                        overlayColor: AppColors.violet.withValues(alpha: 0.12),
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                      ),
                      child: Slider(
                        value: _volume,
                        min: 0,
                        max: 100,
                        onChanged: (v) {
                          setState(() => _volume = v);
                          _player.setVolume(v);
                        },
                      ),
                    ),
                    Text(
                      'Relative to microphone level',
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
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m, vertical: AppSpacing.m),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE63946).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: _isUploading
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE63946)),
                                )
                              : const Icon(Icons.upload_rounded, size: 15, color: Color(0xFFE63946)),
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
                                _customTrackName ?? 'MP3, WAV, or M4A',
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
                        Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.onImageTertiary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.l),

                // ── Built-in ambient sounds ───────────────────────
                const Text(
                  'AMBIENT SOUNDS',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.micro,
                    fontWeight: FontWeight.w700,
                    letterSpacing: AppTypography.trackingWidest,
                    color: AppColors.onImageTertiary,
                  ),
                ),
                const SizedBox(height: AppSpacing.s),
                ..._ambientTracks.map((track) => _AmbientTile(
                  track: track,
                  isActive: _currentTrack == track.asset && _isPlaying,
                  onTap: () => _playAmbient(track),
                )),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AmbientTrack {
  const _AmbientTrack({
    required this.name,
    required this.icon,
    required this.asset,
  });

  final String name;
  final IconData icon;
  final String asset;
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

class _AmbientTile extends StatelessWidget {
  const _AmbientTile({
    required this.track,
    required this.isActive,
    required this.onTap,
  });

  final _AmbientTrack track;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m, vertical: AppSpacing.s),
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.violet.withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(AppRadius.m),
            border: Border.all(
              color: isActive
                  ? AppColors.violet.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.06),
            ),
          ),
          child: Row(
            children: [
              Icon(
                track.icon,
                size: 18,
                color: isActive ? AppColors.violet : AppColors.onImageSecondary,
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Text(
                  track.name,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive ? AppColors.onImage : AppColors.onImageSecondary,
                  ),
                ),
              ),
              if (isActive)
                const Icon(Icons.equalizer_rounded, size: 16, color: AppColors.violet),
            ],
          ),
        ),
      ),
    );
  }
}
