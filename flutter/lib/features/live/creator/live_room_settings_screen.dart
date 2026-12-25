import '../comments/comment_provider.dart';
import '../comments/comment_models.dart';

import 'package:ecocast/features/live/widgets/live_identity.dart';

import '../../../core/widgets/skeleton.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/widgets/avatar.dart';
import '../live_data.dart';
import '../live_host_provider.dart';
import '../live_music_file.dart';
import '../live_room_telemetry_provider.dart';
import '../live_voice_service.dart';
import '../creator/design_tokens.dart';
import '../creator/call_in_requests_screen.dart';
import '../creator/bible_verse_shield_screen.dart';
import '../creator/listener_count_screen.dart';

/// Creator Live Room Settings — UXMagic "Live Room Settings" frame.
class LiveRoomSettingsScreen extends ConsumerStatefulWidget {
  const LiveRoomSettingsScreen({
    super.key,
    required this.room,
    this.onExitRequest,
    this.onEndRequest,
  });

  final LiveRoom room;
  final VoidCallback? onExitRequest;

  /// Finalize Egress, end room in Supabase, then disconnect LiveKit.
  final Future<void> Function()? onEndRequest;

  @override
  ConsumerState<LiveRoomSettingsScreen> createState() =>
      _LiveRoomSettingsScreenState();
}

