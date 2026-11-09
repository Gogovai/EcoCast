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
  String? _error;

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
    super.dispose();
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
          .select('"PublicId","Title","Description","Tags","Status","IsPublished","AudioUrl"')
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
      if (mounted) {
        setState(() {
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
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
      if (publish) {
        final current = await client
            .from('episodes')
            .select('"PodcastId"')
            .eq('PublicId', widget.episodeId)
            .eq('CreatorId', userId)
            .maybeSingle();
        if (current == null) {
          throw StateError('Recording not found or you do not own it.');
        }
        final podcastId = current['PodcastId'] as String?;
        if (podcastId != null) {
          final podcast = await client
              .from('podcasts')
              .select('"IsPublic","Status"')
              .eq('Id', podcastId)
              .maybeSingle();
          if (podcast == null ||
              podcast['IsPublic'] != true ||
              podcast['Status'] != 'published') {
            throw StateError(
              'The recording belongs to an unpublished or private podcast. '
              'Publish that podcast before making this episode discoverable.',
            );
          }
        }
      }
      final now = DateTime.now().toUtc().toIso8601String();
      final updates = <String, dynamic>{
        'Title': title,
        'Description': description,
        'Tags': tags,
        'Status': publish ? 'published' : 'draft',
        'IsPublished': publish,
        'UpdatedAt': now,
      };
      // Preserve the original publish timestamp when editing an already
      // public recording. A draft has no public publish timestamp.
      if (!publish) {
        updates['PublishedAt'] = null;
      } else if (!_published) {
        updates['PublishedAt'] = now;
      }
      final saved = await client
          .from('episodes')
          .update(updates)
          .eq('PublicId', widget.episodeId)
          .eq('CreatorId', userId)
          .select('"PublicId","Status","IsPublished","AudioUrl"')
          .maybeSingle();
      if (saved == null) {
        throw StateError('Recording not found or you do not own it.');
      }
      if (publish &&
          (saved['IsPublished'] != true ||
              saved['Status'] != 'published' ||
              (saved['AudioUrl'] as String? ?? '').trim().isEmpty)) {
        throw StateError(
          'The server did not confirm a playable public recording.',
        );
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
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save recording: $e';
        });
      }
    }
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
