import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bible/bible.dart';
import 'design_tokens.dart';

/// Bible Verse Shield screen matching UXMagic "Bible Verse Shield" frame.
class BibleVerseShieldScreen extends ConsumerStatefulWidget {
  const BibleVerseShieldScreen({super.key, required this.roomId});

  final int roomId;

  @override
  ConsumerState<BibleVerseShieldScreen> createState() => _BibleVerseShieldScreenState();
}

class _BibleVerseShieldScreenState extends ConsumerState<BibleVerseShieldScreen> {
  final _searchController = TextEditingController();
  String _selectedVersion = 'NIV';
  ScripturePassage? _activePassage;
  List<ScripturePassage> _suggested = [];
  bool _searching = false;

  static final _versions = BibleVersion.all.map((v) => v.abbreviation).toList();

  @override
  void initState() {
    super.initState();
    _activePassage = ref.read(scriptureBroadcastProvider);
    _loadSuggested();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSuggested() async {
    // Use fallback suggested verses (no getRecentVerses API available)
    if (mounted) {
      setState(() => _suggested = [
        ScripturePassage(
          version: _selectedVersion,
          book: 'Isaiah',
          chapter: 41,
          verseStart: 10,
          verseEnd: 10,
          verses: [
            BibleVerse(
              version: _selectedVersion,
              book: 'Isaiah',
              chapter: 41,
              verse: 10,
              text: 'Do not fear, for I am with you; do not be dismayed, for I am your God.',
            ),
          ],
        ),
        ScripturePassage(
          version: _selectedVersion,
          book: 'Romans',
          chapter: 15,
          verseStart: 13,
          verseEnd: 13,
          verses: [
            BibleVerse(
              version: _selectedVersion,
              book: 'Romans',
              chapter: 15,
              verse: 13,
              text: 'May the God of hope fill you with all joy and peace as you trust in him.',
            ),
          ],
        ),
      ]);
    }
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _searching = true);
    final repo = ref.read(bibleRepositoryProvider);
    try {
      final result = await repo.searchReference(version: _selectedVersion, reference: query.trim());
      if (mounted && result != null) {
        setState(() => _suggested = [result, ..._suggested.where((s) => s.reference != result.reference)]);
      }
    } catch (_) {}
    if (mounted) setState(() => _searching = false);
  }

