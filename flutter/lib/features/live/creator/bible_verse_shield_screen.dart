import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../bible/scripture_search.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bible/bible.dart';
import 'design_tokens.dart';

/// Bible Verse Shield screen matching UXMagic "Bible Verse Shield" frame.
class BibleVerseShieldScreen extends ConsumerStatefulWidget {
  const BibleVerseShieldScreen({
    super.key,
    required this.roomId,
    this.initialReference,
    this.stageListening,
    this.onToggleStage,
  });

  final int roomId;
  final String? initialReference;
  final bool Function()? stageListening;
  final Future<String?> Function()? onToggleStage;

  @override
  ConsumerState<BibleVerseShieldScreen> createState() =>
      _BibleVerseShieldScreenState();
}

class _BibleVerseShieldScreenState
    extends ConsumerState<BibleVerseShieldScreen> {
  final _searchController = TextEditingController();
  String _selectedVersion = 'KJV';
  final _speech = SpeechToText();
  Timer? _debounce;
  List<String> _matches = [];
  int _inputRevision = 0;
  bool _listening = false;

  void _suggest(String input) {
    _debounce?.cancel();
    final revision = ++_inputRevision;
    setState(() {
      _matches = [];
      _searchError = null;
    });
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      final parsed = BibleRepository.parseReference(input);
      final refs = parsed == null
          ? await ScriptureIndex.shared.suggest(input)
          : [
              '${parsed.book} ${parsed.chapter}:${parsed.verseStart}${parsed.verseEnd == parsed.verseStart ? '' : '-${parsed.verseEnd}'}',
            ];
      if (mounted && revision == _inputRevision)
        setState(() => _matches = refs);
    });
  }

  Future<void> _dictate() async {
    if (_listening) {
      await _speech.stop();
      return;
    }
    try {
      final ready = await _speech.initialize(
        onStatus: (status) {
          if (mounted) setState(() => _listening = status == 'listening');
        },
        onError: (_) {
          if (mounted)
            setState(() {
              _listening = false;
              _searchError =
                  'Voice search is unavailable. Type the phrase instead.';
            });
        },
      );
      if (!mounted) return;
      if (!ready) {
        setState(
          () => _searchError =
              'Allow speech recognition or type the phrase instead.',
        );
        return;
      }
      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          _searchController.text = result.recognizedWords;
          _suggest(result.recognizedWords);
        },
      );
    } catch (_) {
      if (mounted)
        setState(
          () => _searchError =
              'Voice search is unavailable. Type the phrase instead.',
        );
    }
  }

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
    final initial = widget.initialReference;
    if (initial == null) {
      _loadSuggested();
    } else {
      _searchController.text = initial;
      _search(initial);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_listening) unawaited(_speech.cancel());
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
              (reference) =>
                  repo.searchReference(version: version, reference: reference),
            ),
      );
      if (!mounted || request != _suggestionsRequest) return;
      final loaded = passages.whereType<ScripturePassage>().toList();
      setState(() {
        _suggested = loaded;
        _loadingSuggestions = false;
        if (loaded.isEmpty) {
          _suggestionsError = 'Suggested verses could not be loaded. Check your connection and try again.';
        }
      });
    } catch (error) {
      debugPrint('[bible_shield] suggested verses failed: $error');
      if (!mounted || request != _suggestionsRequest) return;
      setState(() {
        _loadingSuggestions = false;
        _suggestionsError = 'Suggested verses could not be loaded. Check your connection and try again.';
      });
    }
  }

  Future<void> _search(String query, {bool share = false}) async {
    if (query.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    final revision = ++_suggestionsRequest;
    final repo = ref.read(bibleRepositoryProvider);
    try {
      final result = await repo.searchReference(
        version: _selectedVersion,
        reference: query.trim(),
      );
      if (mounted && revision == _suggestionsRequest) {
        if (result == null) {
          final matches=BibleRepository.parseReference(query)==null ? await ScriptureIndex.shared.suggest(query) : <String>[];
          if(!mounted || revision!=_suggestionsRequest)return;
          if(matches.isNotEmpty){setState(()=>_matches=matches);return;}
          setState(() {
            _searchError = 'Could not find that passage. Check the reference or your connection, then retry.';
          });
        } else {
          if (share) {
            await _shareAndClose(result);
            return;
          }
          setState(() {
            _activePassage = result;
            _loadingSuggestions = false;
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
              padding: const EdgeInsets.fromLTRB(
                CR.sp4,
                CR.sp5,
                CR.sp4,
                CR.sp2,
              ),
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

  bool _sharing = false;
  Future<void> _shareAndClose(ScripturePassage passage) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final messenger = ScaffoldMessenger.of(context);
    final request = ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
    if (ModalRoute.of(context)?.isCurrent == true && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    try {
      await request;
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not share this verse. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<bool> _putOnScreen(ScripturePassage passage) async {
    try {
      await ref.read(scriptureBroadcastProvider.notifier).broadcast(passage);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not share scripture. Check the room connection and retry.',
            ),
          ),
        );
      return false;
    }
    if (!mounted) return false;
    setState(() => _activePassage = passage);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final livePassage = ref.watch(scriptureBroadcastProvider);
    final active = _activePassage ?? livePassage;

    return Scaffold(
      backgroundColor: CR.background,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(
                CR.sp4,
                CR.sp5,
                CR.sp4,
                CR.sp4,
              ),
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
                        const Text(
                          'Bible Verse Shield',
                          style: TextStyle(
                            fontFamily: CR.font,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: CR.cardForeground,
                          ),
                        ),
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
                padding: const EdgeInsets.fromLTRB(
                  CR.sp4,
                  CR.sp5,
                  CR.sp4,
                  CR.sp8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Active verse card
                    if (active != null) _ActiveVerseCard(
                      isLive: livePassage?.reference == active.reference && livePassage?.version == active.version,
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
                          const Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: CR.primaryText,
                          ),
                          const SizedBox(width: CR.sp2),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              textInputAction: TextInputAction.search,
                              style: CR.body,
                              decoration: const InputDecoration(
                                hintText: 'Mat 3 4 or a phrase',
                                filled: false,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                hintStyle: TextStyle(
                                  fontFamily: CR.font,
                                  fontSize: 14,
                                  color: CR.mutedForeground,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onChanged: _suggest,
                              onSubmitted: _search,
                            ),
                          ),
                          IconButton(
                            tooltip: _listening
                                ? 'Stop voice search'
                                : 'Speak a scripture phrase',
                            onPressed: _dictate,
                            icon: Icon(
                              _listening ? Icons.mic : Icons.mic_none,
                              color: CR.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final reference in _matches)
                      ListTile(
                        dense: true,
                        title: Text(reference, style: CR.body),
                        subtitle: const Text(
                          'Tap to display in room',
                          style: CR.caption,
                        ),
                        onTap: () {
                          _searchController.text = reference;
                          ++_inputRevision;
                          setState(() => _matches = []);
                          _search(reference, share: true);
                        },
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
                    if (widget.onToggleStage != null)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.hearing),
                        label: Text(
                          widget.stageListening?.call() == true
                              ? 'Stop listening to stage'
                              : 'Listen to stage · use local English speech pack',
                        ),
                        onPressed: () async {
                          final error = await widget.onToggleStage!();
                          if (!mounted) return;
                          setState(() => _searchError = error);
                        },
                      ),
                    // Translation
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Translation', style: CR.h2),
                        CRButton(
                          label: 'Browse versions',
                          variant: CRButtonVariant.ghost,
                          onPressed: _browseVersions,
                        ),
                      ],
                    ),
                    const SizedBox(height: CR.sp3),
                    Wrap(
                      spacing: CR.sp2,
                      runSpacing: CR.sp2,
                      children: _versions.map((v) {
                        final isActive = v == _selectedVersion;
                        return CRButton(
                          label: v,
                          variant: isActive
                              ? CRButtonVariant.primary
                              : CRButtonVariant.secondary,
                          onPressed: () {
                            if (isActive) return;
                            setState(() {
                              _selectedVersion = v;
                              _showAllSuggested = false;
                              _suggested = [];
                            });
                            _loadSuggested();
                          },
                          semanticLabel: isActive
                              ? '$v translation, selected'
                              : 'Use the $v translation',
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: CR.sp6),
                    // Suggested verses
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Suggested for this room', style: CR.h2),
                        CRButton(
                          label: _showAllSuggested ? 'Show fewer' : 'See all',
                          variant: CRButtonVariant.ghost,
                          onPressed: _toggleSuggested,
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
                      final isActive = livePassage?.reference == verse.reference;
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: i < _suggested.length - 1 ? CR.sp3 : 0,
                        ),
                        child: _SuggestedVerseCard(
                          passage: verse,
                          isActive: isActive,
                          onSelect: () => _shareAndClose(verse),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            // ── Footer CTA ─────────────────────────────
            Container(
              padding: EdgeInsets.fromLTRB(
                CR.sp4,
                CR.sp3,
                CR.sp4,
                CR.sp3 + MediaQuery.of(context).padding.bottom,
              ),
              decoration: const BoxDecoration(
                color: CR.background,
                border: Border(top: BorderSide(color: CR.border)),
              ),
              child: CRButton(
                label: active != null
                    ? 'Display ${active.reference} in room'
                    : 'Select a verse to display',
                icon: Icons.cast,
                variant: CRButtonVariant.primary,
                expand: true,
                height: 48,
                fontSize: 14,
                onPressed: active == null || _sharing || _searching
                    ? null : () => _shareAndClose(active),
                semanticLabel: active != null
                    ? 'Display ${active.reference} in the live room'
                    : 'Select a verse to display',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _navVerse(int direction) async {
    if (_navigatingVerse) return;
    final current = _activePassage ?? ref.read(scriptureBroadcastProvider);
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
        await _putOnScreen(passage);
      }
    } catch (error) {
      debugPrint('[bible_shield] verse navigation failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not load that verse. Check your connection and try again.',
            ),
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
  final bool isLive;
  const _ActiveVerseCard({
    required this.isLive,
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
                decoration: const BoxDecoration(
                  color: CR.primary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.menu_book,
                  size: 20,
                  color: CR.primaryForeground,
                ),
              ),
              const SizedBox(width: CR.sp2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(isLive ? 'Currently on screen' : 'Preview', style: CR.bodyBold),
                    if (isLive) const Text(
                      'Shown to everyone in your live room',
                      style: CR.caption,
                    ),
                  ],
                ),
              ),
              if (isLive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: CR.primary,
                    borderRadius: BorderRadius.circular(CR.radiusPill),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      fontFamily: CR.font,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: CR.primaryForeground,
                    ),
                  ),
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
                  const Text(
                    'A calm, readable shield for your audience.',
                    style: CR.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(height: CR.sp4),
            Row(
              children: [
                Expanded(
                  child: CRButton(
                    label: 'Previous',
                    icon: Icons.arrow_left,
                    variant: CRButtonVariant.secondary,
                    expand: true,
                    onPressed: onPrev,
                    semanticLabel: 'Previous memory verse',
                  ),
                ),
                const SizedBox(width: CR.sp2),
                Expanded(
                  child: CRButton(
                    label: 'Next',
                    icon: Icons.arrow_right,
                    iconTrailing: true,
                    variant: CRButtonVariant.secondary,
                    expand: true,
                    onPressed: onNext,
                    semanticLabel: 'Next memory verse',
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
                    Text('"${passage.fullText}"', style: CR.bodyLgBold),
                  ],
                ),
              ),
              if (isActive)
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: CR.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check,
                    size: 18,
                    color: CR.primaryForeground,
                  ),
                ),
            ],
          ),
          const SizedBox(height: CR.sp4),
          CRButton(
            label: isActive ? 'On screen' : 'Select verse',
            variant: isActive
                ? CRButtonVariant.primary
                : CRButtonVariant.secondary,
            expand: true,
            onPressed: onSelect,
            semanticLabel: isActive
                ? '${passage.reference} is on screen'
                : 'Select ${passage.reference}',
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
            child: Text(message, style: CR.caption, semanticsLabel: message),
          ),
          CRButton(
            label: actionLabel,
            variant: CRButtonVariant.ghost,
            onPressed: onAction,
          ),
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
    return CRCircleButton(
      icon: icon,
      onPressed: onTap,
      semanticLabel: tooltip,
      tooltip: tooltip,
    );
  }
}
