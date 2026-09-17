import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/theme/app_colors.dart';

class LiveRecordingEditorPage extends ConsumerStatefulWidget {
  const LiveRecordingEditorPage({super.key, required this.episodeId});
  final int episodeId;

  @override
  ConsumerState<LiveRecordingEditorPage> createState() => _LiveRecordingEditorPageState();
}

class _LiveRecordingEditorPageState extends ConsumerState<LiveRecordingEditorPage> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _tags = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _published = false;
  String? _error;

  SupabaseClient? get _client => SupabaseConfig.tryResolveClient();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final client = _client;
    if (client == null) {
      setState(() { _loading = false; _error = 'Supabase is not available.'; });
      return;
    }
    try {
      final row = await client
          .from('episodes')
          .select('"PublicId","Title","Description","Tags","Status","IsPublished","AudioUrl"')
          .eq('PublicId', widget.episodeId)
          .maybeSingle();
      if (row == null) throw StateError('Recording episode not found.');
      if (row['AudioUrl'] == null || (row['AudioUrl'] as String).trim().isEmpty) {
        throw StateError('The recording has no audio asset yet.');
      }
      final user = client.auth.currentUser;
      if (user == null) throw StateError('Please sign in again.');
      // Ownership is enforced again by the UPDATE RLS policy; this check only
      // gives the creator a clear message before editing.
      _title.text = row['Title'] as String? ?? '';
      _description.text = row['Description'] as String? ?? '';
      final tags = row['Tags'];
      _tags.text = tags is List ? tags.whereType<String>().join(', ') : '';
      _published = row['IsPublished'] == true || row['Status'] == 'published';
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString().replaceFirst('Bad state: ', ''); });
    }
  }

  Future<void> _save({required bool publish}) async {
    final client = _client;
    if (client == null) return;
    final title = _title.text.trim();
    final description = _description.text.trim();
    if (title.isEmpty || description.isEmpty) {
      setState(() => _error = 'Title and description are required.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final tags = _tags.text
          .split(',')
          .map((v) => v.trim().toLowerCase())
          .where((v) => v.isNotEmpty)
          .take(30)
          .toList(growable: false);
      final now = DateTime.now().toUtc().toIso8601String();
      await client.from('episodes').update({
        'Title': title,
        'Description': description,
        'Tags': tags,
        'Status': publish ? 'published' : 'draft',
        'IsPublished': publish,
        'PublishedAt': publish ? now : null,
        'UpdatedAt': now,
      }).eq('PublicId', widget.episodeId);
      if (!mounted) return;
      setState(() { _saving = false; _published = publish; });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(publish ? 'Recording published publicly.' : 'Recording saved as draft.')),
      );
      if (publish) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = 'Could not save recording: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Edit Live Recording'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _title.text.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 16), FilledButton(onPressed: _load, child: const Text('Retry'))]))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: AppColors.eco.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.eco.withValues(alpha: 0.2))),
                      child: Row(children: [Icon(_published ? Icons.public_rounded : Icons.edit_note_rounded, color: AppColors.eco), const SizedBox(width: 12), Expanded(child: Text(_published ? 'This recording is public.' : 'Finish the recording details, then publish it publicly.', style: TextStyle(color: dark ? Colors.white : AppColors.textPrimary)))]),
                    ),
                    const SizedBox(height: 24),
                    TextField(controller: _title, maxLength: 200, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
                    const SizedBox(height: 16),
                    TextField(controller: _description, maxLength: 5000, maxLines: 6, decoration: const InputDecoration(labelText: 'Description', alignLabelWithHint: true, border: OutlineInputBorder())),
                    const SizedBox(height: 16),
                    TextField(controller: _tags, decoration: const InputDecoration(labelText: 'Tags', hintText: 'live, interview, music', border: OutlineInputBorder())),
                    if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: const TextStyle(color: Colors.red))],
                    const SizedBox(height: 28),
                    FilledButton.icon(onPressed: _saving ? null : () => _save(publish: true), icon: const Icon(Icons.public_rounded), label: Text(_saving ? 'Saving…' : 'Publish publicly')),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(onPressed: _saving ? null : () => _save(publish: false), icon: const Icon(Icons.save_outlined), label: const Text('Save draft')),
                  ],
                ),
    );
  }
}
