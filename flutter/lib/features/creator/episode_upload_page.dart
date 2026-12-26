library;

import '../../core/widgets/skeleton.dart';

/// Episode Upload page — full form with audio upload, chapter markers,
/// transcript, tags, visibility, and premium glass design.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/animations/app_animations.dart';
import '../../core/theme/app_borders.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_shadows.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'episode_upload_data.dart';
import 'episode_upload_provider.dart';

class EpisodeUploadPage extends ConsumerStatefulWidget {
  const EpisodeUploadPage({super.key});

  @override
  ConsumerState<EpisodeUploadPage> createState() => _EpisodeUploadPageState();
}

class _EpisodeUploadPageState extends ConsumerState<EpisodeUploadPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeIn;

  final _titleController = TextEditingController();
  final _episodeNumController = TextEditingController();
  final _seasonController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _transcriptController = TextEditingController();
  final _tagController = TextEditingController();
  final _chapterTitleController = TextEditingController();
  final _chapterTimeController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeIn = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    _titleController.dispose();
    _episodeNumController.dispose();
    _seasonController.dispose();
    _descriptionController.dispose();
    _transcriptController.dispose();
    _tagController.dispose();
    _chapterTitleController.dispose();
    _chapterTimeController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(episodeUploadProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    // Sync controllers
    _syncController(_titleController, state.draft.title);
    _syncController(_descriptionController, state.draft.description);
    _syncController(_transcriptController, state.draft.transcript);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(context, isDark, state, textPrimary),
      body: state.isSuccess
          ? _buildSuccessView(context, isDark, state)
          : Stack(
              children: [
                Form(
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xl,
                        ),
                        sliver: SliverList.list(
                          children: [
                            const SizedBox(height: AppSpacing.m),

                            // Audio upload hero
                            _buildAudioUploadHero(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xxl),

                            // Thumbnail + episode info row
                            _buildThumbnailAndInfo(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xxl),

                            // Title
                            _buildSectionLabel(
                              'Title',
                              Icons.title_rounded,
                              true,
                              textPrimary,
                            ),
                            const SizedBox(height: AppSpacing.s),
                            _buildGlassTextField(
                              controller: _titleController,
                              hint: 'Episode title',
                              maxLength: 200,
                              onChanged: (v) => ref
                                  .read(episodeUploadProvider.notifier)
                                  .updateTitle(v),
                              error: state.errors['title'],
                              isDark: isDark,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),

                            // Podcast target
                            _buildSectionLabel(
                              'Publishing destination',
                              Icons.podcasts_rounded,
                              false,
                              textPrimary,
                            ),
                            const SizedBox(height: AppSpacing.s),
                            _buildPodcastPicker(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),

                            // Episode number + Season row
                            Row(
                              children: [
                                Expanded(
                                  child: _buildNumberField(
                                    label: 'Episode #',
                                    icon: Icons.tag_rounded,
                                    controller: _episodeNumController,
                                    hint: 'e.g. 1',
                                    isDark: isDark,
                                    textPrimary: textPrimary,
                                    textSecondary: textSecondary,
                                    onChanged: (v) => ref
                                        .read(episodeUploadProvider.notifier)
                                        .updateEpisodeNumber(v),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.m),
                                Expanded(
                                  child: _buildNumberField(
                                    label: 'Season',
                                    icon: Icons.theaters_rounded,
                                    controller: _seasonController,
                                    hint: 'e.g. 1',
                                    isDark: isDark,
                                    textPrimary: textPrimary,
                                    textSecondary: textSecondary,
                                    onChanged: (v) => ref
                                        .read(episodeUploadProvider.notifier)
                                        .updateSeason(v),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.l),

                            // Description
                            _buildSectionLabel(
                              'Description',
                              Icons.description_rounded,
                              true,
                              textPrimary,
                            ),
                            const SizedBox(height: AppSpacing.s),
                            _buildGlassTextField(
                              controller: _descriptionController,
                              hint: 'Describe this episode...',
                              maxLength: 5000,
                              maxLines: 5,
                              minLines: 3,
                              onChanged: (v) => ref
                                  .read(episodeUploadProvider.notifier)
                                  .updateDescription(v),
                              error: state.errors['description'],
                              isDark: isDark,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xxl),

                            // Chapter markers
                            _buildChapterSection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xxl),

                            // Transcript
                            _buildSectionLabel(
                              'Transcript',
                              Icons.subtitles_rounded,
                              false,
                              textPrimary,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Add a transcript for accessibility',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.meta,
                                color: textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.s),
                            _buildGlassTextField(
                              controller: _transcriptController,
                              hint: 'Paste or type your transcript here...',
                              maxLines: 6,
                              minLines: 3,
                              onChanged: (v) => ref
                                  .read(episodeUploadProvider.notifier)
                                  .updateTranscript(v),
                              isDark: isDark,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xxl),

                            // Tags
                            _buildTagsSection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xxl),

                            // Visibility
                            _buildVisibilitySection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.section),

                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Allow comments'),
                              value: state.draft.allowComments,
                              onChanged: ref
                                  .read(episodeUploadProvider.notifier)
                                  .updateComments,
                            ),
                            // Premium (subscriber-only)
                            _buildPremiumSection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.section),
                            const SizedBox(height: 80), // space for bottom bar
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Upload progress overlay
                if (state.isPublishing || state.isSavingDraft)
                  _buildProgressOverlay(context, isDark, state, textPrimary),

                // Error
                if (state.hasError)
                  Positioned(
                    bottom: AppSpacing.xl,
                    left: AppSpacing.xl,
                    right: AppSpacing.xl,
                    child: _buildErrorBanner(state),
                  ),
              ],
            ),
      bottomNavigationBar: state.isSuccess
          ? null
          : _buildBottomBar(context, isDark, state, textPrimary),
    );
  }

  // ── Sync helper ─────────────────────────────────────────────────

  void _syncController(TextEditingController c, String value) {
    if (c.text != value) {
      c.text = value;
      c.selection = TextSelection.fromPosition(
        TextPosition(offset: c.text.length),
      );
    }
  }

  // ── App Bar ─────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
  ) {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_rounded, color: textPrimary),
        onPressed: () => context.pop(),
      ),
      title: Text(
        'New Episode',
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.titleS,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      centerTitle: true,
    );
  }

  // ── Audio Upload Hero ───────────────────────────────────────────

  Widget _buildAudioUploadHero(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final hasAudio = state.draft.hasAudio;

    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.05),
          end: Offset.zero,
        ).animate(_fadeIn),
        child: GestureDetector(
          onTap: () => ref.read(episodeUploadProvider.notifier).pickAudio(),
          child: AnimatedContainer(
            duration: AppAnimations.press,
            height: hasAudio ? 140 : 180,
            decoration: BoxDecoration(
              color: hasAudio
                  ? AppColors.evergreen.withValues(alpha: 0.08)
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(
                color: hasAudio
                    ? AppColors.eco.withValues(alpha: 0.3)
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.08)),
                width: hasAudio ? 1.5 : AppBorders.hairline,
              ),
              boxShadow: hasAudio
                  ? [
                      BoxShadow(
                        color: AppColors.eco.withValues(alpha: 0.1),
                        blurRadius: 16,
                      ),
                    ]
                  : null,
            ),
            child: hasAudio
                ? Stack(
                    children: [
                      // Audio waveform visualization (decorative)
                      Positioned.fill(
                        child: Center(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(24, (i) {
                              final h = (i % 3 == 0)
                                  ? 28.0
                                  : (i % 2 == 0)
                                  ? 20.0
                                  : 14.0;
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                child: AnimatedContainer(
                                  duration: Duration(
                                    milliseconds: 400 + i * 30,
                                  ),
                                  width: 3,
                                  height: h,
                                  decoration: BoxDecoration(
                                    color: AppColors.eco.withValues(
                                      alpha: 0.4 + (i % 3) * 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                      // Bottom info bar
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.l,
                            vertical: AppSpacing.m,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(AppRadius.xl),
                            ),
                            color: Colors.black.withValues(alpha: 0.3),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.audiotrack_rounded,
                                size: 18,
                                color: AppColors.eco,
                              ),
                              const SizedBox(width: AppSpacing.s),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      state.draft.audioFilePath!
                                          .split('/')
                                          .last,
                                      style: TextStyle(
                                        fontFamily: AppTypography.fontFamily,
                                        fontSize: AppTypography.body,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      state.draft.formattedDuration,
                                      style: TextStyle(
                                        fontFamily: AppTypography.fontFamily,
                                        fontSize: AppTypography.meta,
                                        color: Colors.white.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: () => ref
                                    .read(episodeUploadProvider.notifier)
                                    .removeAudio(),
                                child: Container(
                                  padding: const EdgeInsets.all(AppSpacing.xs),
                                  decoration: BoxDecoration(
                                    color: AppColors.coral.withValues(
                                      alpha: 0.2,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: AppColors.coral,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: AppColors.eco.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.eco.withValues(alpha: 0.2),
                          ),
                        ),
                        child: const Icon(
                          Icons.audio_file_rounded,
                          size: 32,
                          color: AppColors.eco,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.m),
                      Text(
                        'Upload Audio',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.bodyL,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'MP3, WAV, M4A · Max 200MB',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  // ── Thumbnail + Episode Info ────────────────────────────────────

  Widget _buildThumbnailAndInfo(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final hasThumb = state.draft.thumbnailPath != null;

    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _fadeIn,
                curve: const Interval(0.1, 0.5, curve: Curves.easeOut),
              ),
            ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail
            GestureDetector(
              onTap: () =>
                  ref.read(episodeUploadProvider.notifier).pickThumbnail(),
              child: AnimatedContainer(
                duration: AppAnimations.press,
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  border: Border.all(
                    color: hasThumb
                        ? AppColors.eco.withValues(alpha: 0.3)
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.1)
                              : Colors.black.withValues(alpha: 0.1)),
                  ),
                ),
                child: hasThumb
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(AppRadius.l),
                              color: AppColors.evergreen.withValues(
                                alpha: 0.35,
                              ),
                            ),
                            child: Icon(
                              Icons.music_note_rounded,
                              size: 36,
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            child: GestureDetector(
                              onTap: () => ref
                                  .read(episodeUploadProvider.notifier)
                                  .removeThumbnail(),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(AppRadius.l),
                                  ),
                                  color: Colors.black.withValues(alpha: 0.4),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.edit_rounded,
                                      size: 10,
                                      color: Colors.white.withValues(
                                        alpha: 0.8,
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      'Edit',
                                      style: TextStyle(
                                        fontFamily: AppTypography.fontFamily,
                                        fontSize: AppTypography.micro,
                                        color: Colors.white.withValues(
                                          alpha: 0.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 28,
                            color: textPrimary.withValues(alpha: 0.3),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Thumbnail',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.meta,
                              color: textPrimary.withValues(alpha: 0.3),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: AppSpacing.l),
            // Info text
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Episode Thumbnail',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Recommended 1400×1400px\nJPG or PNG, max 5MB',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: textSecondary,
                        height: 1.4,
                      ),
                    ),
                    if (state.draft.duration != null) ...[
                      const SizedBox(height: AppSpacing.m),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.s,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.eco.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.s),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.timer_rounded,
                              size: 14,
                              color: AppColors.eco,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              state.draft.formattedDuration,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.meta,
                                fontWeight: FontWeight.w600,
                                color: AppColors.eco,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Podcast picker ─────────────────────────────────────────────

  /// Lets the creator choose which of their podcasts this episode is
  /// published under (loaded from the backend — never the newest by default).
  Widget _buildPodcastPicker(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final selected = state.selectedPodcast;
    final notifier = ref.read(episodeUploadProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment<bool>(
              value: false,
              icon: Icon(Icons.podcasts_rounded),
              label: Text('In a podcast'),
            ),
            ButtonSegment<bool>(
              value: true,
              icon: Icon(Icons.graphic_eq_rounded),
              label: Text('Standalone'),
            ),
          ],
          selected: {state.isStandaloneEpisode},
          onSelectionChanged: (selection) {
            if (selection.single) {
              notifier.selectStandaloneEpisode();
            } else if (state.myPodcasts.isNotEmpty) {
              notifier.selectPodcast(
                state.selectedPodcastId ?? state.myPodcasts.first.id,
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    state.podcastsLoaded
                        ? 'You can publish this episode standalone, or create a podcast in Creator Studio.'
                        : 'Your podcasts are still loading.',
                  ),
                ),
              );
            }
          },
        ),
        if (state.isStandaloneEpisode) ...[
          const SizedBox(height: AppSpacing.s),
          Text(
            'This episode will be published independently and can be discovered without a podcast.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.meta,
              color: textSecondary,
            ),
          ),
        ] else if (selected != null) ...[
          const SizedBox(height: AppSpacing.s),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.l),
              onTap: () => _showPodcastSheet(context, isDark, state),
              child: Ink(
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black).withValues(
                    alpha: 0.05,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.l),
                  border: Border.all(
                    color: (isDark ? Colors.white : Colors.black).withValues(
                      alpha: 0.1,
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.m,
                  vertical: AppSpacing.m,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.podcasts_rounded,
                      size: 20,
                      color: AppColors.eco,
                    ),
                    const SizedBox(width: AppSpacing.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selected.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          Text(
                            '${state.myPodcasts.length} ${state.myPodcasts.length == 1 ? 'show' : 'shows'} · tap to change',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.meta,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: textSecondary),
                  ],
                ),
              ),
            ),
          ),
        ] else if (!state.podcastsLoaded) ...[
          const SizedBox(height: AppSpacing.s),
          const LinearProgressIndicator(),
        ],
      ],
    );
  }

  Future<void> _showPodcastSheet(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
  ) async {
    final notifier = ref.read(episodeUploadProvider.notifier);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.l)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          // Cap the sheet at 60% of the screen so long podcast lists scroll
          // instead of overflowing.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: Text(
                  'Choose a podcast',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.titleS,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in state.myPodcasts)
                      ListTile(
                        leading: Icon(
                          p.id == state.selectedPodcastId
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          color: p.id == state.selectedPodcastId
                              ? AppColors.eco
                              : (isDark
                                    ? AppColors.darkTextTertiary
                                    : AppColors.lightTextTertiary),
                        ),
                        title: Text(
                          p.title,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.lightTextPrimary,
                          ),
                        ),
                        onTap: () {
                          notifier.selectPodcast(p.id);
                          Navigator.pop(sheetContext);
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s),
            ],
          ),
        ),
      ),
    );
  }

  // ── Chapter Markers Section ─────────────────────────────────────

  Widget _buildChapterSection(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _fadeIn,
                curve: const Interval(0.3, 0.7, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel(
              'Chapter Markers',
              Icons.bookmark_rounded,
              false,
              textPrimary,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Add timestamps so listeners can jump to sections',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.meta,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),

            // Existing chapters
            if (state.draft.chapters.isNotEmpty) ...[
              ...List.generate(state.draft.chapters.length, (i) {
                final ch = state.draft.chapters[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: AnimatedScale(
                    scale: 1.0,
                    duration: AppAnimations.press,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.m,
                        vertical: AppSpacing.s,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSoft,
                        borderRadius: BorderRadius.circular(AppRadius.m),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.06),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.indigo.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(AppRadius.xs),
                            ),
                            child: Text(
                              ch.formattedStart,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.meta,
                                fontWeight: FontWeight.w700,
                                color: AppColors.indigo,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s),
                          Expanded(
                            child: Text(
                              ch.title,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.body,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => ref
                                .read(episodeUploadProvider.notifier)
                                .removeChapter(i),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: AppSpacing.s),
            ],

            // Add chapter form
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              padding: const EdgeInsets.all(AppSpacing.m),
              child: Column(
                children: [
                  Row(
                    children: [
                      // Time input
                      SizedBox(
                        width: 80,
                        child: TextField(
                          controller: _chapterTimeController,
                          keyboardType: TextInputType.datetime,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            color: textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'MM:SS',
                            hintStyle: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              color: textPrimary.withValues(alpha: 0.25),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.s,
                              vertical: AppSpacing.s,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      // Title input
                      Expanded(
                        child: TextField(
                          controller: _chapterTitleController,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            color: textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Chapter title',
                            hintStyle: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              color: textPrimary.withValues(alpha: 0.25),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.s,
                              vertical: AppSpacing.s,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      GestureDetector(
                        onTap: () {
                          ref.read(episodeUploadProvider.notifier).addChapter();
                          HapticFeedback.lightImpact();
                        },
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          decoration: BoxDecoration(
                            color: AppColors.eco.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            size: 18,
                            color: AppColors.eco,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tags Section ────────────────────────────────────────────────

  Widget _buildTagsSection(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _fadeIn,
                curve: const Interval(0.5, 0.9, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel('Tags', Icons.label_rounded, false, textPrimary),
            const SizedBox(height: AppSpacing.s),

            // Tag input
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              padding: EdgeInsets.zero,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _tagController,
                      onSubmitted: (v) {
                        ref.read(episodeUploadProvider.notifier).addTag(v);
                        _tagController.clear();
                      },
                      onChanged: (v) => ref
                          .read(episodeUploadProvider.notifier)
                          .updateTagInput(v),
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: state.draft.tags.length >= 30
                            ? 'Maximum 30 tags'
                            : 'Add a tag and press Enter',
                        hintStyle: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          color: textPrimary.withValues(alpha: 0.25),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.l,
                          vertical: AppSpacing.m,
                        ),
                      ),
                    ),
                  ),
                  if (state.tagInput.trim().isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        ref
                            .read(episodeUploadProvider.notifier)
                            .addTag(state.tagInput);
                        _tagController.clear();
                      },
                      child: Container(
                        margin: const EdgeInsets.only(right: AppSpacing.s),
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        decoration: BoxDecoration(
                          color: AppColors.eco.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          size: 18,
                          color: AppColors.eco,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (state.errors.containsKey('tags'))
              _buildFieldError(state.errors['tags']!),

            // Current tags
            if (state.draft.tags.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: state.draft.tags.map((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s,
                      vertical: AppSpacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.eco.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.s),
                      border: Border.all(
                        color: AppColors.eco.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '#$tag',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.meta,
                            fontWeight: FontWeight.w600,
                            color: AppColors.eco,
                          ),
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () => ref
                              .read(episodeUploadProvider.notifier)
                              .removeTag(tag),
                          child: Icon(
                            Icons.close_rounded,
                            size: 12,
                            color: AppColors.eco.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],

            // Trending
            if (state.draft.tags.length < 30) ...[
              const SizedBox(height: AppSpacing.m),
              Text(
                'Trending',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.s),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: state.trendingTags
                    .where((t) => !state.draft.tags.contains(t))
                    .take(10)
                    .map((tag) {
                      return GestureDetector(
                        onTap: () {
                          ref.read(episodeUploadProvider.notifier).addTag(tag);
                          HapticFeedback.lightImpact();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.s,
                            vertical: AppSpacing.xxs,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSoft,
                            borderRadius: BorderRadius.circular(AppRadius.s),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Text(
                            '+ $tag',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.meta,
                              color: textSecondary,
                            ),
                          ),
                        ),
                      );
                    })
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Visibility Section ──────────────────────────────────────────

  Widget _buildVisibilitySection(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _fadeIn,
                curve: const Interval(0.55, 0.95, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel(
              'Visibility',
              Icons.visibility_rounded,
              false,
              textPrimary,
            ),
            const SizedBox(height: AppSpacing.s),

            ...EpisodeVisibility.values.map((vis) {
              final isSelected = vis == state.draft.visibility;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s),
                child: GestureDetector(
                  onTap: () {
                    ref
                        .read(episodeUploadProvider.notifier)
                        .updateVisibility(vis);
                    HapticFeedback.selectionClick();
                  },
                  child: AnimatedContainer(
                    duration: AppAnimations.press,
                    padding: const EdgeInsets.all(AppSpacing.m),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.eco.withValues(alpha: 0x14 / 255)
                          : (AppColors.surfaceSoft),
                      borderRadius: BorderRadius.circular(AppRadius.m),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.eco.withValues(alpha: 0.4)
                            : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.08)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.eco.withValues(alpha: 0.15)
                                : (isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : Colors.black.withValues(alpha: 0.05)),
                            borderRadius: BorderRadius.circular(AppRadius.s),
                          ),
                          child: Icon(
                            vis.icon,
                            size: 18,
                            color: isSelected
                                ? AppColors.eco
                                : textPrimary.withValues(alpha: 0.5),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.m),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                vis.label,
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.body,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? AppColors.eco
                                      : textPrimary,
                                ),
                              ),
                              Text(
                                vis.description,
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.meta,
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 20,
                            color: AppColors.eco,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }),

            // Scheduled date picker
            if (state.draft.visibility == EpisodeVisibility.scheduled) ...[
              const SizedBox(height: AppSpacing.s),
              GestureDetector(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate:
                        state.draft.scheduledDate ??
                        DateTime.now().add(const Duration(days: 1)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    builder: (context, child) {
                      return Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: Theme.of(context).colorScheme
                              .copyWith(primary: AppColors.eco),
                        ),
                        child: child!,
                      );
                    },
                  );
                  if (picked != null) {
                    ref
                        .read(episodeUploadProvider.notifier)
                        .updateScheduledDate(picked);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.m),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSoft,
                    borderRadius: BorderRadius.circular(AppRadius.m),
                    border: Border.all(
                      color: AppColors.amber.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: AppColors.amber,
                      ),
                      const SizedBox(width: AppSpacing.m),
                      Expanded(
                        child: Text(
                          state.draft.scheduledDate != null
                              ? 'Publishes: ${state.draft.scheduledDate!.day}/${state.draft.scheduledDate!.month}/${state.draft.scheduledDate!.year}'
                              : 'Select publish date',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            color: state.draft.scheduledDate != null
                                ? textPrimary
                                : textSecondary,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Premium Section ─────────────────────────────────────────────

  /// Subscriber-only toggle — maps to `episodes.IsPremium`: the episode
  /// stays publicly discoverable but only active subscribers can stream it
  /// (RLS), and the public RSS feed excludes it.
  Widget _buildPremiumSection(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final isPremium = state.draft.isPremium;
    final premiumEnabled = !state.isStandaloneEpisode;
    return FadeTransition(
      opacity: _fadeIn,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _fadeIn,
                curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
              ),
            ),
        child: GestureDetector(
          onTap: premiumEnabled
              ? () {
                  ref
                      .read(episodeUploadProvider.notifier)
                      .updatePremium(!isPremium);
                  HapticFeedback.selectionClick();
                }
              : null,
          child: AnimatedContainer(
            duration: AppAnimations.press,
            padding: const EdgeInsets.all(AppSpacing.m),
            decoration: BoxDecoration(
              color: isPremium
                  ? AppColors.gold.withValues(alpha: 0.08)
                  : (AppColors.surfaceSoft),
              borderRadius: BorderRadius.circular(AppRadius.m),
              border: Border.all(
                color: isPremium
                    ? AppColors.gold.withValues(alpha: 0.45)
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.08)),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isPremium
                        ? AppColors.gold.withValues(alpha: 0.15)
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.05)),
                    borderRadius: BorderRadius.circular(AppRadius.s),
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    size: 18,
                    color: isPremium
                        ? AppColors.gold
                        : textPrimary.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Premium Episode',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.body,
                          fontWeight: isPremium
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isPremium ? AppColors.gold : textPrimary,
                        ),
                      ),
                      Text(
                        !premiumEnabled
                            ? 'Premium access requires a podcast subscription'
                            : isPremium
                            ? 'Subscribers only -- locked for free listeners'
                            : 'Earn from this episode -- subscribers only',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.meta,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: isPremium,
                  activeTrackColor: AppColors.gold,
                  activeThumbColor: Colors.black,
                  onChanged: premiumEnabled
                      ? (v) {
                          ref
                              .read(episodeUploadProvider.notifier)
                              .updatePremium(v);
                          HapticFeedback.selectionClick();
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Bottom Bar ──────────────────────────────────────────────────

  Widget _buildBottomBar(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
  ) {
    final canPublish =
        state.draft.canPublish && !state.hasErrors && !state.isPublishing;

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.m,
        AppSpacing.xl,
        MediaQuery.paddingOf(context).bottom + AppSpacing.m,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: Row(
        children: [
          if (state.draft.id != null)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.s),
              ),
              child: Text(
                'Draft saved',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w600,
                  color: AppColors.eco,
                ),
              ),
            ),
          const Spacer(),
          GestureDetector(
            onTap: canPublish
                ? () => ref.read(episodeUploadProvider.notifier).publish()
                : null,
            child: AnimatedContainer(
              duration: AppAnimations.press,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xxl,
                vertical: AppSpacing.m,
              ),
              decoration: BoxDecoration(
                gradient: canPublish ? AppGradients.primary : null,
                color: canPublish ? null : textPrimary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.button),
                boxShadow: canPublish
                    ? AppShadows.buttonPrimary(AppColors.eco)
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.publish_rounded,
                    size: 18,
                    color: canPublish
                        ? Colors.white
                        : textPrimary.withValues(alpha: 0.3),
                  ),
                  const SizedBox(width: AppSpacing.s),
                  Text(
                    state.isPublishing
                        ? 'Uploading...'
                        : state.draft.visibility == EpisodeVisibility.scheduled
                        ? 'Schedule'
                        : state.draft.visibility == EpisodeVisibility.private
                        ? 'Save privately'
                        : 'Upload & Publish',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.button,
                      fontWeight: FontWeight.w700,
                      color: canPublish
                          ? Colors.white
                          : textPrimary.withValues(alpha: 0.3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Success View ────────────────────────────────────────────────

  Widget _buildSuccessView(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 800),
              curve: Curves.elasticOut,
              builder: (context, scale, child) {
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      color: AppColors.eco.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.eco.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 48,
                      color: AppColors.eco,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.xxl),
            Text(
              state.draft.visibility == EpisodeVisibility.private
                  ? 'Episode Saved as Draft!'
                  : state.draft.visibility == EpisodeVisibility.scheduled
                  ? 'Episode Scheduled!'
                  : 'Episode Published!',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.titleL,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            Text(
              state.publishResult?.title ?? state.draft.title,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyL,
                color: AppColors.eco,
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildActionChip(
                  context,
                  icon: Icons.podcasts_rounded,
                  label: 'Back to Studio',
                  onTap: () => context.pop(),
                  isDark: isDark,
                ),
                const SizedBox(width: AppSpacing.l),
                _buildActionChip(
                  context,
                  icon: Icons.add_rounded,
                  label: 'New Episode',
                  onTap: () => ref.read(episodeUploadProvider.notifier).reset(),
                  isDark: isDark,
                  isPrimary: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool isDark,
    bool isPrimary = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.m,
        ),
        decoration: BoxDecoration(
          gradient: isPrimary ? AppGradients.primary : null,
          color: isPrimary
              ? null
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: isPrimary
              ? null
              : Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.1),
                ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: isPrimary ? Colors.white : AppColors.eco,
            ),
            const SizedBox(width: AppSpacing.s),
            Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: isPrimary ? Colors.white : (AppColors.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Progress Overlay ────────────────────────────────────────────

  Widget _buildProgressOverlay(
    BuildContext context,
    bool isDark,
    EpisodeUploadState state,
    Color textPrimary,
  ) {
    final progress = state.progress?.progress ?? 0.0;
    final message = state.progress?.message ?? 'Processing...';

    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.6),
        child: Center(
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (progress <= 0)
                  const SkeletonBusy(label: 'Preparing upload')
                else ...[
                  SizedBox(
                    width: 96,
                    child: LinearProgressIndicator(
                      value: progress,
                      color: AppColors.eco,
                      backgroundColor: textPrimary.withValues(alpha: 0.1),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s),
                  Text(
                    '${(progress * 100).toInt()}%',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
                const SizedBox(height: AppSpacing.l),
                Text(
                  message,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Error Banner ────────────────────────────────────────────────

  Widget _buildErrorBanner(EpisodeUploadState state) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.m),
        decoration: BoxDecoration(
          color: AppColors.coral.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(color: AppColors.coral.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.coral,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                state.progress?.error ?? 'An error occurred',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: AppColors.coral,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Shared Helpers ──────────────────────────────────────────────

  Widget _buildSectionLabel(
    String label,
    IconData icon,
    bool required,
    Color textPrimary,
  ) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.eco),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        if (required) ...[
          const SizedBox(width: 2),
          Text(
            '*',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              color: AppColors.coral,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFieldError(String error) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Text(
        error,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.meta,
          color: AppColors.coral,
        ),
      ),
    );
  }

  Widget _buildGlassTextField({
    required TextEditingController controller,
    required String hint,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required ValueChanged<String> onChanged,
    String? error,
    int maxLength = 200,
    int maxLines = 1,
    int? minLines,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
          padding: EdgeInsets.zero,
          child: TextFormField(
            controller: controller,
            maxLength: maxLength,
            maxLines: maxLines,
            minLines: minLines,
            onChanged: onChanged,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              color: textPrimary,
              height: maxLines > 1 ? 1.6 : null,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyL,
                color: textPrimary.withValues(alpha: 0.25),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(AppSpacing.l),
              counterStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: textSecondary,
              ),
            ),
          ),
        ),
        if (error != null) _buildFieldError(error),
      ],
    );
  }

  Widget _buildNumberField({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required String hint,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel(label, icon, false, textPrimary),
        const SizedBox(height: AppSpacing.s),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
          padding: EdgeInsets.zero,
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            onChanged: onChanged,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.bodyL,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.bodyL,
                color: textPrimary.withValues(alpha: 0.25),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.l,
                vertical: AppSpacing.m,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
