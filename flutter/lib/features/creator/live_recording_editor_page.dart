import 'dart:async';
import 'package:just_audio/just_audio.dart' as audio;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/widgets/skeleton.dart';
import '../discover/discover_provider.dart';
import '../home/home_provider.dart';
import 'recording_destination.dart';
import 'live_recording_storage.dart';

class LiveRecordingEditorPage extends ConsumerStatefulWidget {
  const LiveRecordingEditorPage({super.key, required this.episodeId});
  final int episodeId;

  @override
  ConsumerState<LiveRecordingEditorPage> createState() =>
      _LiveRecordingEditorPageState();
}

class _LiveRecordingEditorPageState
    extends ConsumerState<LiveRecordingEditorPage> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _tagsController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _published = false;
  String? _originalAudioUrl;
  String? _error;
  String? _podcastsError;
  RecordingDestination _destination = RecordingDestination.standalone;
  List<OwnedRecordingPodcast> _availablePodcasts = const [];
  String? _selectedPodcastId;
  String? _createdPodcastId;
  final _newPodcastTitleController = TextEditingController();
  final _newPodcastDescriptionController = TextEditingController();

  SupabaseClient? get _client => SupabaseConfig.tryResolveClient();

  @override
  void initState() {
    super.initState();
    _loadEpisode();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _tagsController.dispose();
    _newPodcastTitleController.dispose();
    _newPodcastDescriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadEpisode() async {
    final client = _client;
    if (client == null) {
      setState(() {
        _loading = false;
        _error = 'Recording unavailable. Please try again.';
      });
      return;
    }
    try {
      final userId = client.auth.currentUser?.id;
      if (userId == null) throw StateError('Sign in to edit your recordings.');
      final row = await client
          .from('episodes')
          .select('"PublicId","Title","Description","Tags","Status","IsPublished","AudioUrl","PodcastId"')
          .eq('PublicId', widget.episodeId)
          .eq('CreatorId', userId)
          .maybeSingle();
      if (row == null) throw StateError('Recording episode not found.');
      final audioUrl = row['AudioUrl'] as String?;
      if (audioUrl == null || audioUrl.trim().isEmpty) {
        throw StateError('The recording audio is not available yet.');
      }
      _titleController.text = row['Title'] as String? ?? '';
      _descriptionController.text = row['Description'] as String? ?? '';
      final tags = row['Tags'];
      _tagsController.text = tags is List
          ? tags.whereType<String>().join(', ')
          : '';
      _published = row['IsPublished'] == true || row['Status'] == 'published';
      // Never treat a hidden database row as private when its file is public.
      // Migrate legacy URLs to an owner-scoped private review copy before
      // allowing the creator to publish or save the recording.
      _originalAudioUrl = _published
          ? audioUrl
          : await LiveRecordingStorage(client).prepareLegacyDraft(
              episodeId: widget.episodeId,
              ownerId: userId,
              audioUrl: audioUrl,
            );

      // Only podcasts owned by the signed-in creator are valid destinations.
      // A missing podcast list must not block editing a standalone episode.
      List<OwnedRecordingPodcast> owned = const [];
      String? podcastError;
      try {
        final rows = await client
            .from('podcasts')
            .select('"Id","Title","IsPublic","Status"')
            .eq('CreatorId', userId)
            .order('CreatedAt', ascending: false);
        owned = [
          for (final p in rows)
            OwnedRecordingPodcast(
              id: p['Id'] as String,
              title: p['Title'] as String? ?? 'Untitled podcast',
              isPublic: p['IsPublic'] == true,
              status: p['Status'] as String? ?? 'draft',
            ),
        ];
      } catch (error) {
        podcastError = 'Could not load your podcasts. Retry this page.';
      }
      if (!mounted) return;
      final existingId = row['PodcastId'] as String?;
      final ownedId = owned.any((p) => p.id == existingId)
          ? existingId
          : null;
      setState(() {
        _availablePodcasts = owned;
        _podcastsError = podcastError;
        _selectedPodcastId = ownedId;
        _destination = ownedId == null
            ? RecordingDestination.standalone
            : RecordingDestination.existingPodcast;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Something went wrong. Please try again.';
        });
      }
    }
  }

  /// Creates only a podcast owned by the current user. If the subsequent
  /// episode update fails, retain its UUID locally so retry does not create
  /// duplicate podcasts. The new show starts as a private draft and is
  /// published atomically with the recording only after explicit approval.
  Future<String> _createRecordingPodcast(
    SupabaseClient client,
    String userId,
  ) async {
    if (_createdPodcastId != null) return _createdPodcastId!;
    final title = _newPodcastTitleController.text.trim();
    final description = _newPodcastDescriptionController.text.trim();
    if (title.length < 3 || title.length > 120) {
      throw StateError('Enter a new podcast title between 3 and 120 characters.');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final created = await client
        .from('podcasts')
        .insert({
          'CreatorId': userId,
          'Title': title,
          'Description': description,
          'Category': 'Other',
          'Language': 'en',
          'IsPublic': false,
          'IsVerified': false,
          'FollowersCount': 0,
          'EpisodeCount': 0,
          'TotalPlays': 0,
          'Status': 'draft',
          'PublishedAt': null,
          'CreatedAt': now,
          'UpdatedAt': now,
        })
        .select('"Id"')
        .single();
    final id = created['Id'] as String?;
    if (id == null || id.isEmpty) {
      throw StateError('Podcast creation was not confirmed.');
    }
    _createdPodcastId = id;
    return id;
  }

  Future<String?> _resolveDestinationPodcast(
    SupabaseClient client,
    String userId, {
    required bool publish,
  }) async {
    if (_destination == RecordingDestination.standalone) {
      return null;
    }

    if (_destination == RecordingDestination.newPodcast) {
      final created = await _createRecordingPodcast(client, userId);
      return resolveRecordingPodcastId(
        _destination,
        newlyCreatedPodcastId: created,
      );
    }

    final podcastId = resolveRecordingPodcastId(
      _destination,
      existingPodcastId: _selectedPodcastId,
    );
    // Never trust a dropdown selection as authorization. Verify the
    // selected podcast still belongs to this creator at save time.
    final owned = await client
        .from('podcasts')
        .select('"Id","IsPublic","Status"')
        .eq('Id', podcastId!)
        .eq('CreatorId', userId)
        .maybeSingle();
    if (owned == null) {
      throw StateError('The chosen podcast is no longer yours.');
    }
    if (publish &&
        (owned['IsPublic'] != true || owned['Status'] != 'published')) {
      throw StateError(
        'Publish this podcast in Creator Studio before adding a '
        'public episode, or choose a public podcast.',
      );
    }
    return podcastId;
  }

  Future<void> _save({required bool publish}) async {
    final client = _client;
    if (client == null) return;
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    if (title.isEmpty || description.isEmpty) {
      setState(() => _error = 'Title and description are required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final tags = _tagsController.text
          .split(',')
          .map((tag) => tag.trim().toLowerCase())
          .where((tag) => tag.isNotEmpty)
          .take(30)
          .toList(growable: false);
      final userId = client.auth.currentUser?.id;
      if (userId == null) throw StateError('Sign in to edit your recordings.');
      // The creator explicitly decides whether this is a standalone
      // episode, belongs to a verified owned show, or creates a new show.
      // Never infer the destination from the podcast implicitly created by
      // old finalize-live-recording versions.
      final destinationPodcastId = await _resolveDestinationPodcast(
        client,
        userId,
        publish: publish,
      );
      // Private drafts must be promoted to public Storage before the
      // database can mark the episode discoverable. Owner-scoped copy avoids
      // reading large recordings into browser memory.
      final draftPath = publish
          ? privateRecordingPath(_originalAudioUrl ?? '', userId)
          : null;
      String? promotedAudioUrl;
      if (draftPath != null) {
        promotedAudioUrl = await LiveRecordingStorage(client)
            .copyForPublication(draftLocator: _originalAudioUrl!, ownerId: userId);
      }
      // Postgres commits the episode and newly created podcast together.
      // It rechecks creator ownership and refuses to publish a private audio
      // locator as though it were a publicly accessible track.
      final response = await client.rpc(
        'save_live_recording_review',
        params: {
          'p_episode_id': widget.episodeId,
          'p_title': title,
          'p_description': description,
          'p_tags': tags,
          'p_podcast_id': destinationPodcastId,
          'p_audio_url': promotedAudioUrl,
          'p_publish': publish,
          'p_publish_podcast':
              publish && _destination == RecordingDestination.newPodcast,
        },
      );
      if (response is! Map) {
        throw StateError('Server did not confirm recording save.');
      }
      final saved = Map<String, dynamic>.from(response);
      if (saved['PodcastId'] != destinationPodcastId) {
        throw StateError('Server did not confirm the episode destination.');
      }
      if (publish &&
          (saved['IsPublished'] != true ||
              saved['Status'] != 'published' ||
              (saved['AudioUrl'] as String? ?? '').trim().isEmpty)) {
        throw StateError(
          'The server did not confirm a playable public recording.',
        );
      }
      _originalAudioUrl = saved['AudioUrl'] as String?;
      if (!mounted) return;
      // The Discover tab remains mounted inside an IndexedStack. Invalidate
      // its cached feeds so a just-published recording can be discovered.
      if (publish) {
        ref.invalidate(newEpisodesProvider);
        ref.invalidate(discoverShelvesProvider);
      }
      setState(() {
        _saving = false;
        _published = publish;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            publish ? 'Recording published publicly.' : 'Recording saved as draft.',
          ),
        ),
      );
      // When a host stops a recording but keeps the room live, return to
      // the room. After End Live, the room route was replaced, so popping
      // returns to the previous screen. On a direct editor link, use Home.
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        context.go(AppRoutes.home);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save this recording. Please try again.';
        });
      }
    }
  }

  Widget _destinationPicker() {
    Widget choice(RecordingDestination value, String label, IconData icon) {
      return ChoiceChip(
        key: Key('recording_destination_${value.name}'),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Text(label),
          ],
        ),
        selected: _destination == value,
        onSelected: _saving
            ? null
            : (_) => setState(() => _destination = value),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Where should this episode appear?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Choose a destination before saving or publishing your recording.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            choice(
              RecordingDestination.standalone,
              'Standalone',
              Icons.audiotrack_rounded,
            ),
            choice(
              RecordingDestination.existingPodcast,
              'My podcast',
              Icons.podcasts_rounded,
            ),
            choice(
              RecordingDestination.newPodcast,
              'New podcast',
              Icons.add_circle_outline,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_destination == RecordingDestination.standalone)
          const Text(
            'Publish as a standalone episode on Discover, without linking '
            'it to a podcast.',
          ),
        if (_destination == RecordingDestination.existingPodcast) ...[
          if (_podcastsError != null)
            Text(_podcastsError!, style: const TextStyle(color: Colors.red)),
          if (_availablePodcasts.isEmpty)
            const Text(
              'You have no podcasts yet. Choose New podcast to create one.',
            )
          else
            DropdownButtonFormField<String>(
              key: const Key('recording_existing_podcast_picker'),
              initialValue: _availablePodcasts
                      .any((p) => p.id == _selectedPodcastId)
                  ? _selectedPodcastId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Select your podcast',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final p in _availablePodcasts)
                  DropdownMenuItem<String>(
                    value: p.id,
                    child: Text(
                      p.discoverable ? p.title : '${p.title} (not public)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _selectedPodcastId = value),
            ),
          const SizedBox(height: 6),
          const Text(
            'Only public, published podcasts can host a public episode. '
            'You can also save an unpublished episode draft.',
          ),
        ],
        if (_destination == RecordingDestination.newPodcast) ...[
          TextField(
            key: const Key('recording_new_podcast_title'),
            controller: _newPodcastTitleController,
            enabled: !_saving && _createdPodcastId == null,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'New podcast title',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _newPodcastDescriptionController,
            enabled: !_saving && _createdPodcastId == null,
            maxLines: 3,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Podcast description (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const Text(
            'A new podcast starts private. Press Publish publicly to publish '
            'both the podcast and recording together; Save draft keeps them '
            'private. You can edit details in Creator Studio.',
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        body: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: const [
            SkeletonBlock(width: 220, height: 24),
            SizedBox(height: 20),
            SkeletonBlock(height: 48, radius: AppRadius.m),
            SizedBox(height: 12),
            SkeletonBlock(height: 120, radius: AppRadius.m),
            SizedBox(height: 12),
            SkeletonBlock(height: 48, radius: AppRadius.m),
          ],
        ),
      );
    }
    if (_error != null && _titleController.text.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Live Recording')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _loadEpisode, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Edit Live Recording')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          ((MediaQuery.sizeOf(context).width - 720) / 2).clamp(20.0, double.infinity).toDouble(), 16,
          ((MediaQuery.sizeOf(context).width - 720) / 2).clamp(20.0, double.infinity).toDouble(), 40),
        children: [
          if (!_published && _originalAudioUrl != null)
            RecordingPreview(locator: _originalAudioUrl!),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Icon(
                  _published ? Icons.public_rounded : Icons.edit_note_rounded,
                  color: AppColors.eco,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _published
                        ? 'This recording is public.'
                        : 'Review the recording details before publishing it publicly.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _titleController,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _descriptionController,
                  maxLength: 5000,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _tagsController,
                  decoration: const InputDecoration(
                    labelText: 'Tags',
                    hintText: 'live, interview, music',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 18),
                _destinationPicker(),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _saving ? null : () => _save(publish: true),
                  icon: const Icon(Icons.public_rounded),
                  label: Text(_saving ? 'Saving...' : 'Publish publicly'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _saving || _published ? null : () => _save(publish: false),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save draft'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class RecordingPreview extends StatefulWidget {
  const RecordingPreview({super.key, required this.locator});
  final String locator;
  @override
  State<RecordingPreview> createState() => RecordingPreviewState();
}

class RecordingPreviewState extends State<RecordingPreview> {
  final _player = audio.AudioPlayer();
  bool _loading = false;
  bool _failed = false;

  Future<void> _toggle() async {
    if (_loading) return;
    setState(() { _loading = true; _failed = false; });
    try {
      if (_player.playing && _player.processingState != audio.ProcessingState.completed) {
        await _player.pause();
        return;
      }
      final client = SupabaseConfig.tryResolveClient();
      final owner = client?.auth.currentUser?.id;
      final path = privateRecordingPath(widget.locator, owner ?? '');
      if (client == null || path == null) throw StateError('Unavailable');
      if (_player.processingState == audio.ProcessingState.idle) {
        final url = await client.storage.from('recording-drafts').createSignedUrl(path, 600);
        if (!mounted) return;
        await _player.setUrl(url);
      }
      if (!mounted) return;
      if (_player.processingState == audio.ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      if (!mounted) return;
      setState(() => _loading = false);
      await _player.play();
    } catch (_) {
      if (mounted) {
        await _player.stop();
        if (mounted) setState(() => _failed = true);
      }
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<audio.PlayerState>(
    stream: _player.playerStateStream,
    builder: (context, snapshot) {
      final playing = snapshot.data?.playing == true &&
          snapshot.data?.processingState != audio.ProcessingState.completed;
      return ListTile(
        onTap: _loading ? null : _toggle,
        leading: Icon(playing ? Icons.pause_circle : Icons.play_circle, color: AppColors.eco),
        title: Text(_failed ? 'Retry preview' : playing ? 'Pause preview' : 'Play recording'),
        subtitle: _loading ? const SkeletonBlock(height: 8) : StreamBuilder<Duration>(
          stream: _player.positionStream,
          builder: (_, position) => LinearProgressIndicator(
            value: ((position.data?.inMilliseconds ?? 0) /
                ((_player.duration?.inMilliseconds ?? 0) + 1)).clamp(0.0, 1.0),
          ),
        ),
      );
    },
  );
}
