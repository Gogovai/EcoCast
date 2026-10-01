import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/widgets/avatar.dart';
import '../live_data.dart';
import '../live_host_provider.dart';
import '../live_room_telemetry_provider.dart';
import '../creator/design_tokens.dart';
import '../creator/call_in_requests_screen.dart';
import '../creator/bible_verse_shield_screen.dart';
import '../creator/listener_count_screen.dart';

/// Creator Live Room Settings — UXMagic "Live Room Settings" frame.
class LiveRoomSettingsScreen extends ConsumerStatefulWidget {
  const LiveRoomSettingsScreen({super.key, required this.room});

  final LiveRoom room;

  @override
  ConsumerState<LiveRoomSettingsScreen> createState() => _LiveRoomSettingsScreenState();
}

class _LiveRoomSettingsScreenState extends ConsumerState<LiveRoomSettingsScreen> {
  double _bgVolume = 0.35;
  bool _greetingEnabled = true;
  final _greetingController = TextEditingController(
    text: 'Welcome to the room — settle in and share what you notice.',
  );
  bool _callInsEnabled = true;
  final Map<String, double> _micVolumes = {};

  // Backdrop state
  bool _uploadingBackdrop = false;
  String? _backdropUrl;
  String? _backdropName;

  // Background music state
  final AudioPlayer _player = AudioPlayer();
  bool _musicUploading = false;
  bool _musicPlaying = false;
  String? _musicUrl;
  String? _musicName;

  static const XTypeGroup _audioTypes = XTypeGroup(
    label: 'Background music',
    extensions: ['mp3', 'wav', 'm4a', 'aac', 'ogg'],
  );

  @override
  void initState() {
    super.initState();
    _backdropUrl = widget.room.coverUrl;
    _player.setVolume(_bgVolume);
    _player.playerStateStream.listen((state) {
      if (mounted) setState(() => _musicPlaying = state.playing);
    });
  }

