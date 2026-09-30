import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import 'bible_models.dart';
import 'bible_repository.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Bible Version Compare — side-by-side comparison of 5 versions.
///
/// Shows the same scripture in KJV, NKJV, NIV, NASB, NLT simultaneously.
/// Useful for hosts who want to show multiple translations.
/// ═══════════════════════════════════════════════════════════════════════

Future<void> showBibleVersionCompare(
  BuildContext context, {
  required String book,
  required int chapter,
  required int verse,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _BibleVersionCompareSheet(
      book: book,
      chapter: chapter,
      verse: verse,
    ),
  );
}

class _BibleVersionCompareSheet extends ConsumerStatefulWidget {
  const _BibleVersionCompareSheet({
    required this.book,
    required this.chapter,
    required this.verse,
  });

  final String book;
  final int chapter;
  final int verse;

  @override
  ConsumerState<_BibleVersionCompareSheet> createState() =>
      _BibleVersionCompareSheetState();
}

class _BibleVersionCompareSheetState
    extends ConsumerState<_BibleVersionCompareSheet> {
  final Map<String, BibleVerse?> _verses = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAllVersions();
  }

  Future<void> _loadAllVersions() async {
    final repo = ref.read(bibleRepositoryProvider);
    for (final version in BibleVersion.all) {
      final verse = await repo.getVerse(
        version: version.id,
        book: widget.book,
        chapter: widget.chapter,
        verse: widget.verse,
      );
      if (mounted) {
        setState(() => _verses[version.id] = verse);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // ── Drag handle ──────────────────────────────────────────
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // ── Header ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                const Icon(Icons.compare, color: Color(0xFFE63946), size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${widget.book} ${widget.chapter}:${widget.verse}',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Version list ─────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFFE63946),
                      strokeWidth: 2,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: BibleVersion.all.length,
                    itemBuilder: (context, index) {
                      final version = BibleVersion.all[index];
                      final verse = _verses[version.id];
                      return _VersionCard(
                        version: version,
                        verse: verse,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({required this.version, required this.verse});

  final BibleVersion version;
  final BibleVerse? verse;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE63946).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  version.abbreviation,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFE63946),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                version.name,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (verse != null)
            Text(
              verse!.text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: AppColors.textPrimary,
              ),
            )
          else
            const Text(
              'Loading...',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textTertiary,
              ),
            ),
        ],
      ),
    );
  }
}
