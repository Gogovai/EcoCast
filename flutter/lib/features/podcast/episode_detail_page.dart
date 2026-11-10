import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/ecocast.dart' show artworkUrl;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/share/share_models.dart';
import '../share/widgets/universal_share_sheet.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_network_image.dart';
import '../../repositories/comment_repository.dart';
import '../../repositories/podcast_repository.dart';
import '../home/home_data.dart';
import '../player/player_provider.dart';
import 'podcast_data.dart';

/// Fetches comments for the current episode.
final episodeCommentsProvider = FutureProvider.family<List<Comment>, int>((
  ref,
  episodeId,
) async {
  final repo = ref.read(commentRepositoryProvider);
  return repo.getComments(episodeId);
});

/// Podbean-style episode detail page.
///
/// Shows cover art, episode metadata, playback actions, expandable notes,
/// and a comments section. Takes an [Episode] and [Podcast] directly so it
/// can be pushed onto the stack without an extra async load.
class EpisodeDetailPage extends ConsumerStatefulWidget {
  const EpisodeDetailPage({
    super.key,
    required this.episode,
    required this.podcast,
  });

  final Episode episode;
  final Podcast podcast;

  @override
  ConsumerState<EpisodeDetailPage> createState() => _EpisodeDetailPageState();
}

class _EpisodeDetailPageState extends ConsumerState<EpisodeDetailPage> {
  bool _bookmarked = false;
  bool _downloaded = false;
  bool _expandedNotes = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadEngagement();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadEngagement() async {
    final id = widget.episode.id;
    if (id == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    try {
      final results = await Future.wait<bool>([
        repo.isEpisodeBookmarked(id),
        repo.isDownloaded(id),
      ]);
      if (!mounted) return;
      setState(() {
        _bookmarked = results[0];
        _downloaded = results[1];
      });
    } catch (_) {}
  }

  Future<void> _toggleBookmark() async {
    final id = widget.episode.id;
    if (id == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    setState(() => _bookmarked = !_bookmarked);
    try {
      await repo.toggleEpisodeBookmark(id);
    } catch (_) {
      if (mounted) setState(() => _bookmarked = !_bookmarked);
    }
  }

  Future<void> _toggleDownload() async {
    final id = widget.episode.id;
    if (id == null) return;
    final repo = ref.read(podcastRepositoryProvider);
    setState(() => _downloaded = !_downloaded);
    try {
      await repo.toggleDownload(id);
    } catch (_) {
      if (mounted) setState(() => _downloaded = !_downloaded);
    }
  }

  void _share() {
    final episode = widget.episode;
    if (episode.id == null) return;
    showUniversalShare(
      context,
      content: ShareContent.episode(
        id: episode.id!.toString(),
        title: episode.title,
        description: episode.description,
        thumbnailUrl: episode.artworkUrl ?? widget.podcast.cover,
        creatorName: widget.podcast.creator,
        creatorHandle: widget.podcast.creatorUsername,
        durationSeconds: episode.durationSeconds,
      ),
    );
  }

  void _playEpisode() {
    ref.read(playerProvider.notifier).start(widget.podcast, widget.episode);
  }

  void _openPodcastDetail() {
    context.push('/podcast/${widget.podcast.id}');
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final isCurrentlyPlaying =
        playerState.episode?.id == widget.episode.id && playerState.isPlaying;
    final hasProgress =
        playerState.episode?.id == widget.episode.id &&
        playerState.positionSeconds > 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.only(bottom: AppSpacing.xxxl),
              child: Column(
                children: [
                  const SizedBox(height: AppSpacing.l),
                  _buildCoverArt(),
                  const SizedBox(height: AppSpacing.xl),
                  _buildEpisodeTitle(),
                  const SizedBox(height: AppSpacing.s),
                  _buildPodcastName(),
                  const SizedBox(height: AppSpacing.xs),
                  _buildCreatorName(),
                  const SizedBox(height: AppSpacing.m),
                  _buildMetadataRow(),
                  if (hasProgress) ...[
                    const SizedBox(height: AppSpacing.m),
                    _buildProgressBar(playerState),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  _buildActionRow(isCurrentlyPlaying),
                  const SizedBox(height: AppSpacing.xxl),
                  _buildEpisodeNotes(),
                  const SizedBox(height: AppSpacing.xxl),
                  _buildCommentsSection(),
                ],
              ),
            ),
          ),
          EpisodeCommentInput(episodeId: widget.episode.id),
        ],
      ),
    );
  }

  // ── Top bar ────────────────────────────────────────────────────────

  Widget _buildTopBar() {
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.only(top: topInset),
      color: AppColors.background,
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            const SizedBox(width: AppSpacing.xs),
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded, size: 22),
              color: AppColors.textPrimary,
              onPressed: () => context.pop(),
            ),
            Expanded(
              child: Text(
                widget.episode.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyL,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.ios_share_rounded, size: 20),
              color: AppColors.textPrimary,
              onPressed: _share,
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
        ),
      ),
    );
  }

  // ── Cover art ──────────────────────────────────────────────────────

  Widget _buildCoverArt() {
    final coverUrl = artworkUrl(
      widget.episode.artworkUrl ?? widget.podcast.cover,
      width: 400,
    );
    return Center(
      child: Container(
        width: 200,
        height: 200,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: AppNetworkImage(url: coverUrl),
      ),
    );
  }

  // ── Episode title ──────────────────────────────────────────────────

  Widget _buildEpisodeTitle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Text(
        widget.episode.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.titleL,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          letterSpacing: AppTypography.trackingTightSmall,
        ),
      ),
    );
  }

  // ── Podcast name (tappable) ───────────────────────────────────────

  Widget _buildPodcastName() {
    return GestureDetector(
      onTap: _openPodcastDetail,
      child: Text(
        widget.podcast.title,
        style: const TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          fontWeight: FontWeight.w500,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  // ── Creator name ───────────────────────────────────────────────────

  Widget _buildCreatorName() {
    return Text(
      widget.podcast.creator,
      style: const TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.caption,
        fontWeight: FontWeight.w400,
        color: AppColors.textTertiary,
      ),
    );
  }

  // ── Metadata pill badges ──────────────────────────────────────────

  Widget _buildMetadataRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _PillBadge(
          icon: Icons.schedule_rounded,
          label: widget.episode.duration,
        ),
        const SizedBox(width: AppSpacing.s),
        _PillBadge(
          icon: Icons.calendar_today_rounded,
          label: widget.episode.date,
        ),
        const SizedBox(width: AppSpacing.s),
        _PillBadge(icon: Icons.headphones_rounded, label: widget.episode.plays),
      ],
    );
  }

  // ── Progress bar (amber) ──────────────────────────────────────────

  Widget _buildProgressBar(PlayerState playerState) {
    final fraction = playerState.progress.clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxxl),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 4,
              child: LinearProgressIndicator(
                value: fraction,
                backgroundColor: AppColors.surfaceSubtle,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.amber,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatDuration(playerState.positionSeconds),
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: AppColors.textTertiary,
                ),
              ),
              Text(
                _formatDuration(playerState.durationSeconds),
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Action buttons row ────────────────────────────────────────────

  Widget _buildActionRow(bool isCurrentlyPlaying) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _playEpisode,
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.amber,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  boxShadow: AppShadows.buttonPrimary(AppColors.amber),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isCurrentlyPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      isCurrentlyPlaying ? 'PAUSE' : 'PLAY',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.button,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: AppTypography.trackingWider,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          _ActionButton(
            icon: _downloaded
                ? Icons.download_done_rounded
                : Icons.download_rounded,
            isActive: _downloaded,
            onTap: _toggleDownload,
          ),
          const SizedBox(width: AppSpacing.s),
          _ActionButton(
            icon: Icons.ios_share_rounded,
            isActive: false,
            onTap: _share,
          ),
          const SizedBox(width: AppSpacing.s),
          _ActionButton(
            icon: _bookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            isActive: _bookmarked,
            onTap: _toggleBookmark,
          ),
        ],
      ),
    );
  }

  // ── Episode notes (expandable) ────────────────────────────────────

  static final _timestampRegex = RegExp(r'(\d{1,2}:\d{2}(?::\d{2})?)');

  int _parseTimestampToSeconds(String ts) {
    final parts = ts.split(':');
    if (parts.length == 2) {
      return int.parse(parts[0]) * 60 + int.parse(parts[1]);
    } else if (parts.length == 3) {
      return int.parse(parts[0]) * 3600 +
          int.parse(parts[1]) * 60 +
          int.parse(parts[2]);
    }
    return 0;
  }

  Widget _buildEpisodeNotes() {
    final notes = widget.episode.description ?? 'No description available.';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'NOTES',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w700,
              color: AppColors.textTertiary,
              letterSpacing: AppTypography.trackingWider,
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.m),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.s),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  _buildNotesTextSpan(notes),
                  maxLines: _expandedNotes ? null : 6,
                  overflow: _expandedNotes
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.s),
                GestureDetector(
                  onTap: () => setState(() => _expandedNotes = !_expandedNotes),
                  child: Text(
                    _expandedNotes ? 'Show less' : 'Show more',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.caption,
                      fontWeight: FontWeight.w700,
                      color: AppColors.eco,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  TextSpan _buildNotesTextSpan(String notes) {
    final baseStyle = const TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: AppTypography.body,
      fontWeight: FontWeight.w400,
      color: AppColors.textSecondary,
      height: 1.6,
    );

    final matches = _timestampRegex.allMatches(notes).toList();
    if (matches.isEmpty) {
      return TextSpan(text: notes, style: baseStyle);
    }

    final children = <TextSpan>[];
    var lastEnd = 0;

    for (final match in matches) {
      if (match.start > lastEnd) {
        children.add(
          TextSpan(
            text: notes.substring(lastEnd, match.start),
            style: baseStyle,
          ),
        );
      }

      final timestamp = match.group(0)!;
      children.add(
        TextSpan(
          text: timestamp,
          style: baseStyle.copyWith(
            color: AppColors.amber,
            fontWeight: FontWeight.w600,
          ),
          recognizer: _makeSeekRecognizer(timestamp),
        ),
      );

      lastEnd = match.end;
    }

    if (lastEnd < notes.length) {
      children.add(TextSpan(text: notes.substring(lastEnd), style: baseStyle));
    }

    return TextSpan(children: children);
  }

  TapGestureRecognizer? _makeSeekRecognizer(String timestamp) {
    final totalSeconds = widget.episode.durationSeconds ?? 0;
    if (totalSeconds <= 0) return null;

    return TapGestureRecognizer()
      ..onTap = () {
        final seconds = _parseTimestampToSeconds(timestamp);
        final fraction = (seconds / totalSeconds).clamp(0.0, 1.0);
        ref.read(playerProvider.notifier).seek(fraction);
      };
  }

  // ── Comments section ──────────────────────────────────────────────

  Widget _buildCommentsSection() {
    final episodeId = widget.episode.id;
    if (episodeId == null) {
      return const SizedBox.shrink();
    }
    final commentsAsync = ref.watch(episodeCommentsProvider(episodeId));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Comments',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              fontWeight: FontWeight.w700,
              color: AppColors.textTertiary,
              letterSpacing: AppTypography.trackingWider,
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          commentsAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.l),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: Column(
                  children: [
                    const Text('Could not load comments.'),
                    TextButton.icon(
                      onPressed: () =>
                          ref.invalidate(episodeCommentsProvider(episodeId)),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
            data: (comments) {
              if (comments.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.l),
                    child: Text(
                      'No comments yet. Be the first!',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (int i = 0; i < comments.length; i++) ...[
                    _CommentItem(
                      name: comments[i].authorName,
                      timeAgo: comments[i].timeAgo,
                      text: comments[i].text,
                      avatarUrl: comments[i].authorAvatar,
                    ),
                    if (i < comments.length - 1) const _CommentDivider(),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}

// ── Pill badge (metadata) ───────────────────────────────────────────

class _PillBadge extends StatelessWidget {
  const _PillBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.textSecondary),
          const SizedBox(width: AppSpacing.xxs),
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Action icon button ──────────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
        child: Icon(
          icon,
          size: 20,
          color: isActive ? AppColors.amber : AppColors.textSecondary,
        ),
      ),
    );
  }
}

// ── Comment item ────────────────────────────────────────────────────

class _CommentItem extends StatelessWidget {
  const _CommentItem({
    required this.name,
    required this.timeAgo,
    required this.text,
    required this.avatarUrl,
  });

  final String name;
  final String timeAgo;
  final String text;
  final String avatarUrl;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: SizedBox(
              width: 32,
              height: 32,
              child: AppNetworkImage(url: avatarUrl),
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s),
                    Text(
                      timeAgo,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  text,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.bodyS,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Comment divider ─────────────────────────────────────────────────

class _CommentDivider extends StatelessWidget {
  const _CommentDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Divider(height: 1, thickness: 0.5, color: AppColors.divider),
    );
  }
}

/// Episode comment composer — keyboard-aware message-app lifecycle.
///
/// Interaction states:
///  * **Idle:** pill input + send control; the send control is visibly
///    disabled until the draft contains non-whitespace text.
///  * **Focused / typing:** the pill grows with the message (1→4 lines,
///    then scrolls internally); the composer rides above the software
///    keyboard because the page's Scaffold resizes to the view insets and
///    the bottom safe-area padding is dropped while the keyboard is open
///    (never stacked on top of it).
///  * **Sending:** a pending spinner blocks duplicate submissions.
///  * **Success:** the draft is cleared only after the backend accepts the
///    comment, then the feed is invalidated so the new comment appears.
///  * **Failure:** the draft is preserved and a snackbar offers retry —
///    text is never discarded before the server confirms.
class EpisodeCommentInput extends ConsumerStatefulWidget {
  const EpisodeCommentInput({super.key, required this.episodeId});

  /// Episode the comment belongs to; a null id disables submission.
  final int? episodeId;

  @override
  ConsumerState<EpisodeCommentInput> createState() =>
      _EpisodeCommentInputState();
}

class _EpisodeCommentInputState extends ConsumerState<EpisodeCommentInput> {
  final TextEditingController _controller = TextEditingController();
  bool _posting = false;
  int _requestId = 0;

  bool get _canSubmit =>
      _controller.text.trim().isNotEmpty &&
      widget.episodeId != null &&
      !_posting;

  void _onDraftChanged() => setState(() {});

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onDraftChanged);
  }

  @override
  void didUpdateWidget(covariant EpisodeCommentInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episodeId != widget.episodeId) {
      _requestId++;
      _posting = false;
      _controller.clear();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onDraftChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final draft = _controller.text;
    final text = draft.trim();
    final episodeId = widget.episodeId;
    if (text.isEmpty || episodeId == null || _posting) return;

    final requestId = ++_requestId;
    setState(() => _posting = true);
    try {
      await ref.read(commentRepositoryProvider).postComment(episodeId, text);
      if (!mounted) return;
      ref.invalidate(episodeCommentsProvider(episodeId));
      // Preserve edits made while sending, including a different episode's draft.
      if (requestId == _requestId && _controller.text == draft) {
        _controller.clear();
      }
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text(
              "Couldn't post your comment. It's still here — try again.",
            ),
            action: SnackBarAction(label: 'Retry', onPressed: _post),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 4),
          ),
        );
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _posting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Scaffold consumes the keyboard inset from the child MediaQuery, so
    // `View.of` is the reliable source for "is the keyboard open".
    final keyboardVisible =
        media.viewInsets.bottom > 0 || View.of(context).viewInsets.bottom > 0;
    // Safe area exactly once — and never on top of an open keyboard.
    final bottomInset = keyboardVisible
        ? AppSpacing.s
        : media.viewPadding.bottom + AppSpacing.s;

    return Container(
      padding: EdgeInsets.only(
        left: AppSpacing.l,
        right: AppSpacing.l,
        top: AppSpacing.s,
        bottom: bottomInset,
      ),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.divider, width: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(
                      LogicalKeyboardKey.enter,
                      control: true,
                    ): _post,
                    const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                        _post,
                  },
                  child: Semantics(
                    label: 'Add a comment',
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Add a comment...',
                        hintStyle: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          color: AppColors.textTertiary,
                        ),
                        border: InputBorder.none,
                        // Visible keyboard focus indicator (a11y).
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.button),
                          borderSide: BorderSide(
                            color: AppColors.amber,
                            width: 1.25,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.l,
                          vertical: AppSpacing.s,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s),
          Semantics(
            label: 'Post comment',
            button: true,
            enabled: _canSubmit,
            onTap: _canSubmit ? _post : null,
            child: ExcludeSemantics(
              child: IconButton(
                tooltip: 'Post comment',
                onPressed: _canSubmit ? _post : null,
                style: IconButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  backgroundColor: AppColors.amber,
                  disabledBackgroundColor: AppColors.textTertiary.withValues(
                    alpha: 0.25,
                  ),
                  foregroundColor: Colors.black,
                  disabledForegroundColor: AppColors.textTertiary,
                ),
                icon: _posting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