class _LiveRoomSettingsScreenState
    extends ConsumerState<LiveRoomSettingsScreen> {
  double _bgVolume = 0.35;
  bool _greetingEnabled = false;
  final _greetingController = TextEditingController();
  ChatMode _restoreMode = ChatMode.normal;
  bool _changingComments = false;
  bool _callInsEnabled = true;
  bool _settingsInitialized = false;

  // Backdrop state
  bool _uploadingBackdrop = false;
  String? _backdropUrl;
  String? _backdropName;

  // Background music state
  bool _musicUploading = false;
  String? _musicName;
  String? _pendingUploadedMusicUrl;

  @override
  void initState() {
    super.initState();
    _backdropUrl = widget.room.coverUrl;
  }

  @override
  void dispose() {
    _greetingController.dispose();
    super.dispose();
  }

  Future<void> _pickBackdrop() async {
    if (_uploadingBackdrop || ref.read(liveHostProvider).busy) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      setState(() => _uploadingBackdrop = true);
      await ref
          .read(liveHostProvider.notifier)
          .setRoomCover(bytes, picked.name.split('.').last.toLowerCase());
      if (!mounted) return;
      final error = ref.read(liveHostProvider).error;
      if (error != null) throw StateError(error);
      setState(() {
        _backdropName = picked.name;
        _uploadingBackdrop = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Backdrop updated — visible to all listeners'),
            backgroundColor: CR.primary,
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _uploadingBackdrop = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Something went wrong. Please try again.')),
        );
      }
    }
  }

  Future<void> _removeBackdrop() async {
    if (ref.read(liveHostProvider).busy) return;
    await ref.read(liveHostProvider.notifier).removeRoomCover();
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    if (error != null) {
      _showMessage('Could not remove backdrop: $error');
      return;
    }
    setState(() {
      _backdropUrl = null;
      _backdropName = null;
    });
    _showMessage('Backdrop removed');
  }

  Future<void> _uploadSong() async {
    if (_musicUploading || ref.read(liveHostProvider).busy) return;
    setState(() => _musicUploading = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [liveMusicFileTypes],
      );
      if (file == null) return;
      if (!mounted) return;
      if (await file.length() > liveMusicMaxBytes) {
        throw StateError('Audio file is too large. Maximum 25 MB.');
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty)
        throw StateError('The selected background music file is empty.');
      if (bytes.length > liveMusicMaxBytes) {
        throw StateError('Audio file is too large. Maximum 25 MB.');
      }
      final client = SupabaseConfig.tryResolveClient();
      if (client == null)
        throw StateError('Uploads unavailable — check connection.');
      final userId = client.auth.currentUser?.id;
      if (userId == null) throw StateError('Sign in to upload music.');

      final dot = file.name.lastIndexOf('.');
      if (dot < 0 || dot == file.name.length - 1) {
        throw StateError('Choose an MP3, WAV, M4A, AAC or OGG audio file.');
      }
      final ext = file.name.substring(dot + 1).toLowerCase();
      if (!const {'mp3', 'wav', 'm4a', 'aac', 'ogg'}.contains(ext)) {
        throw StateError('Unsupported background audio file type: $ext');
      }
      final contentType = switch (ext) {
        'mp3' => 'audio/mpeg',
        'wav' => 'audio/wav',
        'm4a' => 'audio/mp4',
        'aac' => 'audio/aac',
        'ogg' => 'audio/ogg',
        _ => throw StateError('Unsupported background audio format: $ext'),
      };
      final path =
          '$userId/bg-music/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await client.storage
          .from('audio')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
      final url = client.storage.from('audio').getPublicUrl(path);
      rememberLiveMusicName(url, file.name);
      if (!mounted) return;
      // A successful upload must not be discarded if the independent
      // LiveKit worker cannot acknowledge room playback.
      if (mounted) {
        setState(() {
          _pendingUploadedMusicUrl = url;
          _musicName = file.name;
        });
      }
      await _startUploadedMusic(url);
      if (!mounted) return;
      setState(() => _pendingUploadedMusicUrl = null);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Background audio is live for room listeners'),
            backgroundColor: CR.primary,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        debugPrint('[live_room] action failed: $e');
        _showMessage('Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _musicUploading = false);
    }
  }

  Future<void> _startUploadedMusic(String url) async {
    // Host controls use a single-flight guard; a busy request can otherwise
    // be skipped silently and mistaken for successful room playback.
    for (var i = 0; i < 100; i++) {
      if (!mounted) return;
      if (!ref.read(liveHostProvider).busy) break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    if (ref.read(liveHostProvider).busy) {
      throw StateError('A room control is busy. Retry playback shortly.');
    }
    await ref
        .read(liveHostProvider.notifier)
        .setBackgroundAudio(url: url, volume: _bgVolume, isPlaying: true);
    if (!mounted) return;
    final latest = ref.read(liveHostProvider);
    final error = latest.error;
    if (error != null) throw StateError(error);
    if (latest.host?.backgroundAudioUrl != url ||
        latest.host?.backgroundAudioPlaying != true) {
      throw StateError('LiveKit did not confirm background music playback.');
    }
  }

  Future<void> _retryUploadedMusic() async {
    final url = _pendingUploadedMusicUrl;
    if (_musicUploading || url == null) return;
    setState(() => _musicUploading = true);
    try {
      await _startUploadedMusic(url);
      if (!mounted) return;
      setState(() => _pendingUploadedMusicUrl = null);
      _showMessage('Background audio is live for room listeners');
    } catch (error) {
      if (mounted) {
        debugPrint('[live_room] action failed: $error');
        _showMessage('Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _musicUploading = false);
    }
  }

  Future<void> _toggleMusic(String? url, bool isPlaying) async {
    if (url == null || ref.read(liveHostProvider).busy) return;
    await ref
        .read(liveHostProvider.notifier)
        .setBackgroundAudio(url: url, volume: _bgVolume, isPlaying: !isPlaying);
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    _showMessage(
      error == null
          ? (isPlaying
                ? 'Background audio paused'
                : 'Background audio is playing')
          : 'Could not update background audio: $error',
    );
  }

  Future<void> _stopMusic(double volume) async {
    if (ref.read(liveHostProvider).busy) return;
    await ref
        .read(liveHostProvider.notifier)
        .setBackgroundAudio(url: null, volume: volume, isPlaying: false);
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    if (error != null) {
      _showMessage('Could not stop background audio: $error');
      return;
    }
    setState(() {
      _musicName = null;
    });
    _showMessage('Background audio stopped');
  }

  Future<void> _saveBackgroundVolume(
    String? url,
    bool isPlaying,
    double volume,
  ) async {
    if (ref.read(liveHostProvider).busy) return;
    await ref
        .read(liveHostProvider.notifier)
        .setBackgroundAudio(url: url, volume: volume, isPlaying: isPlaying);
    if (!mounted) return;
    final latest = ref.read(liveHostProvider);
    final error = latest.error;
    if (error != null) {
      final savedVolume = latest.host?.backgroundAudioVolume;
      if (savedVolume != null) setState(() => _bgVolume = savedVolume);
      _showMessage('Could not update room volume: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editRoomDetails(String title, String category) async {
    final titleController = TextEditingController(text: title);
    final categories = {
      ...liveCategories.where((item) => item != 'All'),
      if (category.isNotEmpty && !liveCategories.contains(category)) category,
    }.toList();
    var selectedCategory = categories.contains(category)
        ? category
        : categories.first;

    final details = await showDialog<({String title, String category})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: CR.card,
          title: const Text('Edit room details', style: CR.h2),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                maxLength: 80,
                style: CR.body,
                decoration: const InputDecoration(
                  labelText: 'Room title',
                  counterText: '',
                ),
              ),
              const SizedBox(height: CR.sp3),
              DropdownButtonFormField<String>(
                initialValue: selectedCategory,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final item in categories)
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => selectedCategory = value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final nextTitle = titleController.text.trim();
                if (nextTitle.isEmpty) return;
                Navigator.pop(dialogContext, (
                  title: nextTitle,
                  category: selectedCategory,
                ));
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    if (!mounted || details == null) return;

    final notifier = ref.read(liveHostProvider.notifier);
    await notifier.setRoomTitle(details.title);
    var error = ref.read(liveHostProvider).error;
    if (error == null) {
      await notifier.setRoomCategory(details.category);
      error = ref.read(liveHostProvider).error;
    }
    if (!mounted) return;
    _showMessage(
      error == null
          ? 'Room details saved'
          : 'Could not save room details: $error',
    );
  }

  Future<void> _saveSettings() async {
    if (_greetingEnabled && _greetingController.text.trim().isEmpty) {
      _showMessage('Enter a welcome message or turn the greeting off.');
      return;
    }
    final notifier = ref.read(liveHostProvider.notifier);
    await notifier.setGreetingMessage(
      _greetingEnabled ? _greetingController.text.trim() : '',
    );
    var error = ref.read(liveHostProvider).error;
    if (error == null) {
      await notifier.setStageRequestsEnabled(_callInsEnabled);
      error = ref.read(liveHostProvider).error;
    }
    if (!mounted) return;
    _showMessage(
      error == null ? 'Settings saved' : 'Could not save settings: $error',
    );
  }

  Future<void> _toggleSpeakerMute(LiveSpeaker speaker) async {
    final notifier = ref.read(liveHostProvider.notifier);
    if (speaker.isMuted) {
      await notifier.unmuteAudienceMember(speaker.id);
    } else {
      await notifier.muteAudienceMember(speaker.id);
    }
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    if (error != null) _showMessage('Could not update ${speaker.name}: $error');
  }

  Future<void> _removeSpeaker(LiveSpeaker speaker) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: CR.card,
        title: const Text('Remove from stage?', style: CR.h2),
        content: Text(
          '${speaker.name} will return to the audience.',
          style: CR.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await ref.read(liveHostProvider.notifier).removeSpeaker(speaker.id);
    if (!mounted) return;
    final error = ref.read(liveHostProvider).error;
    _showMessage(
      error == null
          ? '${speaker.name} removed from stage'
          : 'Could not remove speaker: $error',
    );
  }

  @override
  Widget build(BuildContext context) {
    final hostState = ref.watch(liveHostProvider);
    final telemetry = ref.watch(liveRoomTelemetryProvider);
    final host = hostState.host;
    final requests = hostState.requests;
    final listeners = telemetry.stats?.listeners ?? 0;
    final stage = host?.stage ?? [];
    final hostAvatar =
        telemetry.stats?.speakers
            .where((speaker) => speaker.isHost)
            .firstOrNull
            ?.avatar ??
        stage.where((speaker) => speaker.isHost).firstOrNull?.avatar ??
        widget.room.host.avatar;
    final audioUrl = host?.backgroundAudioUrl;
    final musicPlaying = host?.backgroundAudioPlaying ?? false;
    final audioName =
        _musicName ??
        (audioUrl == null
            ? 'No background sound playing'
            : liveMusicDisplayName(audioUrl) ?? 'Background audio');
    final room = widget.room;
    final roomTitle = host?.title.isNotEmpty == true ? host!.title : room.title;
    if (host != null && !_settingsInitialized) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _settingsInitialized) return;
        final currentHost = ref.read(liveHostProvider).host;
        if (currentHost == null) return;
        setState(() {
          _settingsInitialized = true;
          _callInsEnabled = currentHost.stageRequestsEnabled;
          final greeting =
              currentHost.greetingMessage ==
                  'Welcome to the room — settle in and share what you notice.'
              ? ''
              : currentHost.greetingMessage;
          _greetingEnabled = greeting.isNotEmpty;
          _greetingController.text = greeting;
          _bgVolume = currentHost.backgroundAudioVolume;
          _musicName = currentHost.backgroundAudioUrl == null
              ? null
              : liveMusicDisplayName(currentHost.backgroundAudioUrl!);
        });
      });
    }
    final backdropUrl = host == null ? _backdropUrl : host.coverImageUrl;

    return Scaffold(
      backgroundColor: CR.background,
      body: Stack(
        children: [
          // Backdrop
          Positioned.fill(child: Container(color: CR.background)),
          // Content
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      CR.sp4,
                      CR.sp4,
                      CR.sp4,
                      CR.sp8,
                    ),
                    child: Center(
                      child: Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // ── Header ──────────────────────────
                            Row(
                              children: [
                                _CircleBtn(
                                  icon: Icons.arrow_back,
                                  semanticLabel: 'Back to live room',
                                  onTap: () => Navigator.pop(context),
                                ),
                                const SizedBox(width: CR.sp3),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'LIVE CONTROL',
                                        style: TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFFF5A61),
                                          letterSpacing: 0.05,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text('Room settings', style: CR.h1White),
                                    ],
                                  ),
                                ),
                                // Live badge
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: CR.card,
                                    borderRadius: BorderRadius.circular(
                                      CR.radiusPill,
                                    ),
                                    border: Border.all(
                                      color: const Color(0xFF3A3A3D),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          color: CR.primary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      const Text(
                                        'Live',
                                        style: TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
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
                                      border: Border.all(
                                        color: CR.primary,
                                        width: 2,
                                      ),
                                    ),
                                    child: ClipOval(
                                      child: Avatar(
                                        photoId: hostAvatar,
                                        size: 48,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: CR.sp3),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'NOW HOSTING',
                                          style: TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFFFF5A61),
                                            letterSpacing: 0.05,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          roomTitle,
                                          style: const TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                        Text(
                                          '$listeners listeners · ${stage.length} on stage',
                                          style: const TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 14,
                                            color: Color(0xFFB8B8BC),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _CircleBtn(
                                    icon: Icons.edit,
                                    size: 18,
                                    semanticLabel: 'Edit room details',
                                    onTap: () => _editRoomDetails(
                                      host?.title ?? room.title,
                                      host?.category ?? room.category,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: CR.sp5),
                            // ── Room Backdrop ───────────────────
                            const Text('Room backdrop', style: CR.h2),
                            const SizedBox(height: 4),
                            const Text(
                              'Choose a photo from your device for every listener to see behind the stage.',
                              style: TextStyle(
                                fontFamily: CR.font,
                                fontSize: 14,
                                color: Color(0xFFB8B8BC),
                              ),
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
                                    child:
                                        (backdropUrl != null &&
                                            backdropUrl.isNotEmpty)
                                        ? Image.network(
                                            backdropUrl,
                                            fit: BoxFit.cover,
                                            errorBuilder:
                                                (
                                                  context,
                                                  error,
                                                  stackTrace,
                                                ) => const Center(
                                                  child: Icon(
                                                    Icons.broken_image_outlined,
                                                    size: 32,
                                                    color: Color(0xFFB8B8BC),
                                                  ),
                                                ),
                                          )
                                        : const Center(
                                            child: Icon(
                                              Icons.image,
                                              size: 32,
                                              color: Color(0xFFB8B8BC),
                                            ),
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
                                                border: Border.all(
                                                  color: const Color(
                                                    0xFF3A3A3D,
                                                  ),
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.image,
                                                size: 14,
                                                color: Color(0xFFFF5A61),
                                              ),
                                            ),
                                            const SizedBox(width: CR.sp2),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    _backdropName ??
                                                        'Room backdrop',
                                                    style: const TextStyle(
                                                      fontFamily: CR.font,
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                  const Text(
                                                    'Active room backdrop',
                                                    style: TextStyle(
                                                      fontFamily: CR.font,
                                                      fontSize: 11,
                                                      color: Color(0xFFB8B8BC),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (backdropUrl != null &&
                                                backdropUrl.isNotEmpty)
                                              _SmallButton(
                                                label: 'Remove',
                                                semanticLabel:
                                                    'Remove room backdrop',
                                                onTap:
                                                    hostState.busy ||
                                                        _uploadingBackdrop
                                                    ? null
                                                    : _removeBackdrop,
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: CR.sp2),
                                        GestureDetector(
                                          onTap:
                                              hostState.busy ||
                                                  _uploadingBackdrop
                                              ? null
                                              : _pickBackdrop,
                                          child: Container(
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: CR.primary,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    CR.radiusButton,
                                                  ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                _uploadingBackdrop
                                                    ? const SizedBox(
                                                        width: 14,
                                                        height: 14,
                                                        child: SkeletonBusy(),
                                                      )
                                                    : const Icon(
                                                        Icons.upload,
                                                        size: 14,
                                                        color: Colors.white,
                                                      ),
                                                const SizedBox(width: CR.sp2),
                                                Text(
                                                  _uploadingBackdrop
                                                      ? 'Uploading…'
                                                      : 'Choose image from device',
                                                  style: const TextStyle(
                                                    fontFamily: CR.font,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: CR.sp1),
                                        const Text(
                                          'JPG or PNG · Recommended landscape image',
                                          style: TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 11,
                                            color: Color(0xFFB8B8BC),
                                          ),
                                        ),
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
                              'Share music or ambient sound with everyone listening.',
                              style: TextStyle(
                                fontFamily: CR.font,
                                fontSize: 14,
                                color: Color(0xFFB8B8BC),
                              ),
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
                                        decoration: const BoxDecoration(
                                          color: CR.primary,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.music_note,
                                          size: 16,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: CR.sp2),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              audioName,
                                              style: const TextStyle(
                                                fontFamily: CR.font,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              audioUrl == null
                                                  ? 'Upload a track for everyone in the room to hear.'
                                                  : musicPlaying
                                                  ? 'Playing for room listeners · loops automatically'
                                                  : 'Paused · ready for room listeners',
                                              style: const TextStyle(
                                                fontFamily: CR.font,
                                                fontSize: 11,
                                                color: Color(0xFFB8B8BC),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (audioUrl != null) ...[
                                    const SizedBox(height: CR.sp2),
                                    // Playback controls
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        GestureDetector(
                                          onTap: hostState.busy
                                              ? null
                                              : () => _stopMusic(_bgVolume),
                                          child: Container(
                                            width: 32,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              color: CR.secondary,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: const Color(0xFF3A3A3D),
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.stop,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: CR.sp2),
                                        GestureDetector(
                                          onTap: hostState.busy
                                              ? null
                                              : () => _toggleMusic(
                                                  audioUrl,
                                                  musicPlaying,
                                                ),
                                          child: Container(
                                            width: 40,
                                            height: 40,
                                            decoration: const BoxDecoration(
                                              color: CR.primary,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              musicPlaying
                                                  ? Icons.pause
                                                  : Icons.play_arrow,
                                              size: 18,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: CR.sp2),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: CR.sp2),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: _musicUploading
                                              ? null
                                              : audioUrl == null
                                              ? _uploadSong
                                              : () => _toggleMusic(
                                                  audioUrl,
                                                  musicPlaying,
                                                ),
                                          child: Container(
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: CR.primary,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    CR.radiusButton,
                                                  ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                _musicUploading
                                                    ? const SizedBox(
                                                        width: 14,
                                                        height: 14,
                                                        child: SkeletonBusy(),
                                                      )
                                                    : const Icon(
                                                        Icons.play_arrow,
                                                        size: 14,
                                                        color: Colors.white,
                                                      ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  _musicUploading
                                                      ? (_pendingUploadedMusicUrl ==
                                                                null
                                                            ? 'Uploading…'
                                                            : 'Starting playback…')
                                                      : audioUrl == null
                                                      ? 'Choose track'
                                                      : musicPlaying
                                                      ? 'Pause for listeners'
                                                      : 'Play for listeners',
                                                  style: const TextStyle(
                                                    fontFamily: CR.font,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: CR.sp2),
                                      Expanded(
                                        child: GestureDetector(
                                          onTap:
                                              _musicUploading || hostState.busy
                                              ? null
                                              : _uploadSong,
                                          child: Container(
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: CR.secondary,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    CR.radiusButton,
                                                  ),
                                              border: Border.all(
                                                color: const Color(0xFF3A3A3D),
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.upload,
                                                  size: 14,
                                                  color: Colors.white,
                                                ),
                                                SizedBox(width: 4),
                                                Text(
                                                  'Upload song',
                                                  style: TextStyle(
                                                    fontFamily: CR.font,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_pendingUploadedMusicUrl != null &&
                                      !_musicUploading) ...[
                                    const SizedBox(height: CR.sp2),
                                    Container(
                                      padding: const EdgeInsets.all(CR.sp3),
                                      decoration: _settingsCardDec(),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Track uploaded — playback not confirmed',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: CR.sp2),
                                          const Text(
                                            'Something went wrong. Please try again.',
                                            style: TextStyle(
                                              color: Color(0xFFB8B8BC),
                                            ),
                                          ),
                                          const SizedBox(height: CR.sp2),
                                          TextButton.icon(
                                            style: TextButton.styleFrom(
                                              foregroundColor: const Color(
                                                0xFFFF777C,
                                              ),
                                              minimumSize: const Size(44, 44),
                                            ),
                                            onPressed: _musicUploading
                                                ? null
                                                : _retryUploadedMusic,
                                            icon: const Icon(
                                              Icons.refresh_rounded,
                                            ),
                                            label: const Text('Retry playback'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: CR.sp2),
                                  Container(
                                    padding: const EdgeInsets.only(top: CR.sp2),
                                    decoration: const BoxDecoration(
                                      border: Border(
                                        top: BorderSide(
                                          color: Color(0xFF3A3A3D),
                                        ),
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Background music volume',
                                                  style: TextStyle(
                                                    fontFamily: CR.font,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                                const Text(
                                                  'Applied to room listeners',
                                                  style: TextStyle(
                                                    fontFamily: CR.font,
                                                    fontSize: 10,
                                                    color: Color(0xFFB8B8BC),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Text(
                                              '${(_bgVolume * 100).round()}%',
                                              style: const TextStyle(
                                                fontFamily: CR.font,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFFFF5A61),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: CR.sp1),
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.volume_down,
                                              size: 14,
                                              color: Color(0xFFB8B8BC),
                                            ),
                                            Expanded(
                                              child: Slider(
                                                value: _bgVolume,
                                                semanticFormatterCallback: (v) =>
                                                    'Background music volume ${(v * 100).round()} percent',
                                                label:
                                                    '${(_bgVolume * 100).round()}%',
                                                onChanged: hostState.busy
                                                    ? null
                                                    : (v) {
                                                        setState(
                                                          () => _bgVolume = v,
                                                        );
                                                      },
                                                onChangeEnd: hostState.busy
                                                    ? null
                                                    : (v) =>
                                                          _saveBackgroundVolume(
                                                            audioUrl,
                                                            musicPlaying,
                                                            v,
                                                          ),
                                                activeColor: CR.primary,
                                                inactiveColor: CR.secondary,
                                              ),
                                            ),
                                            const Icon(
                                              Icons.volume_up,
                                              size: 14,
                                              color: Colors.white,
                                            ),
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
                              style: TextStyle(
                                fontFamily: CR.font,
                                fontSize: 14,
                                color: Color(0xFFB8B8BC),
                              ),
                            ),
                            const SizedBox(height: CR.sp3),
                            Container(
                              padding: const EdgeInsets.all(CR.sp4),
                              decoration: _settingsCardDec(),
                              child: Column(
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'Send greeting on join',
                                              style: TextStyle(
                                                fontFamily: CR.font,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                            ),
                                            const Text(
                                              'Visible in the live chat to new listeners',
                                              style: TextStyle(
                                                fontFamily: CR.font,
                                                fontSize: 12,
                                                color: Color(0xFFB8B8BC),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      _ToggleSwitch(
                                        value: _greetingEnabled,
                                        semanticLabel: 'Send greeting on join',
                                        onChanged: (v) => setState(
                                          () => _greetingEnabled = v,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_greetingEnabled) ...[
                                    const SizedBox(height: CR.sp4),
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        'Your greeting',
                                        style: TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: CR.sp2),
                                    TextField(
                                      controller: _greetingController,
                                      maxLines: 3,
                                      style: const TextStyle(
                                        fontFamily: CR.font,
                                        fontSize: 14,
                                        color: Colors.white,
                                      ),
                                      decoration: InputDecoration(
                                        filled: true,
                                        fillColor: CR.secondary,
                                        contentPadding: const EdgeInsets.all(
                                          12,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            CR.radiusButton,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFF3A3A3D),
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            CR.radiusButton,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFF3A3A3D),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: CR.sp2),
                                    const Text(
                                      'New listeners receive this message once per session.',
                                      style: TextStyle(
                                        fontFamily: CR.font,
                                        fontSize: 12,
                                        color: Color(0xFFB8B8BC),
                                      ),
                                    ),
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text('Manage stage', style: CR.h2),
                                      const Text(
                                        'Control every voice in the room.',
                                        style: TextStyle(
                                          fontFamily: CR.font,
                                          fontSize: 14,
                                          color: Color(0xFFB8B8BC),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ListenerCountScreen(room: room),
                                    ),
                                  ),
                                  child: Container(
                                    height: 44,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: CR.card,
                                      borderRadius: BorderRadius.circular(
                                        CR.radiusButton,
                                      ),
                                      border: Border.all(
                                        color: const Color(0xFF3A3A3D),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.people,
                                          size: 16,
                                          color: Color(0xFFFF5A61),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '$listeners',
                                          style: const TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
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
                                padding: EdgeInsets.only(
                                  bottom: i < stage.length - 1 ? CR.sp3 : 0,
                                ),
                                child: _SpeakerCard(
                                  name: speaker.name,
                                  userId: speaker.id,
                                  avatar: speaker.avatar,
                                  role: speaker.isHost
                                      ? (speaker.isMuted
                                            ? 'Host · muted'
                                            : 'Host')
                                      : speaker.isForceMuted
                                      ? 'Muted by host'
                                      : speaker.isMuted
                                      ? 'Muted'
                                      : 'Speaker · connected',
                                  isHost: speaker.isHost,
                                  isMuted: speaker.isMuted,
                                  micVolume: ref
                                      .read(liveVoiceProvider.notifier)
                                      .speakerVolume(speaker.id),
                                  volumeEnabled: ref
                                      .read(liveVoiceProvider.notifier)
                                      .speakerVolumeSupported,
                                  onMuteToggle: hostState.busy
                                      ? null
                                      : () => _toggleSpeakerMute(speaker),
                                  onVolumeChanged: (v) {
                                    setState(
                                      () => ref
                                          .read(liveVoiceProvider.notifier)
                                          .setSpeakerVolume(speaker.id, v),
                                    );
                                  },
                                  onRemove: hostState.busy
                                      ? null
                                      : () => _removeSpeaker(speaker),
                                ),
                              );
                            }),
                            const SizedBox(height: CR.sp3),
                            // Call-in requests CTA
                            GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      CallInRequestsScreen(room: room),
                                ),
                              ),
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: CR.sp4,
                                ),
                                decoration: BoxDecoration(
                                  color: CR.secondary,
                                  borderRadius: BorderRadius.circular(
                                    CR.radiusButton,
                                  ),
                                  border: Border.all(
                                    color: const Color(0xFF3A3A3D),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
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
                                    const Icon(
                                      Icons.arrow_right,
                                      size: 20,
                                      color: Color(0xFFFF5A61),
                                    ),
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
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Call-ins',
                                                style: TextStyle(
                                                  fontFamily: CR.font,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const Text(
                                                'Allow listener stage requests',
                                                style: TextStyle(
                                                  fontFamily: CR.font,
                                                  fontSize: 14,
                                                  color: Color(0xFFB8B8BC),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        _ToggleSwitch(
                                          value: _callInsEnabled,
                                          semanticLabel:
                                              'Allow listener call-ins',
                                          onChanged: (v) => setState(
                                            () => _callInsEnabled = v,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SwitchListTile.adaptive(
                                    title: const Text(
                                      'Allow comments',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    value: ref.watch(
                                      liveCommentProvider.select(
                                        (s) => s.chatMode != ChatMode.muted,
                                      ),
                                    ),
                                    onChanged: _changingComments
                                        ? null
                                        : (value) async {
                                            if (!value)
                                              _restoreMode = ref
                                                  .read(liveCommentProvider)
                                                  .chatMode;
                                            setState(
                                              () => _changingComments = true,
                                            );
                                            try {
                                              await ref
                                                  .read(
                                                    liveCommentProvider
                                                        .notifier,
                                                  )
                                                  .setChatMode(
                                                    value
                                                        ? _restoreMode
                                                        : ChatMode.muted,
                                                  );
                                            } catch (_) {
                                              if (mounted)
                                                _showMessage(
                                                  'Couldn’t change comments. Try again.',
                                                );
                                            } finally {
                                              if (mounted)
                                                setState(
                                                  () =>
                                                      _changingComments = false,
                                                );
                                            }
                                          },
                                  ),
                                  // Bible Verse Shield navigate
                                  GestureDetector(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BibleVerseShieldScreen(
                                          roomId: room.id,
                                        ),
                                      ),
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.all(CR.sp4),
                                      decoration: const BoxDecoration(
                                        border: Border(
                                          top: BorderSide(
                                            color: Color(0xFF3A3A3D),
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: CR.secondary,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: const Color(0xFF3A3A3D),
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.shield,
                                              size: 18,
                                              color: Color(0xFFFF5A61),
                                            ),
                                          ),
                                          const SizedBox(width: CR.sp3),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Bible Verse Shield',
                                                  style: TextStyle(
                                                    fontFamily: CR.font,
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                                const Text(
                                                  'Add Scripture guidance to this room',
                                                  style: TextStyle(
                                                    fontFamily: CR.font,
                                                    fontSize: 14,
                                                    color: Color(0xFFB8B8BC),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(
                                            Icons.arrow_right,
                                            size: 18,
                                            color: Color(0xFFFF5A61),
                                          ),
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
                                borderRadius: BorderRadius.circular(
                                  CR.radiusCard,
                                ),
                                border: Border.all(color: CR.primary),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: const BoxDecoration(
                                      color: CR.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.warning_amber,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: CR.sp3),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'End live session',
                                          style: TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'This ends the room for everyone on EcoCast.',
                                          style: TextStyle(
                                            fontFamily: CR.font,
                                            fontSize: 14,
                                            color: Color(0xFFB8B8BC),
                                          ),
                                        ),
                                        const SizedBox(height: CR.sp3),
                                        GestureDetector(
                                          onTap: hostState.busy
                                              ? null
                                              : _endLive,
                                          child: Container(
                                            height: 44,
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    CR.radiusButton,
                                                  ),
                                              border: Border.all(
                                                color: CR.primary,
                                              ),
                                            ),
                                            child: const Center(
                                              child: Text(
                                                'End live',
                                                style: TextStyle(
                                                  fontFamily: CR.font,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFFF92E2F),
                                                ),
                                              ),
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
                  ),
                ),
                // ── Bottom Save Bar ─────────────────────
                Container(
                  padding: EdgeInsets.fromLTRB(
                    CR.sp4,
                    CR.sp3,
                    CR.sp4,
                    CR.sp3 + MediaQuery.of(context).padding.bottom,
                  ),
                  decoration: const BoxDecoration(
                    color: CR.background,
                    border: Border(top: BorderSide(color: Color(0xFF3A3A3D))),
                  ),
                  child: Center(
                    child: Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: GestureDetector(
                        onTap: hostState.busy ? null : _saveSettings,
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: CR.primary,
                            borderRadius: BorderRadius.circular(
                              CR.radiusButton,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              hostState.busy ? 'Saving…' : 'Save changes',
                              style: const TextStyle(
                                fontFamily: CR.font,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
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

  Future<void> _endLive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CR.card,
        title: const Text('End live session?', style: CR.h2),
        content: const Text(
          'This ends the room for everyone on EcoCast.',
          style: CR.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: CR.bodyBold),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'End live',
              style: TextStyle(
                color: Color(0xFFF92E2F),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final endRequest = widget.onEndRequest;
    if (endRequest == null) {
      _showMessage('End the room using the host controls.');
      return;
    }
    // Pop settings first, then let the parent finalize any mixed recording
    // and close LiveKit. A direct endLive() here orphaned active Egress jobs.
    Navigator.of(context).pop();
    await endRequest();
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
  final String userId;
  const _SpeakerCard({
    required this.userId,
    required this.name,
    required this.avatar,
    required this.role,
    required this.isHost,
    required this.isMuted,
    required this.micVolume,
    required this.volumeEnabled,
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
  final bool volumeEnabled;
  final VoidCallback? onMuteToggle;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback? onRemove;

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
                          color: isMuted
                              ? CR.secondary
                              : const Color(0xFF3D3D40),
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
                    LiveIdentity(
                      userId,
                      Text(
                        name,
                        style: const TextStyle(
                          fontFamily: CR.font,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Text(
                      role,
                      style: const TextStyle(
                        fontFamily: CR.font,
                        fontSize: 14,
                        color: Color(0xFFB8B8BC),
                      ),
                    ),
                  ],
                ),
              ),
              // HOST badge or mute button
              if (isHost)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: CR.primary,
                    borderRadius: BorderRadius.circular(CR.radiusPill),
                  ),
                  child: const Text(
                    'HOST',
                    style: TextStyle(
                      fontFamily: CR.font,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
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
                      border: isMuted
                          ? null
                          : Border.all(color: const Color(0xFF3A3A3D)),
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
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF3A3A3D))),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        volumeEnabled
                            ? 'YOUR PLAYBACK LEVEL'
                            : 'PLAYBACK LEVEL',
                        style: const TextStyle(
                          fontFamily: CR.font,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFB8B8BC),
                          letterSpacing: 0.05,
                        ),
                      ),
                      Text(
                        volumeEnabled
                            ? '${(micVolume * 100).round()}%'
                            : 'Unavailable',
                        style: const TextStyle(
                          fontFamily: CR.font,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFF5A61),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: CR.sp2),
                  Row(
                    children: [
                      const Icon(
                        Icons.volume_down,
                        size: 18,
                        color: Color(0xFFB8B8BC),
                      ),
                      Expanded(
                        child: Slider(
                          value: micVolume,
                          semanticFormatterCallback: (v) =>
                              '$name playback volume ${(v * 100).round()} percent',
                          onChanged: volumeEnabled ? onVolumeChanged : null,
                          activeColor: CR.primary,
                          inactiveColor: CR.secondary,
                        ),
                      ),
                      const Icon(
                        Icons.volume_up,
                        size: 18,
                        color: Colors.white,
                      ),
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
                        child: Text(
                          'Remove from stage',
                          style: TextStyle(
                            fontFamily: CR.font,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF92E2F),
                          ),
                        ),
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
  const _ToggleSwitch({
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return CRToggle(
      value: value,
      onChanged: onChanged,
      semanticLabel: semanticLabel,
    );
  }
}

// ─── Small Button ──────────────────────────────────────────

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return CRPressable(
      onTap: onTap,
      enabled: onTap != null,
      semanticLabel: semanticLabel ?? label,
      borderRadius: CR.radiusButton,
      color: Colors.transparent,
      borderColor: const Color(0xFF3A3A3D),
      minHeight: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: CR.font,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ─── Circle Button ─────────────────────────────────────────

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({
    required this.icon,
    this.size = 20,
    required this.onTap,
    this.semanticLabel = 'Back to live room',
  });

  final IconData icon;
  final double size;
  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return CRPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      tooltip: semanticLabel,
      borderRadius: 22,
      color: const Color(0xFF1A1A1C),
      borderColor: const Color(0xFF3A3A3D),
      minWidth: 44,
      minHeight: 44,
      child: Icon(icon, size: size, color: Colors.white),
    );
  }
}
