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
  bool _loadingSuggestions = false;
  bool _showAllSuggested = false;
  bool _navigatingVerse = false;
  String? _searchError;
  String? _suggestionsError;
  int _suggestionsRequest = 0;

  static final _versions = BibleVersion.all.map((v) => v.abbreviation).toList();
  static const _suggestedReferences = [
    'Isaiah 41:10',
    'Romans 15:13',
    'Psalm 23:1',
    'John 3:16',
  ];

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
    final limit = _showAllSuggested ? _suggestedReferences.length : 2;
    final request = ++_suggestionsRequest;
    final version = _selectedVersion;
    setState(() {
      _loadingSuggestions = true;
      _suggestionsError = null;
    });

    try {
      final repo = ref.read(bibleRepositoryProvider);
      final passages = await Future.wait(
        _suggestedReferences
            .take(limit)
            .map(
              (reference) => repo.searchReference(
                version: version,
                reference: reference,
              ),
            ),
      );
      if (!mounted || request != _suggestionsRequest) return;
      final loaded = passages.whereType<ScripturePassage>().toList();
      setState(() {
        _suggested = loaded;
        _loadingSuggestions = false;
        if (loaded.isEmpty) {
          _suggestionsError =
              'Suggested verses could not be loaded. Check your connection and try again.';
        }
      });
    } catch (error) {
      debugPrint('[bible_shield] suggested verses failed: $error');
      if (!mounted || request != _suggestionsRequest) return;
      setState(() {
        _loadingSuggestions = false;
        _suggestionsError =
            'Suggested verses could not be loaded. Check your connection and try again.';
      });
    }
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    final repo = ref.read(bibleRepositoryProvider);
    try {
      final result = await repo.searchReference(version: _selectedVersion, reference: query.trim());
      if (mounted) {
        if (result == null) {
          setState(() {
            _searchError =
                'Could not find that passage. Check the reference or your connection, then retry.';
          });
        } else {
          setState(() {
            _suggested = [
              result,
              ..._suggested.where((s) => s.reference != result.reference),
            ];
          });
        }
      }
    } catch (error) {
      debugPrint('[bible_shield] reference search failed: $error');
      if (mounted) {
        setState(() {
          _searchError =
              'Bible lookup failed. Check your connection and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _browseVersions() async {
    final version = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: CR.card,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(CR.sp4, CR.sp5, CR.sp4, CR.sp2),
              child: Text('Choose a translation', style: CR.h2),
            ),
            RadioGroup<String>(
              groupValue: _selectedVersion,
              onChanged: (value) => Navigator.pop(sheetContext, value),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...BibleVersion.all.map(
                    (item) => RadioListTile<String>(
                      value: item.abbreviation,
                      activeColor: CR.primary,
                      title: Text(item.name, style: CR.body),
                      subtitle: Text(item.abbreviation, style: CR.caption),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: CR.sp2),
          ],
        ),
      ),
    );
    if (version == null || version == _selectedVersion || !mounted) return;
    setState(() {
      _selectedVersion = version;
      _showAllSuggested = false;
      _suggested = [];
    });
    await _loadSuggested();
  }

  Future<void> _toggleSuggested() async {
    final showAll = !_showAllSuggested;
    setState(() => _showAllSuggested = showAll);
    await _loadSuggested();
  }

  Future<void> _showHelp() {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: CR.card,
        title: const Text('Bible Verse Shield', style: CR.h2),
        content: const Text(
          'Search for a Bible reference, choose a translation, then select a verse '
          'to display it to everyone in the live room. Use the previous and next '
          'controls to move through the passage.',
          style: CR.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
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
                  _CircleBtn(
                    icon: Icons.arrow_back,
                    tooltip: 'Back',
                    onTap: () => Navigator.pop(context),
                  ),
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
                  _CircleBtn(
                    icon: Icons.help_outline,
                    tooltip: 'Bible Verse Shield help',
                    onTap: _showHelp,
                  ),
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
                      onPrev: _navigatingVerse ? null : () => _navVerse(-1),
                      onNext: _navigatingVerse ? null : () => _navVerse(1),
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
                                hintText: 'Search by reference (e.g. John 3:16)',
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
                        ],
                      ),
                    ),
                    if (_searching)
                      const Padding(
                        padding: EdgeInsets.only(top: CR.sp2),
                        child: Text('Searching Bible…', style: CR.caption),
                      ),
                    if (_searchError != null)
                      _InlineFeedback(
                        message: _searchError!,
                        actionLabel: 'Retry',
                        onAction: () => _search(_searchController.text),
                      ),
                    const SizedBox(height: CR.sp5),
                    // Translation
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Translation', style: CR.h2),
                        TextButton(
                          onPressed: _browseVersions,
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
                                _showAllSuggested = false;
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
                          onPressed: _toggleSuggested,
                          child: Text(
                            _showAllSuggested ? 'Show fewer' : 'See all',
                            style: const TextStyle(
                              fontFamily: CR.font,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: CR.primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: CR.sp3),
                    if (_loadingSuggestions)
                      const _SuggestedVerseSkeleton()
                    else if (_suggestionsError != null)
                      _InlineFeedback(
                        message: _suggestionsError!,
                        actionLabel: 'Retry',
                        onAction: _loadSuggested,
                      )
                    else if (_suggested.isEmpty)
                      const Text(
                        'No suggested verses are available right now.',
                        style: CR.caption,
                      ),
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

  Future<void> _navVerse(int direction) async {
    if (_navigatingVerse) return;
    final current = ref.read(scriptureBroadcastProvider) ?? _activePassage;
    if (current == null) return;
    final repo = ref.read(bibleRepositoryProvider);
    setState(() => _navigatingVerse = true);
    try {
      final verse = direction < 0
          ? await repo.previousVerse(
              version: current.version,
              book: current.book,
              chapter: current.chapter,
              verse: current.verseStart,
            )
          : await repo.nextVerse(
              version: current.version,
              book: current.book,
              chapter: current.chapter,
              verse: current.verseStart,
            );
      if (!mounted) return;
      if (verse == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No further verse was found.')),
        );
      } else {
        final passage = ScripturePassage(
          version: current.version,
          book: verse.book,
          chapter: verse.chapter,
          verseStart: verse.verse,
          verseEnd: verse.verse,
          verses: [verse],
        );
        ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
        setState(() => _activePassage = passage);
      }
    } catch (error) {
      debugPrint('[bible_shield] verse navigation failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load that verse. Check your connection and try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _navigatingVerse = false);
    }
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
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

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
                    child: Semantics(
                      button: true,
                      enabled: onPrev != null,
                      label: 'Previous verse',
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
                ),
                const SizedBox(width: CR.sp2),
                Expanded(
                  child: GestureDetector(
                    onTap: onNext,
                    child: Semantics(
                      button: true,
                      enabled: onNext != null,
                      label: 'Next verse',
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

class _InlineFeedback extends StatelessWidget {
  const _InlineFeedback({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: CR.sp2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.info_outline, size: 18, color: CR.primaryText),
          const SizedBox(width: CR.sp2),
          Expanded(
            child: Text(
              message,
              style: CR.caption,
              semanticsLabel: message,
            ),
          ),
          TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}

class _SuggestedVerseSkeleton extends StatelessWidget {
  const _SuggestedVerseSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: CR.secondary,
        borderRadius: BorderRadius.circular(CR.radiusPill),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(CR.sp4),
      decoration: CR.cardDec(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(112, 14),
          const SizedBox(height: CR.sp3),
          bar(double.infinity, 16),
          const SizedBox(height: CR.sp2),
          bar(220, 16),
          const SizedBox(height: CR.sp4),
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: CR.secondary,
              borderRadius: BorderRadius.circular(CR.radiusButton),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Circle Button ──────────────────────────────────────────

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: CR.circleDec(bg: CR.card, borderColor: CR.border),
            child: Icon(icon, size: 20, color: CR.cardForeground),
          ),
        ),
      ),
    );
  }
}