  @override
  void dispose() {
    _greetingController.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _pickBackdrop() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1920, imageQuality: 85);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      setState(() => _uploadingBackdrop = true);
      await ref.read(liveHostProvider.notifier).setRoomCover(bytes, picked.path.split('.').last.toLowerCase());
      setState(() {
        _backdropUrl = null; // Will be refreshed by provider stream
        _backdropName = picked.name;
        _uploadingBackdrop = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backdrop updated — visible to all listeners'), backgroundColor: CR.primary),
        );
      }
    } catch (e) {
      setState(() => _uploadingBackdrop = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update backdrop: $e')),
        );
      }
    }
  }

  Future<void> _removeBackdrop() async {
    // Clear by uploading is not needed — just show placeholder locally.
    setState(() {
      _backdropUrl = null;
      _backdropName = null;
    });
  }

  Future<void> _uploadSong() async {
    try {
      final file = await openFile(acceptedTypeGroups: const [_audioTypes]);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      if (bytes.length > 25 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Audio file is too large. Maximum 25 MB.')),
          );
        }
        return;
      }
      final client = SupabaseConfig.tryResolveClient();
      if (client == null) throw StateError('Uploads unavailable — check connection.');
      final userId = client.auth.currentUser?.id;
      if (userId == null) throw StateError('Sign in to upload music.');

      setState(() => _musicUploading = true);

      final dot = file.name.lastIndexOf('.');
      final ext = dot < 0 ? 'mp3' : file.name.substring(dot + 1).toLowerCase();
      final contentType = switch (ext) {
        'mp3' => 'audio/mpeg',
        'wav' => 'audio/wav',
        'm4a' => 'audio/mp4',
        'aac' => 'audio/aac',
        'ogg' => 'audio/ogg',
        _ => 'audio/mpeg',
      };
      final path = '$userId/bg-music/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await client.storage.from('audio').uploadBinary(
        path,
        Uint8List.fromList(bytes),
        fileOptions: FileOptions(contentType: contentType),
      );
      final url = client.storage.from('audio').getPublicUrl(path);

      await _player.setUrl(url);
      await _player.setVolume(_bgVolume);
      await _player.setLoopMode(LoopMode.one);
      await _player.play();

      setState(() {
        _musicUrl = url;
        _musicName = file.name;
        _musicPlaying = true;
        _musicUploading = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Background music is now playing in the room'), backgroundColor: CR.primary),
        );
      }
    } catch (e) {
      setState(() => _musicUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not upload music: $e')),
        );
      }
    }
  }

  Future<void> _toggleMusic() async {
    if (_musicPlaying) {
      await _player.pause();
    } else if (_musicUrl != null) {
      await _player.play();
    }
  }

  Future<void> _stopMusic() async {
    await _player.stop();
    setState(() {
      _musicPlaying = false;
      _musicUrl = null;
      _musicName = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hostState = ref.watch(liveHostProvider);
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final host = hostState.host;
    final requests = hostState.requests;
    final listeners = telemetry.stats?.listeners ?? 0;
    final stage = host?.stage ?? [];
    final room = widget.room;

    return Scaffold(
      backgroundColor: CR.background,
      body: Stack(
        children: [
          // Backdrop
          Positioned.fill(
            child: Container(color: CR.background),
          ),
          // Content
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(CR.sp4, CR.sp4, CR.sp4, CR.sp8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ── Header ──────────────────────────
                        Row(
                          children: [
                            _CircleBtn(icon: Icons.arrow_back, onTap: () => Navigator.pop(context)),
                            const SizedBox(width: CR.sp3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('LIVE CONTROL', style: TextStyle(
                                    fontFamily: CR.font,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFFF5A61),
                                    letterSpacing: 0.05,
                                  )),
                                  const SizedBox(height: 2),
                                  Text('Room settings', style: CR.h1White),
                                ],
                              ),
                            ),
                            // Live badge
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: CR.card,
                                borderRadius: BorderRadius.circular(CR.radiusPill),
                                border: Border.all(color: const Color(0xFF3A3A3D)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 6),
                                  const Text('Live', style: TextStyle(
                                    fontFamily: CR.font,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  )),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: CR.sp5),
                        // ── Hosting Card ────────────────────
                        Container(
                          padding: const EdgeInsets.all(CR.sp4),
                          decoration: _settingsCardDec(),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: CR.primary, width: 2),
                                ),
                                child: ClipOval(
                                  child: Avatar(photoId: room.host.avatar, size: 48),
                                ),
                              ),
                              const SizedBox(width: CR.sp3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('NOW HOSTING', style: TextStyle(
                                      fontFamily: CR.font,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFFF5A61),
                                      letterSpacing: 0.05,
                                    )),
                                    const SizedBox(height: 4),
                                    Text(room.title, style: const TextStyle(
                                      fontFamily: CR.font,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    )),
                                    Text('$listeners listeners · ${stage.length} on stage', style: const TextStyle(
                                      fontFamily: CR.font,
                                      fontSize: 14,
                                      color: Color(0xFFB8B8BC),
                                    )),
                                  ],
                                ),
                              ),
                              _CircleBtn(icon: Icons.edit, size: 18, onTap: () {}),
                            ],
                          ),
                        ),
                        const SizedBox(height: CR.sp5),
                        // ── Room Backdrop ───────────────────
                        const Text('Room backdrop', style: CR.h2),
                        const SizedBox(height: 4),
                        const Text(
                          'Choose a photo from your device for every listener to see behind the stage.',
                          style: TextStyle(fontFamily: CR.font, fontSize: 14, color: Color(0xFFB8B8BC)),
                        ),
                        const SizedBox(height: CR.sp3),
                        Container(
                          decoration: _settingsCardDec(),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              // Preview image
                              Container(
                                height: 120,
                                color: CR.secondary,
                                child: (_backdropUrl != null && _backdropUrl!.isNotEmpty)
                                    ? Image.network(_backdropUrl!, fit: BoxFit.cover)
                                    : const Center(
                                        child: Icon(Icons.image, size: 32, color: Color(0xFFB8B8BC)),
                                      ),
                              ),
                              // Info
                              Padding(
                                padding: const EdgeInsets.all(CR.sp2),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: CR.secondary,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: const Color(0xFF3A3A3D)),
                                          ),
                                          child: const Icon(Icons.image, size: 14, color: Color(0xFFFF5A61)),
                                        ),
                                        const SizedBox(width: CR.sp2),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(_backdropName ?? 'Room backdrop', style: const TextStyle(
                                                fontFamily: CR.font,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              )),
                                              const Text('Active room backdrop', style: TextStyle(
                                                fontFamily: CR.font,
                                                fontSize: 11,
                                                color: Color(0xFFB8B8BC),
                                              )),
                                            ],
                                          ),
                                        ),
                                        if (_backdropUrl != null && _backdropUrl!.isNotEmpty)
                                          _SmallButton(label: 'Remove', onTap: _removeBackdrop),
                                      ],
                                    ),
                                    const SizedBox(height: CR.sp2),
                                    GestureDetector(
                                      onTap: _uploadingBackdrop ? null : _pickBackdrop,
                                      child: Container(
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: CR.primary,
                                          borderRadius: BorderRadius.circular(CR.radiusButton),
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            _uploadingBackdrop
                                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                                : const Icon(Icons.upload, size: 14, color: Colors.white),
                                            const SizedBox(width: CR.sp2),
                                            Text(_uploadingBackdrop ? 'Uploading…' : 'Choose image from device', style: const TextStyle(
                                              fontFamily: CR.font,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            )),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: CR.sp1),
                                    const Text('JPG or PNG · Recommended landscape image', style: TextStyle(
                                      fontFamily: CR.font,
                                      fontSize: 11,
                                      color: Color(0xFFB8B8BC),
                                    )),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: CR.sp5),
                        // ── Background Sound ────────────────
                        const Text('Background sound', style: CR.h2),
                        const SizedBox(height: 4),
                        const Text(
                          'Layer music or ambient sound beneath the conversation.',
                          style: TextStyle(fontFamily: CR.font, fontSize: 14, color: Color(0xFFB8B8BC)),
                        ),
                        const SizedBox(height: CR.sp3),
                        Container(
                          padding: const EdgeInsets.all(CR.sp3),
                          decoration: _settingsCardDec(),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
                                    child: const Icon(Icons.music_note, size: 16, color: Colors.white),
                                  ),
                                  const SizedBox(width: CR.sp2),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(_musicName ?? 'No background sound playing', style: const TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        )),
                                        const SizedBox(height: 2),
                                        Text(
                                          _musicUrl != null ? 'Playing in the room · loops automatically' : 'Choose a track from this device or upload one for this room.',
                                          style: const TextStyle(fontFamily: CR.font, fontSize: 11, color: Color(0xFFB8B8BC)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (_musicUrl != null) ...[
                                const SizedBox(height: CR.sp2),
                                // Playback controls
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    GestureDetector(
                                      onTap: _stopMusic,
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: CR.secondary,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: const Color(0xFF3A3A3D)),
                                        ),
                                        child: const Icon(Icons.stop, size: 14, color: Colors.white),
                                      ),
                                    ),
                                    const SizedBox(width: CR.sp2),
                                    GestureDetector(
                                      onTap: _toggleMusic,
                                      child: Container(
                                        width: 40,
                                        height: 40,
                                        decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
                                        child: Icon(_musicPlaying ? Icons.pause : Icons.play_arrow, size: 18, color: Colors.white),
                                      ),
                                    ),
                                    const SizedBox(width: CR.sp2),
                                    GestureDetector(
                                      onTap: () => _player.seek(Duration.zero),
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: CR.secondary,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: const Color(0xFF3A3A3D)),
                                        ),
                                        child: const Icon(Icons.replay, size: 14, color: Colors.white),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: CR.sp2),
                              Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: _musicUploading ? null : _uploadSong,
                                      child: Container(
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: CR.primary,
                                          borderRadius: BorderRadius.circular(CR.radiusButton),
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            _musicUploading
                                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                                : const Icon(Icons.play_arrow, size: 14, color: Colors.white),
                                            const SizedBox(width: 4),
                                            Text(_musicUploading ? 'Uploading…' : 'Play on device', style: const TextStyle(
                                              fontFamily: CR.font,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            )),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: CR.sp2),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: _musicUploading ? null : _uploadSong,
                                      child: Container(
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: CR.secondary,
                                          borderRadius: BorderRadius.circular(CR.radiusButton),
                                          border: Border.all(color: const Color(0xFF3A3A3D)),
                                        ),
                                        child: const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(Icons.upload, size: 14, color: Colors.white),
                                            SizedBox(width: 4),
                                            Text('Upload song', style: TextStyle(
                                              fontFamily: CR.font,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            )),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: CR.sp2),
                              Container(
                                padding: const EdgeInsets.only(top: CR.sp2),
                                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF3A3A3D)))),
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('Background sound volume', style: TextStyle(
                                              fontFamily: CR.font,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            )),
                                            const Text('Applies to every listener', style: TextStyle(
                                              fontFamily: CR.font,
                                              fontSize: 10,
                                              color: Color(0xFFB8B8BC),
                                            )),
                                          ],
                                        ),
                                        Text('${(_bgVolume * 100).round()}%', style: const TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFFF5A61),
                                        )),
                                      ],
                                    ),
                                    const SizedBox(height: CR.sp1),
                                    Row(
                                      children: [
                                        const Icon(Icons.volume_down, size: 14, color: Color(0xFFB8B8BC)),
                                        Expanded(
                                          child: Slider(
                                            value: _bgVolume,
                                            onChanged: (v) {
                                              setState(() => _bgVolume = v);
                                              _player.setVolume(v);
                                            },
                                            activeColor: CR.primary,
                                            inactiveColor: CR.secondary,
                                          ),
                                        ),
                                        const Icon(Icons.volume_up, size: 14, color: Colors.white),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: CR.sp5),
                        // ── Welcome Message ─────────────────
                        const Text('Welcome message', style: CR.h2),
                        const SizedBox(height: 4),
                        const Text(
                          'Greet listeners automatically when they join the room.',
                          style: TextStyle(fontFamily: CR.font, fontSize: 14, color: Color(0xFFB8B8BC)),
                        ),
                        const SizedBox(height: CR.sp3),
                        Container(
                          padding: const EdgeInsets.all(CR.sp4),
                          decoration: _settingsCardDec(),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Send greeting on join', style: TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        )),
                                        const Text('Visible in the live chat to new listeners', style: TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 12,
                                          color: Color(0xFFB8B8BC),
                                        )),
                                      ],
                                    ),
                                  ),
                                  _ToggleSwitch(
                                    value: _greetingEnabled,
                                    onChanged: (v) => setState(() => _greetingEnabled = v),
                                  ),
                                ],
                              ),
                              if (_greetingEnabled) ...[
                                const SizedBox(height: CR.sp4),
                                const Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text('Your greeting', style: TextStyle(
                                    fontFamily: CR.font,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  )),
                                ),
                                const SizedBox(height: CR.sp2),
                                TextField(
                                  controller: _greetingController,
                                  maxLines: 3,
                                  style: const TextStyle(fontFamily: CR.font, fontSize: 14, color: Colors.white),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: CR.secondary,
                                    contentPadding: const EdgeInsets.all(12),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(CR.radiusButton),
                                      borderSide: const BorderSide(color: Color(0xFF3A3A3D)),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(CR.radiusButton),
                                      borderSide: const BorderSide(color: Color(0xFF3A3A3D)),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: CR.sp2),
                                const Text('New listeners receive this message once per session.', style: TextStyle(
                                  fontFamily: CR.font,
                                  fontSize: 12,
                                  color: Color(0xFFB8B8BC),
                                )),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: CR.sp5),
                        // ── Manage Stage ────────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Manage stage', style: CR.h2),
                                  const Text('Control every voice in the room.', style: TextStyle(
                                    fontFamily: CR.font,
                                    fontSize: 14,
                                    color: Color(0xFFB8B8BC),
                                  )),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => ListenerCountScreen(room: room)),
                              ),
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: CR.card,
                                  borderRadius: BorderRadius.circular(CR.radiusButton),
                                  border: Border.all(color: const Color(0xFF3A3A3D)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.people, size: 16, color: Color(0xFFFF5A61)),
                                    const SizedBox(width: 4),
                                    Text('$listeners', style: const TextStyle(
                                      fontFamily: CR.font,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    )),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: CR.sp3),
                        // Speaker cards
                        ...stage.asMap().entries.map((e) {
                          final i = e.key;
                          final speaker = e.value;
                          return Padding(
                            padding: EdgeInsets.only(bottom: i < stage.length - 1 ? CR.sp3 : 0),
                            child: _SpeakerCard(
                              name: speaker.name,
                              avatar: speaker.avatar,
                              role: speaker.isHost ? 'Host · speaking' : 'Speaker · connected',
                              isHost: speaker.isHost,
                              isMuted: false,
                              micVolume: _micVolumes[speaker.id] ?? 0.8,
                              onMuteToggle: () {},
                              onVolumeChanged: (v) => setState(() => _micVolumes[speaker.id] = v),
                              onRemove: () {},
                            ),
                          );
                        }),
                        const SizedBox(height: CR.sp3),
                        // Call-in requests CTA
                        GestureDetector(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => CallInRequestsScreen(room: room)),
                          ),
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: CR.sp4),
                            decoration: BoxDecoration(
                              color: CR.secondary,
                              borderRadius: BorderRadius.circular(CR.radiusButton),
                              border: Border.all(color: const Color(0xFF3A3A3D)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${requests.length} call-in request${requests.length == 1 ? '' : 's'} waiting',
                                  style: const TextStyle(
                                    fontFamily: CR.font,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                const Icon(Icons.arrow_right, size: 20, color: Color(0xFFFF5A61)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: CR.sp5),
                        // ── Call-ins + Bible Shield ─────────
                        Container(
                          decoration: _settingsCardDec(),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              // Call-ins toggle
                              Padding(
                                padding: const EdgeInsets.all(CR.sp4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text('Call-ins', style: TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          )),
                                          const Text('Allow listener stage requests', style: TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 14,
                                            color: Color(0xFFB8B8BC),
                                          )),
                                        ],
                                      ),
                                    ),
                                    _ToggleSwitch(
                                      value: _callInsEnabled,
                                      onChanged: (v) => setState(() => _callInsEnabled = v),
                                    ),
                                  ],
                                ),
                              ),
                              // Bible Verse Shield navigate
                              GestureDetector(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => BibleVerseShieldScreen(roomId: room.id)),
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(CR.sp4),
                                  decoration: const BoxDecoration(
                                    border: Border(top: BorderSide(color: Color(0xFF3A3A3D))),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: CR.secondary,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: const Color(0xFF3A3A3D)),
                                        ),
                                        child: const Icon(Icons.shield, size: 18, color: Color(0xFFFF5A61)),
                                      ),
                                      const SizedBox(width: CR.sp3),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('Bible Verse Shield', style: TextStyle(
                                              fontFamily: CR.font,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            )),
                                            const Text('Add Scripture guidance to this room', style: TextStyle(
                                              fontFamily: CR.font,
                                              fontSize: 14,
                                              color: Color(0xFFB8B8BC),
                                            )),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.arrow_right, size: 18, color: Color(0xFFFF5A61)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: CR.sp5),
                        // ── Danger Zone ─────────────────────
                        Container(
                          padding: const EdgeInsets.all(CR.sp4),
                          decoration: BoxDecoration(
                            color: CR.card,
                            borderRadius: BorderRadius.circular(CR.radiusCard),
                            border: Border.all(color: CR.primary),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
                                child: const Icon(Icons.warning_amber, size: 18, color: Colors.white),
                              ),
                              const SizedBox(width: CR.sp3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('End live session', style: TextStyle(
                                      fontFamily: CR.font,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    )),
                                    const SizedBox(height: 4),
                                    const Text('This ends the room for everyone on EcoCast.', style: TextStyle(
                                      fontFamily: CR.font,
                                      fontSize: 14,
                                      color: Color(0xFFB8B8BC),
                                    )),
                                    const SizedBox(height: CR.sp3),
                                    GestureDetector(
                                      onTap: () => _endLive(),
                                      child: Container(
                                        height: 44,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(CR.radiusButton),
                                          border: Border.all(color: CR.primary),
                                        ),
                                        child: const Center(
                                          child: Text('End live', style: TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFFF92E2F),
                                          )),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // ── Bottom Save Bar ─────────────────────
                Container(
                  padding: EdgeInsets.fromLTRB(CR.sp4, CR.sp3, CR.sp4, CR.sp3 + MediaQuery.of(context).padding.bottom),
                  decoration: const BoxDecoration(
                    color: CR.background,
                    border: Border(top: BorderSide(color: Color(0xFF3A3A3D))),
                  ),
                  child: GestureDetector(
                    onTap: () {
                      ref.read(liveHostProvider.notifier).setGreetingMessage(_greetingController.text);
                      ref.read(liveHostProvider.notifier).setStageRequestsEnabled(_callInsEnabled);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Settings saved'), backgroundColor: CR.primary),
                      );
                    },
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: CR.primary,
                        borderRadius: BorderRadius.circular(CR.radiusButton),
                      ),
                      child: const Center(
                        child: Text('Save changes', style: TextStyle(
                          fontFamily: CR.font,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        )),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _endLive() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CR.card,
        title: const Text('End live session?', style: CR.h2),
        content: const Text('This ends the room for everyone on EcoCast.', style: CR.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: CR.bodyBold)),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(liveHostProvider.notifier).endLive();
              Navigator.pop(context);
            },
            child: const Text('End live', style: TextStyle(color: Color(0xFFF92E2F), fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ─── Settings Card Decoration ──────────────────────────────

BoxDecoration _settingsCardDec() => BoxDecoration(
      color: const Color(0xFF1A1A1C),
      borderRadius: BorderRadius.circular(CR.radiusCard),
      border: Border.all(color: const Color(0xFF3A3A3D)),
      boxShadow: const [
        BoxShadow(color: Color(0x1A0F172A), blurRadius: 30, offset: Offset(0, 10)),
      ],
    );

// ─── Speaker Card ──────────────────────────────────────────

class _SpeakerCard extends StatelessWidget {
  const _SpeakerCard({
    required this.name,
    required this.avatar,
    required this.role,
    required this.isHost,
    required this.isMuted,
    required this.micVolume,
    required this.onMuteToggle,
    required this.onVolumeChanged,
    required this.onRemove,
  });

  final String name;
  final String avatar;
  final String role;
  final bool isHost;
  final bool isMuted;
  final double micVolume;
  final VoidCallback onMuteToggle;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp4),
      decoration: _settingsCardDec(),
      child: Column(
        children: [
          Row(
            children: [
              // Avatar
              SizedBox(
                width: 48,
                height: 48,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isMuted ? const Color(0xFF3A3A3D) : CR.primary,
                          width: 2,
                        ),
                      ),
                      child: ClipOval(child: Avatar(photoId: avatar, size: 48)),
                    ),
                    Positioned(
                      bottom: -4,
                      right: -4,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: isMuted ? CR.secondary : const Color(0xFF3D3D40),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isMuted ? Icons.mic_off : Icons.mic,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: CR.sp3),
              // Text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(
                      fontFamily: CR.font,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    )),
                    Text(role, style: const TextStyle(
                      fontFamily: CR.font,
                      fontSize: 14,
                      color: Color(0xFFB8B8BC),
                    )),
                  ],
                ),
              ),
              // HOST badge or mute button
              if (isHost)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: CR.primary,
                    borderRadius: BorderRadius.circular(CR.radiusPill),
                  ),
                  child: const Text('HOST', style: TextStyle(
                    fontFamily: CR.font,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  )),
                )
              else
                GestureDetector(
                  onTap: onMuteToggle,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isMuted ? CR.primary : CR.secondary,
                      shape: BoxShape.circle,
                      border: isMuted ? null : Border.all(color: const Color(0xFF3A3A3D)),
                    ),
                    child: Icon(
                      isMuted ? Icons.mic_off : Icons.mic,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          // Mic panel (expandable)
          if (!isHost) ...[
            const SizedBox(height: CR.sp4),
            Container(
              padding: const EdgeInsets.only(top: CR.sp3),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF3A3A3D)))),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('MIC VOLUME', style: TextStyle(
                        fontFamily: CR.font,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB8B8BC),
                        letterSpacing: 0.05,
                      )),
                      Text('${(micVolume * 100).round()}%', style: const TextStyle(
                        fontFamily: CR.font,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFFF5A61),
                      )),
                    ],
                  ),
                  const SizedBox(height: CR.sp2),
                  Row(
                    children: [
                      const Icon(Icons.volume_down, size: 18, color: Color(0xFFB8B8BC)),
                      Expanded(
                        child: Slider(
                          value: micVolume,
                          onChanged: onVolumeChanged,
                          activeColor: CR.primary,
                          inactiveColor: CR.secondary,
                        ),
                      ),
                      const Icon(Icons.volume_up, size: 18, color: Colors.white),
                    ],
                  ),
                  const SizedBox(height: CR.sp3),
                  GestureDetector(
                    onTap: onRemove,
                    child: Container(
                      height: 44,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(CR.radiusButton),
                        border: Border.all(color: CR.primary),
                      ),
                      child: const Center(
                        child: Text('Remove from stage', style: TextStyle(
                          fontFamily: CR.font,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFF92E2F),
                        )),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Toggle Switch ─────────────────────────────────────────

class _ToggleSwitch extends StatelessWidget {
  const _ToggleSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: Container(
        width: 48,
        height: 28,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: value ? CR.primary : CR.secondary,
          borderRadius: BorderRadius.circular(14),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 150),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 20,
            height: 20,
            decoration: const BoxDecoration(color: CR.background, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

// ─── Small Button ──────────────────────────────────────────

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(CR.radiusButton),
          border: Border.all(color: const Color(0xFF3A3A3D)),
        ),
        child: Center(
          child: Text(label, style: const TextStyle(
            fontFamily: CR.font,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          )),
        ),
      ),
    );
  }
}

// ─── Circle Button ─────────────────────────────────────────

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, this.size = 20, required this.onTap});

  final IconData icon;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1C),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF3A3A3D)),
        ),
        child: Icon(icon, size: size, color: Colors.white),
      ),
    );
  }
}