  void _putOnScreen(ScripturePassage passage) {
    ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
    setState(() => _activePassage = passage);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${passage.reference} is now on screen'),
        backgroundColor: CR.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final livePassage = ref.watch(scriptureBroadcastProvider);
    final active = livePassage ?? _activePassage;

    return Scaffold(
      backgroundColor: CR.background,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(CR.sp4, CR.sp5, CR.sp4, CR.sp4),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: CR.border)),
              ),
              child: Row(
                children: [
                  _CircleBtn(icon: Icons.arrow_back, onTap: () => Navigator.pop(context)),
                  Expanded(
                    child: Column(
                      children: [
                        const Text('LIVE OVERLAY', style: CR.eyebrow),
                        const SizedBox(height: 2),
                        const Text('Bible Verse Shield', style: TextStyle(
                          fontFamily: CR.font,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: CR.cardForeground,
                        )),
                      ],
                    ),
                  ),
                  _CircleBtn(icon: Icons.help_outline, onTap: () {}),
                ],
              ),
            ),
            // ── Main ────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(CR.sp4, CR.sp5, CR.sp4, CR.sp8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Active verse card
                    _ActiveVerseCard(
                      passage: active,
                      onPrev: () => _navVerse(-1),
                      onNext: () => _navVerse(1),
                    ),
                    const SizedBox(height: CR.sp6),
                    // Search
                    const Text('Find a Bible verse', style: CR.bodyBold),
                    const SizedBox(height: CR.sp2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: CR.sp3),
                      decoration: BoxDecoration(
                        color: CR.card,
                        borderRadius: BorderRadius.circular(CR.radiusCard),
                        border: Border.all(color: CR.inputBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search, size: 20, color: CR.primaryText),
                          const SizedBox(width: CR.sp2),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: CR.body,
                              decoration: const InputDecoration(
                                hintText: 'Try grace, hope, John 3:16…',
                                hintStyle: TextStyle(
                                  fontFamily: CR.font,
                                  fontSize: 14,
                                  color: CR.mutedForeground,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(vertical: 14),
                              ),
                              onSubmitted: _search,
                            ),
                          ),
                          if (_searching)
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: CR.primaryText),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: CR.sp5),
                    // Translation
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Translation', style: CR.h2),
                        TextButton(
                          onPressed: () {},
                          child: const Text('Browse versions', style: TextStyle(
                            fontFamily: CR.font,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: CR.primaryText,
                          )),
                        ),
                      ],
                    ),
                    const SizedBox(height: CR.sp3),
                    Wrap(
                      spacing: CR.sp2,
                      runSpacing: CR.sp2,
                      children: _versions.map((v) {
                        final isActive = v == _selectedVersion;
                        return GestureDetector(
                          onTap: () {
                            if (!isActive) {
                              setState(() {
                                _selectedVersion = v;
                                _suggested = [];
                              });
                              _loadSuggested();
                            }
                          },
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: isActive ? CR.primaryDec() : CR.secondaryDec(),
                            child: Center(
                              child: Text(
                                v,
                                style: TextStyle(
                                  fontFamily: CR.font,
                                  fontSize: 14,
                                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                                  color: isActive ? CR.primaryForeground : CR.cardForeground,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: CR.sp6),
                    // Suggested verses
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Suggested for this room', style: CR.h2),
                        TextButton(
                          onPressed: () {},
                          child: const Text('See all', style: TextStyle(
                            fontFamily: CR.font,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: CR.primaryText,
                          )),
                        ),
                      ],
                    ),
                    const SizedBox(height: CR.sp3),
                    ..._suggested.asMap().entries.map((e) {
                      final i = e.key;
                      final verse = e.value;
                      final isActive = active?.reference == verse.reference;
                      return Padding(
                        padding: EdgeInsets.only(bottom: i < _suggested.length - 1 ? CR.sp3 : 0),
                        child: _SuggestedVerseCard(
                          passage: verse,
                          isActive: isActive,
                          onSelect: () => _putOnScreen(verse),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            // ── Footer CTA ─────────────────────────────
            Container(
              padding: EdgeInsets.fromLTRB(CR.sp4, CR.sp3, CR.sp4, CR.sp3 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(
                color: CR.background,
                border: Border(top: BorderSide(color: CR.border)),
              ),
              child: GestureDetector(
                onTap: () {
                  if (active != null) {
                    _putOnScreen(active);
                    Navigator.pop(context);
                  }
                },
                child: Container(
                  height: 48,
                  decoration: CR.primaryDec(),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cast, size: 18, color: CR.primaryForeground),
                      const SizedBox(width: CR.sp2),
                      Text(
                        active != null ? 'Display ${active.reference} in room' : 'Select a verse to display',
                        style: const TextStyle(
                          fontFamily: CR.font,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: CR.primaryForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _navVerse(int direction) {
    final current = ref.read(scriptureBroadcastProvider) ?? _activePassage;
    if (current == null) return;
    final repo = ref.read(bibleRepositoryProvider);
    final future = direction < 0
        ? repo.previousVerse(
            version: current.version,
            book: current.book,
            chapter: current.chapter,
            verse: current.verseStart,
          )
        : repo.nextVerse(
            version: current.version,
            book: current.book,
            chapter: current.chapter,
            verse: current.verseStart,
          );
    future.then((v) {
      if (v != null && mounted) {
        final passage = ScripturePassage(
          version: current.version,
          book: current.book,
          chapter: current.chapter,
          verseStart: v.verse,
          verseEnd: v.verse,
          verses: [v],
        );
        setState(() => _activePassage = passage);
      }
    });
  }
}

// ─── Active Verse Card ──────────────────────────────────────

class _ActiveVerseCard extends StatelessWidget {
  const _ActiveVerseCard({
    required this.passage,
    required this.onPrev,
    required this.onNext,
  });

  final ScripturePassage? passage;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp4),
      decoration: CR.cardShadowDec(borderColor: CR.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
                child: const Icon(Icons.menu_book, size: 20, color: CR.primaryForeground),
              ),
              const SizedBox(width: CR.sp2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Currently on screen', style: CR.bodyBold),
                    const Text('Shown to everyone in your live room', style: CR.caption),
                  ],
                ),
              ),
              if (passage != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: CR.primary,
                    borderRadius: BorderRadius.circular(CR.radiusPill),
                  ),
                  child: const Text('LIVE', style: TextStyle(
                    fontFamily: CR.font,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CR.primaryForeground,
                  )),
                ),
            ],
          ),
          if (passage != null) ...[
            const SizedBox(height: CR.sp4),
            // Inset preview
            Container(
              padding: const EdgeInsets.all(CR.sp4),
              decoration: BoxDecoration(
                color: CR.background,
                borderRadius: BorderRadius.circular(CR.radiusCard),
                border: Border.all(color: CR.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${passage!.reference} · ${passage!.version}',
                    style: const TextStyle(
                      fontFamily: CR.font,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CR.primaryText,
                      letterSpacing: 0.1,
                    ),
                  ),
                  const SizedBox(height: CR.sp3),
                  Text(
                    '"${passage!.fullText}"',
                    style: const TextStyle(
                      fontFamily: CR.font,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: CR.cardForeground,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: CR.sp3),
                  const Text('A calm, readable shield for your audience.', style: CR.caption),
                ],
              ),
            ),
            const SizedBox(height: CR.sp4),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: onPrev,
                    child: Container(
                      height: 44,
                      decoration: CR.secondaryDec(),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.arrow_left, size: 16, color: CR.cardForeground),
                          SizedBox(width: 4),
                          Text('Previous', style: CR.bodyBold),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: CR.sp2),
                Expanded(
                  child: GestureDetector(
                    onTap: onNext,
                    child: Container(
                      height: 44,
                      decoration: CR.secondaryDec(),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Next', style: CR.bodyBold),
                          SizedBox(width: 4),
                          Icon(Icons.arrow_right, size: 16, color: CR.cardForeground),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Suggested Verse Card ───────────────────────────────────

class _SuggestedVerseCard extends StatelessWidget {
  const _SuggestedVerseCard({
    required this.passage,
    required this.isActive,
    required this.onSelect,
  });

  final ScripturePassage passage;
  final bool isActive;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(CR.sp4),
      decoration: isActive
          ? CR.cardShadowDec(borderColor: CR.primary)
          : CR.cardDec(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${passage.reference} · ${passage.version}',
                      style: const TextStyle(
                        fontFamily: CR.font,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: CR.primaryText,
                      ),
                    ),
                    const SizedBox(height: CR.sp2),
                    Text(
                      '"${passage.fullText}"',
                      style: CR.bodyLgBold,
                    ),
                  ],
                ),
              ),
              if (isActive)
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(color: CR.primary, shape: BoxShape.circle),
                  child: const Icon(Icons.check, size: 18, color: CR.primaryForeground),
                ),
            ],
          ),
          const SizedBox(height: CR.sp4),
          GestureDetector(
            onTap: onSelect,
            child: Container(
              height: 44,
              width: double.infinity,
              decoration: isActive ? CR.primaryDec() : CR.secondaryDec(),
              child: Center(
                child: Text(
                  isActive ? 'On screen' : 'Select verse',
                  style: TextStyle(
                    fontFamily: CR.font,
                    fontSize: 14,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    color: isActive ? CR.primaryForeground : CR.cardForeground,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Circle Button ──────────────────────────────────────────

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: CR.circleDec(bg: CR.card, borderColor: CR.border),
        child: Icon(icon, size: 20, color: CR.cardForeground),
      ),
    );
  }
}
