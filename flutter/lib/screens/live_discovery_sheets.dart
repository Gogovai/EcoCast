import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../features/live/live_data.dart';

/// Shown when a listener taps Go Live — they must become a creator first.
class BecomeCreatorSheet extends StatelessWidget {
  const BecomeCreatorSheet({super.key, required this.onBecomeCreator});

  final VoidCallback onBecomeCreator;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.purpleDark.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.mic_off_rounded,
              size: 28,
              color: AppColors.purpleLight,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'You are not a creator yet',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Only creators can host live rooms. Become a creator to start "
            "your own room — you'll fill in your details and request approval.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.zinc400,
            ),
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: onBecomeCreator,
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [AppColors.purpleDark, AppColors.purple],
                ),
              ),
              child: const Center(
                child: Text(
                  'Become a Creator',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Not now',
              style: TextStyle(fontSize: 12, color: AppColors.zinc500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Go Live setup sheet — topic, description, category and hashtags, then the
/// room starts immediately (mirrors the premium Live tab flow).
class GoLiveSheet extends StatefulWidget {
  const GoLiveSheet({super.key, required this.onGoLive});

  final Future<void> Function(
    String title,
    String description,
    String category,
    List<String> tags,
  ) onGoLive;

  @override
  State<GoLiveSheet> createState() => _GoLiveSheetState();
}

class _GoLiveSheetState extends State<GoLiveSheet> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _tagsController = TextEditingController();
  String _category = 'Technology';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  List<String> get _tags => _tagsController.text
      .split(',')
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .map((t) => t.startsWith('#') ? t.substring(1) : t)
      .toList();

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty || _saving) return;
    setState(() => _saving = true);
    await widget.onGoLive(
      title,
      _descriptionController.text.trim(),
      _category,
      _tags,
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      decoration: BoxDecoration(
        color: AppColors.zinc900,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Go Live',
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Set up your room — it starts the moment you tap Go Live.',
              style: TextStyle(fontSize: 12, color: AppColors.zinc400),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _titleController,
              maxLength: 60,
              textInputAction: TextInputAction.next,
              style: TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Topic',
                hintText: 'e.g. Startup Stories — Live Q&A',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              maxLength: 300,
              style: TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'What is this room about?',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Category',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in liveCategories)
                  if (c != 'All')
                    GestureDetector(
                      onTap: () => setState(() => _category = c),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _category == c
                              ? AppColors.purpleDark.withValues(alpha: 0.2)
                              : AppColors.zinc800,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _category == c
                                ? AppColors.purple.withValues(alpha: 0.2)
                                : Colors.white.withValues(alpha: 0.05),
                          ),
                        ),
                        child: Text(
                          c,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _category == c
                                ? AppColors.purpleLight
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _tagsController,
              textInputAction: TextInputAction.done,
              style: TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Hashtags',
                hintText: 'tech, startups, founder (comma separated)',
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: GestureDetector(
                onTap:
                    _titleController.text.trim().isEmpty || _saving
                        ? null
                        : _submit,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [AppColors.purpleDark, AppColors.purple],
                    ),
                  ),
                  child: Center(
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Go Live',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
