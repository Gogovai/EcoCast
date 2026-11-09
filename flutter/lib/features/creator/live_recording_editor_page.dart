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
  bool _publishPodcastAfterEpisode = false;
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

  /// Secure legacy drafts created by the old public-audio finalizer.
  /// Keep owner authorization on every database/storage action; never
  /// delete a public object used by a published episode.
  Future<String> _secureLegacyDraft(
    SupabaseClient client,
    String userId,
    String audioUrl,
  ) async {
    final path = legacyPublicRecordingPath(audioUrl, userId);
    if (path == null) return audioUrl;

    final otherPublicEpisodes = await client
        .from('episodes')
        .select('"PublicId"')
        .eq('AudioUrl', audioUrl)
        .eq('IsPublished', true)
        .limit(1);
    if (otherPublicEpisodes.isNotEmpty) {
      throw StateError(
        'This draft audio is also in use by a published episode. '
        'Contact support before moving the file.',
      );
    }

    final privateBucket = client.storage.from('recording-drafts');
    if (!await privateBucket.exists(path)) {
      // If metadata update failed on a previous attempt, the private copy
      // may already exist. Never replace that copy with unknown bytes.
      await client.storage.from('audio').move(
        path,
        path,
        destinationBucket: 'recording-drafts',
      );
    } else if (await client.storage.from('audio').exists(path)) {
      await client.storage.from('audio').remove([path]);
    }

    final privateLocator = 'recording-drafts/$path';
    final updated = await client
        .from('episodes')
        .update({'AudioUrl': privateLocator})
        .eq('PublicId', widget.episodeId)
        .eq('CreatorId', userId)
        .eq('AudioUrl', audioUrl)
        .eq('IsPublished', false)
        .select('"AudioUrl"')
        .maybeSingle();
    if (updated == null || updated['AudioUrl'] != privateLocator) {
      throw StateError(
        'Recording moved to private Storage but the episode needs '
        'reconciliation. Reload to try again.',
      );
    }
    return privateLocator;
  }

  Future<void> _loadEpisode() async {
    final client = _client;
    if (client == null) {
      setState(() {
        _loading = false;
        _error = 'Supabase is not available.';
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
      _originalAudioUrl = _published
          ? audioUrl
          : await _secureLegacyDraft(client, userId, audioUrl);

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
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  /// Creates only a podcast owned by the current user. If the subsequent
  /// episode update fails, retain its UUID locally so retry does not create
  /// duplicate podcasts. The podcast starts private even when publishing;
  /// making the show public is the final step after episode publication.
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

  Future<bool> _confirmPublishDraftPodcast() async {
    if (!mounted) return false;
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Publish podcast and recording?'),
        content: const Text(
          'This podcast is currently private or a draft. '
          'Publishing the recording will also make the podcast public.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Publish both'),
          ),
        ],
      ),
    ) ?? false;
  }

  Future<String?> _resolveDestinationPodcast(
    SupabaseClient client,
    String userId, {
    required bool publish,
  }) async {
    _publishPodcastAfterEpisode = false;
    if (_destination == RecordingDestination.standalone) {
      return null;
    }

    if (_destination == RecordingDestination.newPodcast) {
      _publishPodcastAfterEpisode = publish;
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
      final approved = await _confirmPublishDraftPodcast();
      if (!approved) {
        throw StateError('Podcast publication was cancelled.');
      }
      _publishPodcastAfterEpisode = true;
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
    String? newPublicCopyPath;
    var copiedThisAttempt = false;
    var databaseConfirmed = false;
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
      // Private drafts must never become discoverable until the audio is
      // copied to the existing public bucket and the database URL updated.
      final draftPath = publish
          ? privateRecordingPath(_originalAudioUrl ?? '', userId)
          : null;
      String? promotedAudioUrl;
      if (draftPath != null) {
        final parts = draftPath.split('/');
        if (parts.length != 2 || parts[0] != userId) {
          throw StateError('Recording path does not belong to this creator.');
        }
        // A retry may follow a successful copy and a lost database response.
        // Reuse an identical existing object; never overwrite an arbitrary file.
        final folder = parts[0];
        final filename = parts[1];
        final privateRows = await client.storage
            .from('recording-drafts')
            .list(path: folder, searchOptions: SearchOptions(search: filename));
        final privateFile = privateRows.where((e) => e.name == filename).firstOrNull;
        if (privateFile == null) {
          throw StateError('The private draft recording is missing.');
        }
        final publicRows = await client.storage
            .from('audio').list(path: folder, searchOptions: SearchOptions(search: filename));
        final publicFile = publicRows.where((e) => e.name == filename).firstOrNull;
        if (publicFile == null) {
          await client.storage.from('recording-drafts').copy(
            draftPath,
            draftPath,
            destinationBucket: 'audio',
          );
          copiedThisAttempt = true;
        } else {
          final privateSize = privateFile.metadata?['size'];
          final publicSize = publicFile.metadata?['size'];
          if (privateSize == null || publicSize == null ||
              privateSize.toString() != publicSize.toString()) {
            throw StateError(
              'A different audio file already exists at the public path. '
              'Publication was stopped to prevent overwriting it.',
            );
          }
        }
        newPublicCopyPath = draftPath;
        promotedAudioUrl = client.storage.from('audio').getPublicUrl(draftPath);
      }
      // One server-side transaction publishes the episode and, when
      // explicitly approved, its parent podcast. The RPC re-verifies
      // ownership and locks both rows before updating them.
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
          'p_publish_podcast': _publishPodcastAfterEpisode,
        },
      );
      if (response is! Map) {
        throw StateError('Server did not confirm recording save.');
      }
      final saved = Map<String, dynamic>.from(response);
      databaseConfirmed = true;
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
      if (newPublicCopyPath != null) {
        _originalAudioUrl = saved['AudioUrl'] as String?;
        // The private copy is now redundant. Failure to delete it does not
        // make it publicly visible and must not undo a published episode.
        try {
          await client.storage
              .from('recording-drafts').remove([newPublicCopyPath]);
        } catch (_) {
          // Owner can remove an orphaned draft in a future cleanup pass.
        }
      }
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
      // Check actual server state before any compensating deletion. A
      // timed-out response may have committed successfully; never delete
      // a published file or an object created by a prior successful attempt.
      if (newPublicCopyPath != null &&
          copiedThisAttempt &&
          !databaseConfirmed) {
        try {
          final current = await client
              .from('episodes')
              .select('"IsPublished","AudioUrl"')
              .eq('PublicId', widget.episodeId)
              .eq('CreatorId', client.auth.currentUser?.id ?? '')
              .maybeSingle();
          final url = client.storage.from('audio').getPublicUrl(newPublicCopyPath);
          if (current != null &&
              (current['IsPublished'] != true || current['AudioUrl'] != url)) {
            await client.storage.from('audio').remove([newPublicCopyPath]);
          }
        } catch (_) {
          // Keep the file if the server cannot prove it is safe to remove;
          // retry/reconciliation can inspect the draft without data loss.
        }
      }
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save recording: $e';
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
            'Draft podcasts remain private when saving a draft. '
            'Publishing under a draft podcast asks for your approval '
            'to publish the show and episode together.',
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
            'Saving a draft also keeps the new podcast private. '
            'Publish publicly to release both. Defaults: category Other, '
            'language English; customize the show in Creator Studio.',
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
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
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
                if (!_published)
                  OutlinedButton.icon(
                    onPressed: _saving ? null : () => _save(publish: false),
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
