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
/// Controls:
///   ← / →  Previous / next verse
///   X      Close the sheet
///   Version dropdown  Switch real Bible version (KJV/NKJV/NIV/NASB/NLT)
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
  String? _searchError;

  // Navigation state — tracks the current single verse being viewed.
  String? _navBook;
  int _navChapter = 0;
  int _navVerse = 0;
  bool _navLoading = false;

  bool get _hasResult => _searchResult != null;
  bool get _hasNav => _navBook != null;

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

  // ── Search ───────────────────────────────────────────────────────

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _searchResult = null;
      _searchError = null;
      _navBook = null;
    });

    final repo = ref.read(bibleRepositoryProvider);
    try {
      final passage = await repo.searchReference(
        version: _selectedVersion,
        reference: query,
      );

      if (mounted) {
        setState(() {
          _searchResult = passage;
          if (passage != null) {
            _navBook = passage.book;
            _navChapter = passage.chapter;
            _navVerse = passage.verseStart;
          } else {
            _searchError = 'Could not find "$query". Check spelling and try again.';
          }
        });
        if (passage != null) _loadRecent();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _searchError = 'Failed to fetch scripture. Please try again.');
      }
    }
  }

  // ── Verse navigation ─────────────────────────────────────────────

  Future<void> _goToPreviousVerse() async {
    if (!_hasNav || _navLoading) return;
    final repo = ref.read(bibleRepositoryProvider);

    setState(() => _navLoading = true);
    final prev = await repo.previousVerse(
      version: _selectedVersion,
      book: _navBook!,
      chapter: _navChapter,
      verse: _navVerse,
    );
    if (!mounted) return;

    if (prev != null) {
      setState(() {
        _navBook = prev.book;
        _navChapter = prev.chapter;
        _navVerse = prev.verse;
        _searchResult = ScripturePassage(
          version: _selectedVersion,
          book: prev.book,
          chapter: prev.chapter,
          verseStart: prev.verse,
          verseEnd: prev.verse,
          verses: [prev],
        );
        _navLoading = false;
        _searchController.text = prev.reference;
      });
    } else {
      setState(() => _navLoading = false);
    }
  }

  Future<void> _goToNextVerse() async {
    if (!_hasNav || _navLoading) return;
    final repo = ref.read(bibleRepositoryProvider);

    setState(() => _navLoading = true);
    final next = await repo.nextVerse(
      version: _selectedVersion,
      book: _navBook!,
      chapter: _navChapter,
      verse: _navVerse,
    );
    if (!mounted) return;

    if (next != null) {
      setState(() {
        _navBook = next.book;
        _navChapter = next.chapter;
        _navVerse = next.verse;
        _searchResult = ScripturePassage(
          version: _selectedVersion,
          book: next.book,
          chapter: next.chapter,
          verseStart: next.verse,
          verseEnd: next.verse,
          verses: [next],
        );
        _navLoading = false;
        _searchController.text = next.reference;
      });
    } else {
      setState(() => _navLoading = false);
    }
  }

  // ── Version switch ───────────────────────────────────────────────

  void _onVersionChanged(String? newVersion) {
    if (newVersion == null || newVersion == _selectedVersion) return;
    setState(() => _selectedVersion = newVersion);
    // Re-fetch current reference in the new version.
    if (_hasResult && _searchController.text.isNotEmpty) {
      _search();
    }
  }

  // ── Display on screen ────────────────────────────────────────────

  bool _publishing = false;

  Future<void> _publishAndClose(ScripturePassage passage) async {
    if (_publishing) return;
    final broadcaster = ref.read(scriptureBroadcastProvider.notifier);
    final session = broadcaster.roomSession;
    setState(() => _publishing = true);
    final submitted = await broadcaster.broadcast(passage);
    if (!mounted) return;
    setState(() => _publishing = false);
    if (session != broadcaster.roomSession) return;
    if (submitted) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not broadcast scripture. Check your connection and retry.')),
      );
    }
  }

  Future<void> _displayOnScreen() async {
    if (_searchResult == null) return;
    await _publishAndClose(_searchResult!);
  }

  // ── Quick access tap ─────────────────────────────────────────────

  void _quickAccessTap(String reference) {
    _searchController.text = reference;
    _search();
  }

  // ── Recent tap ───────────────────────────────────────────────────

  Future<void> _recentTap(BibleVerse verse) async {
    final passage = ScripturePassage(
      version: verse.version,
      book: verse.book,
      chapter: verse.chapter,
      verseStart: verse.verse,
      verseEnd: verse.verse,
      verses: [verse],
    );
    await _publishAndClose(passage);
  }

  // ═══════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════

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
          _buildHeader(),

          // ── Search bar ───────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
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
                          setState(() {
                            _searchResult = null;
                            _searchError = null;
                            _navBook = null;
                          });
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
            child: _searchError != null
                ? _buildError()
                : _hasResult
                    ? _buildSearchResult()
                    : _searchController.text.isEmpty
                        ? _buildQuickAccess()
                        : _buildRecent(),
          ),
        ],
      ),
    );
  }

  // ── Header with nav controls ─────────────────────────────────────

  Widget _buildHeader() {
    if (_hasResult && _hasNav) {
      // Nav mode: ← reference → X
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
        child: Row(
          children: [
            // Back arrow
            IconButton(
              onPressed: _navLoading ? null : _goToPreviousVerse,
              icon: _navLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.amber),
                    )
                  : const Icon(Icons.chevron_left, color: AppColors.textPrimary, size: 26),
              splashRadius: 22,
            ),
            // Reference text
            Expanded(
              child: Column(
                children: [
                  Text(
                    _searchResult!.reference,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _selectedVersion,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            // Forward arrow
            IconButton(
              onPressed: _navLoading ? null : _goToNextVerse,
              icon: _navLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.amber),
                    )
                  : const Icon(Icons.chevron_right, color: AppColors.textPrimary, size: 26),
              splashRadius: 22,
            ),
            // Close
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, color: AppColors.textTertiary, size: 22),
              splashRadius: 20,
            ),
          ],
        ),
      );
    }

    // Browse mode: Bible Control | version | X
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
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
              onChanged: _onVersionChanged,
            ),
          ),
          const SizedBox(width: 4),
          // Close
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: AppColors.textTertiary, size: 22),
            splashRadius: 20,
          ),
        ],
      ),
    );
  }

  // ── Search result ────────────────────────────────────────────────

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
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _publishing ? null : _displayOnScreen,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.amber,
                    foregroundColor: AppColors.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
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

  // ── Quick access ─────────────────────────────────────────────────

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
          onTap: () => _quickAccessTap('John 3:16'),
        ),
        _QuickVerseButton(
          reference: 'Psalm 23:1-6',
          onTap: () => _quickAccessTap('Psalm 23:1-6'),
        ),
        _QuickVerseButton(
          reference: 'Romans 8:28',
          onTap: () => _quickAccessTap('Romans 8:28'),
        ),
        _QuickVerseButton(
          reference: 'Philippians 4:13',
          onTap: () => _quickAccessTap('Philippians 4:13'),
        ),
        _QuickVerseButton(
          reference: 'Proverbs 3:5-6',
          onTap: () => _quickAccessTap('Proverbs 3:5-6'),
        ),
        _QuickVerseButton(
          reference: 'Jeremiah 29:11',
          onTap: () => _quickAccessTap('Jeremiah 29:11'),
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
              onTap: () => _recentTap(verse),
            );
          }),
        ],
      ],
    );
  }

  // ── Recent (when search text entered but not submitted) ──────────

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
            onTap: () => _recentTap(verse),
          );
        }),
      ],
    );
  }

  // ── Error ────────────────────────────────────────────────────────

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.textTertiary, size: 40),
            const SizedBox(height: 12),
            Text(
              _searchError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _search,
              child: const Text(
                'Retry',
                style: TextStyle(
                  color: AppColors.amber,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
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
                Expanded(
                  child: Text(
                    reference,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18, color: AppColors.textTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
