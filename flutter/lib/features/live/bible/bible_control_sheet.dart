import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import 'bible_models.dart';
import 'bible_repository.dart';
import 'scripture_broadcast_provider.dart';

/// ═══════════════════════════════════════════════════════════════════════
/// Bible Control Sheet — host panel for displaying scriptures during live.
///
/// Features:
/// - Quick access to popular scriptures
/// - Free-text reference search ("John 3:16")
/// - Version picker (KJV/NKJV/NIV/NASB/NLT)
/// - Recent scriptures cache
/// - Book → Chapter → Verse picker
/// ═══════════════════════════════════════════════════════════════════════

Future<void> showBibleControlSheet(BuildContext context, {required int roomId}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _BibleControlSheet(roomId: roomId),
  );
}

class _BibleControlSheet extends ConsumerStatefulWidget {
  const _BibleControlSheet({required this.roomId});

  final int roomId;

  @override
  ConsumerState<_BibleControlSheet> createState() => _BibleControlSheetState();
}

class _BibleControlSheetState extends ConsumerState<_BibleControlSheet> {
  final _searchController = TextEditingController();
  String _selectedVersion = 'KJV';
  List<BibleVerse> _recentVerses = [];
  ScripturePassage? _searchResult;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadRecent() {
    final repo = ref.read(bibleRepositoryProvider);
    setState(() => _recentVerses = repo.getRecentVerses(limit: 10));
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _searchResult = null;
    });

    final repo = ref.read(bibleRepositoryProvider);
    final passage = await repo.searchReference(
      version: _selectedVersion,
      reference: query,
    );

    if (mounted) {
      setState(() {
        _searchResult = passage;
      });
      _loadRecent();
    }
  }

  void _selectVerse(BibleVerse verse) {
    Navigator.pop(context);
    final passage = ScripturePassage(
      version: _selectedVersion,
      book: verse.book,
      chapter: verse.chapter,
      verseStart: verse.verse,
      verseEnd: verse.verse,
      verses: [verse],
    );
    ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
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
                const Icon(Icons.menu_book, color: AppColors.amber, size: 22),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Bible Control',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                // Version picker
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: DropdownButton<String>(
                    value: _selectedVersion,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    dropdownColor: AppColors.surface,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    items: BibleVersion.all.map((v) {
                      return DropdownMenuItem(
                        value: v.id.toUpperCase(),
                        child: Text(v.abbreviation),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _selectedVersion = v ?? 'KJV'),
                  ),
                ),
              ],
            ),
          ),

          // ── Search bar ───────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: TextField(
              controller: _searchController,
              onSubmitted: (_) => _search(),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: 'Search reference (e.g., John 3:16)',
                hintStyle: const TextStyle(color: AppColors.textTertiary),
                prefixIcon: const Icon(Icons.search, color: AppColors.textTertiary, size: 20),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        color: AppColors.textTertiary,
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchResult = null);
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppColors.surfaceSubtle,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(26),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ),

          // ── Content ──────────────────────────────────────────────
          Expanded(
            child: _searchResult != null
                ? _buildSearchResult()
                : _searchController.text.isEmpty
                    ? _buildQuickAccess()
                    : _buildRecent(),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResult() {
    final passage = _searchResult!;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                passage.reference,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.amber,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _selectedVersion,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textTertiary,
                ),
              ),
              const SizedBox(height: 12),
              ...passage.verses.map((verse) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${verse.verse} ',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.amber,
                          ),
                        ),
                        TextSpan(
                          text: verse.text,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(context);
                    ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.amber,
                    foregroundColor: AppColors.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  child: const Text(
                    'Display on Screen',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickAccess() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'QUICK ACCESS',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: 12),
        _QuickVerseButton(
          reference: 'John 3:16',
          onTap: () {
            _searchController.text = 'John 3:16';
            _search();
          },
        ),
        _QuickVerseButton(
          reference: 'Psalm 23:1-6',
          onTap: () {
            _searchController.text = 'Psalm 23:1-6';
            _search();
          },
        ),
        _QuickVerseButton(
          reference: 'Romans 8:28',
          onTap: () {
            _searchController.text = 'Romans 8:28';
            _search();
          },
        ),
        _QuickVerseButton(
          reference: 'Philippians 4:13',
          onTap: () {
            _searchController.text = 'Philippians 4:13';
            _search();
          },
        ),
        _QuickVerseButton(
          reference: 'Proverbs 3:5-6',
          onTap: () {
            _searchController.text = 'Proverbs 3:5-6';
            _search();
          },
        ),
        _QuickVerseButton(
          reference: 'Jeremiah 29:11',
          onTap: () {
            _searchController.text = 'Jeremiah 29:11';
            _search();
          },
        ),
        if (_recentVerses.isNotEmpty) ...[
          const SizedBox(height: 24),
          const Text(
            'RECENT',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppColors.textTertiary,
            ),
          ),
          const SizedBox(height: 12),
          ..._recentVerses.map((verse) {
            return _QuickVerseButton(
              reference: '${verse.reference} (${verse.version.toUpperCase()})',
              onTap: () => _selectVerse(verse),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildRecent() {
    if (_recentVerses.isEmpty) {
      return const Center(
        child: Text(
          'Search for a scripture above',
          style: TextStyle(color: AppColors.textTertiary, fontSize: 13),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'RECENT SCRIPTURES',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: 12),
        ..._recentVerses.map((verse) {
          return _QuickVerseButton(
            reference: '${verse.reference} (${verse.version.toUpperCase()})',
            onTap: () => _selectVerse(verse),
          );
        }),
      ],
    );
  }
}

class _QuickVerseButton extends StatelessWidget {
  const _QuickVerseButton({required this.reference, required this.onTap});

  final String reference;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.menu_book, size: 16, color: AppColors.amber),
                const SizedBox(width: 10),
                Text(
                  reference,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                const Icon(Icons.chevron_right, size: 18, color: AppColors.textTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
