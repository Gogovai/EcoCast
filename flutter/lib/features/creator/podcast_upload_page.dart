import '../../core/widgets/skeleton.dart';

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
import '../../core/widgets/sheet_chrome.dart';
import 'podcast_upload_data.dart';
import 'podcast_upload_provider.dart';

// ═══════════════════════════════════════════════════════════════════
// Upload Podcast Page
//
// A multi-section scrollable form for creating a new podcast.
// Uses premium glass design, smooth animations, and full validation.
// ═══════════════════════════════════════════════════════════════════

class PodcastUploadPage extends ConsumerStatefulWidget {
  const PodcastUploadPage({super.key});

  @override
  ConsumerState<PodcastUploadPage> createState() => _PodcastUploadPageState();
}

class _PodcastUploadPageState extends ConsumerState<PodcastUploadPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _progressAnimController;
  late Animation<double> _progressAnimation;

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _subtitleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _authorController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _ownerEmailController = TextEditingController();
  final _tagController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _progressAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _progressAnimation = CurvedAnimation(
      parent: _progressAnimController,
      curve: Curves.easeOutCubic,
    );
    _progressAnimController.forward();
  }

  @override
  void dispose() {
    _progressAnimController.dispose();
    _titleController.dispose();
    _subtitleController.dispose();
    _descriptionController.dispose();
    _authorController.dispose();
    _ownerNameController.dispose();
    _ownerEmailController.dispose();
    _tagController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(podcastUploadProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = AppColors.textPrimary;
    final textSecondary = AppColors.textSecondary;

    // Sync controllers with state
    if (_titleController.text != state.draft.title) {
      _titleController.text = state.draft.title;
      _titleController.selection = TextSelection.fromPosition(
        TextPosition(offset: _titleController.text.length),
      );
    }
    if (_subtitleController.text != state.draft.subtitle) {
      _subtitleController.text = state.draft.subtitle;
    }
    if (_descriptionController.text != state.draft.description) {
      _descriptionController.text = state.draft.description;
    }
    if (_authorController.text != state.draft.author) {
      _authorController.text = state.draft.author;
    }
    if (_ownerNameController.text != state.draft.ownerName) {
      _ownerNameController.text = state.draft.ownerName;
    }
    if (_ownerEmailController.text != state.draft.ownerEmail) {
      _ownerEmailController.text = state.draft.ownerEmail;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(context, isDark, state, textPrimary),
      bottomNavigationBar: state.isSuccess
          ? null
          : _buildBottomBar(context, isDark, state, textPrimary),
      body: state.isSuccess
          ? _buildSuccessView(context, isDark, state)
          : Stack(
              children: [
                Center(child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: Form(
                  key: _formKey,
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const BouncingScrollPhysics(),
                    slivers: [
                      // Hero section with image uploads
                      SliverToBoxAdapter(
                        child: _buildHeroSection(
                          context,
                          isDark,
                          state,
                          textPrimary,
                          textSecondary,
                        ),
                      ),

                      // Form fields
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xl,
                        ),
                        sliver: SliverList.list(
                          children: [
                            _buildTitleSection(
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            _buildSubtitleSection(
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            _buildDescriptionSection(
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            _buildRssSection(
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xxl),
                            _buildCategorySection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            _buildLanguageCountryRow(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Allow comments'),
                              value: state.draft.allowComments,
                              onChanged: ref
                                  .read(podcastUploadProvider.notifier)
                                  .updateComments,
                            ),
                            _buildExplicitRow(isDark, state, textPrimary),
                            const SizedBox(height: AppSpacing.l),
                            _buildCopyrightSection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            _buildTagsSection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.l),
                            _buildVisibilitySection(
                              context,
                              isDark,
                              state,
                              textPrimary,
                              textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.section),
                          ],
                        ),
                      ),
                    ],
                  ),
                ))),

                // Upload progress overlay
                if (state.isPublishing || state.isSavingDraft)
                  _buildProgressOverlay(context, isDark, state, textPrimary),

                // Error snackbar
                if (state.hasError)
                  Positioned(
                    bottom: AppSpacing.xl,
                    left: AppSpacing.xl,
                    right: AppSpacing.xl,
                    child: _buildErrorBanner(context, isDark, state),
                  ),
              ],
            ),
    );
  }

  // ── App Bar ────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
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
        'New Podcast',
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.titleS,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      centerTitle: true,
      actions: [
        // Draft button
        if (!state.isPublishing && !state.isSavingDraft)
          TextButton(
            onPressed: state.draft.title.trim().isEmpty
                ? null
                : () => ref.read(podcastUploadProvider.notifier).saveDraft(),
            child: Text(
              'Save Draft',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w600,
                color: state.isSavingDraft
                    ? AppColors.eco.withValues(alpha: 0.5)
                    : AppColors.eco,
              ),
            ),
          ),
        const SizedBox(width: AppSpacing.s),
      ],
    );
  }

  // ── Bottom Action Bar ───────────────────────────────────────────────

  Widget _buildBottomBar(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
  ) {
    final canPublish = state.draft.canPublish && !state.hasErrors;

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
          // Draft count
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
          // Publish button
          GestureDetector(
            onTap: canPublish
                ? () => ref.read(podcastUploadProvider.notifier).publish()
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
                    state.draft.visibility == PodcastVisibility.scheduled
                        ? 'Schedule'
                        : 'Publish',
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

  // ── Hero Section (Cover + Banner) ──────────────────────────────────

  Widget _buildHeroSection(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.05),
          end: Offset.zero,
        ).animate(_progressAnimation),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Banner image
              _buildBannerUpload(context, isDark, state, textPrimary),
              const SizedBox(height: AppSpacing.m),
              // Cover + info row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _buildCoverUpload(context, isDark, state, textPrimary),
                    const SizedBox(width: AppSpacing.l),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.s),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Podcast Cover',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.body,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Recommended 3000×3000px\nJPG or PNG, max 10MB',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.meta,
                                color: textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBannerUpload(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
  ) {
    final hasBanner = state.draft.bannerImagePath != null;

    return GestureDetector(
      onTap: () => ref.read(podcastUploadProvider.notifier).pickBannerImage(),
      child: AnimatedContainer(
        duration: AppAnimations.press,
        height: 160,
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: Border.all(
            color: hasBanner
                ? AppColors.eco.withValues(alpha: 0.4)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.08)),
            width: hasBanner ? AppBorders.hairline + 0.5 : AppBorders.hairline,
          ),
        ),
        child: hasBanner
            ? Stack(
                fit: StackFit.expand,
                children: [
                  // Gradient overlay placeholder
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.l),
                      color: AppColors.evergreen.withValues(alpha: 0.3),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.landscape_rounded,
                        size: 48,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  // Edit overlay
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.l),
                        color: Colors.black.withValues(alpha: 0.3),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_rounded,
                              color: Colors.white.withValues(alpha: 0.9),
                              size: 24,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Change Banner',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: AppTypography.meta,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Remove button
                  Positioned(
                    top: AppSpacing.s,
                    right: AppSpacing.s,
                    child: GestureDetector(
                      onTap: () => ref
                          .read(podcastUploadProvider.notifier)
                          .removeBannerImage(),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Colors.white.withValues(alpha: 0.9),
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
                    size: 36,
                    color: textPrimary.withValues(alpha: 0.3),
                  ),
                  const SizedBox(height: AppSpacing.s),
                  Text(
                    'Add Banner Image',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w600,
                      color: textPrimary.withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Optional · 1600×900px recommended',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      color: textPrimary.withValues(alpha: 0.25),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildCoverUpload(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
  ) {
    final hasCover = state.draft.coverImagePath != null;
    final hasErrors = state.errors.containsKey('cover');

    return GestureDetector(
      onTap: () => ref.read(podcastUploadProvider.notifier).pickCoverImage(),
      child: AnimatedContainer(
        duration: AppAnimations.press,
        width: 120,
        height: 120,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: Border.all(
            color: hasErrors
                ? AppColors.coral
                : hasCover
                ? AppColors.eco.withValues(alpha: 0.4)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.12)),
            width: hasCover || hasErrors ? 1.5 : AppBorders.hairline,
          ),
          boxShadow: hasCover
              ? [
                  BoxShadow(
                    color: AppColors.eco.withValues(alpha: 0.15),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: hasCover
            ? Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.l),
                      color: AppColors.evergreen.withValues(alpha: 0.35),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.headphones_rounded,
                        size: 40,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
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
                            size: 12,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Edit',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.micro,
                              color: Colors.white.withValues(alpha: 0.9),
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
                  Icon(
                    Icons.add_a_photo_outlined,
                    size: 32,
                    color: textPrimary.withValues(alpha: 0.3),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Cover',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w600,
                      color: textPrimary.withValues(alpha: 0.35),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ── Title Section ───────────────────────────────────────────────────

  Widget _buildTitleSection(
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final error = state.errors['title'];

    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.1, 0.5, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel('Title', Icons.title_rounded, true, textPrimary),
            const SizedBox(height: AppSpacing.s),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              padding: EdgeInsets.zero,
              child: TextFormField(
                controller: _titleController,
                maxLength: 100,
                onChanged: (v) =>
                    ref.read(podcastUploadProvider.notifier).updateTitle(v),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyL,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'My Amazing Podcast',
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
        ),
      ),
    );
  }

  // ── Subtitle Section ────────────────────────────────────────────────

  Widget _buildSubtitleSection(
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final error = state.errors['subtitle'];

    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.15, 0.55, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel(
              'Subtitle',
              Icons.short_text_rounded,
              false,
              textPrimary,
            ),
            const SizedBox(height: AppSpacing.s),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              padding: EdgeInsets.zero,
              child: TextFormField(
                controller: _subtitleController,
                maxLength: 150,
                onChanged: (v) =>
                    ref.read(podcastUploadProvider.notifier).updateSubtitle(v),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'A short tagline for your show',
                  hintStyle: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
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
        ),
      ),
    );
  }

  // ── Description Section ─────────────────────────────────────────────

  Widget _buildDescriptionSection(
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final error = state.errors['description'];

    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.2, 0.6, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel(
              'Description',
              Icons.description_rounded,
              true,
              textPrimary,
            ),
            const SizedBox(height: AppSpacing.s),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.m),
              ),
              padding: EdgeInsets.zero,
              child: TextFormField(
                controller: _descriptionController,
                maxLength: 4000,
                maxLines: 6,
                minLines: 4,
                onChanged: (v) => ref
                    .read(podcastUploadProvider.notifier)
                    .updateDescription(v),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: textPrimary,
                  height: 1.6,
                ),
                decoration: InputDecoration(
                  hintText: 'Tell listeners what your podcast is about...',
                  hintStyle: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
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
        ),
      ),
    );
  }

  // ── Distribution / RSS Details Section ────────────────────────────

  /// Author + owner contact used by RSS feeds (Apple Podcasts, Spotify,
  /// Google) and by the show page. Optional at creation time, but required
  /// before a show can be submitted to podcast directories.
  Widget _buildRssSection(
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.2, 0.6, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel(
              'Distribution',
              Icons.rss_feed_rounded,
              false,
              textPrimary,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Used by the RSS feed for Apple Podcasts, Spotify & Google.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.m),
            _buildRssTextField(
              controller: _authorController,
              hint: 'Host / author name',
              maxLength: 120,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              onChanged: (v) =>
                  ref.read(podcastUploadProvider.notifier).updateAuthor(v),
            ),
            const SizedBox(height: AppSpacing.s),
            _buildRssTextField(
              controller: _ownerNameController,
              hint: 'Owner name (feed administrator)',
              maxLength: 120,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              onChanged: (v) =>
                  ref.read(podcastUploadProvider.notifier).updateOwnerName(v),
            ),
            const SizedBox(height: AppSpacing.s),
            _buildRssTextField(
              controller: _ownerEmailController,
              hint: 'Owner email (directory contact)',
              maxLength: 254,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              keyboardType: TextInputType.emailAddress,
              onChanged: (v) =>
                  ref.read(podcastUploadProvider.notifier).updateOwnerEmail(v),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRssTextField({
    required TextEditingController controller,
    required String hint,
    required int maxLength,
    required Color textPrimary,
    required Color textSecondary,
    required ValueChanged<String> onChanged,
    TextInputType? keyboardType,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      padding: EdgeInsets.zero,
      child: TextFormField(
        controller: controller,
        maxLength: maxLength,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.body,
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
    );
  }

  // ── Category Section ────────────────────────────────────────────────

  Widget _buildCategorySection(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final error = state.errors['category'];
    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.25, 0.65, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel(
              'Category',
              Icons.category_rounded,
              true,
              textPrimary,
            ),
            const SizedBox(height: AppSpacing.s),
            // Category grid
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 190,
                mainAxisSpacing: AppSpacing.s,
                crossAxisSpacing: AppSpacing.s,
                mainAxisExtent: 28 + MediaQuery.textScalerOf(context).scale(18),
              ),
              itemCount: state.categories.length,
              itemBuilder: (context, index) {
                final cat = state.categories[index];
                final isSelected = cat.id == state.draft.categoryId;
                return _buildCategoryChip(
                  context,
                  cat,
                  isSelected,
                  isDark,
                  textPrimary,
                );
              },
            ),
            if (error != null) _buildFieldError(error),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(
    BuildContext context,
    PodcastCategory cat,
    bool isSelected,
    bool isDark,
    Color textPrimary,
  ) {
    final chipColor = Color(cat.color);

    return GestureDetector(
      onTap: () =>
          ref.read(podcastUploadProvider.notifier).updateCategory(cat.id),
      child: AnimatedContainer(
        duration: AppAnimations.press,
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? chipColor.withValues(alpha: 0.15)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(AppRadius.s),
          border: Border.all(
            color: isSelected
                ? chipColor.withValues(alpha: 0.4)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.08)),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              cat.icon,
              size: 14,
              color: isSelected
                  ? chipColor
                  : textPrimary.withValues(alpha: 0.5),
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                cat.name,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.caption,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? chipColor
                      : textPrimary.withValues(alpha: 0.7),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Language + Country Row ───────────────────────────────────────────

  Widget _buildLanguageCountryRow(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.3, 0.7, curve: Curves.easeOut),
              ),
            ),
        child: Row(
          children: [
            Expanded(
              child: _buildPickerField(
                context: context,
                label: 'Language',
                icon: Icons.language_rounded,
                value: state.draft.language,
                options: state.languages,
                isDark: isDark,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onSelect: (v) =>
                    ref.read(podcastUploadProvider.notifier).updateLanguage(v),
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: _buildPickerField(
                context: context,
                label: 'Country',
                icon: Icons.flag_rounded,
                value: state.draft.country,
                options: state.countries,
                isDark: isDark,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                onSelect: (v) =>
                    ref.read(podcastUploadProvider.notifier).updateCountry(v),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Explicit Toggle ─────────────────────────────────────────────────

  Widget _buildExplicitRow(
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
  ) {
    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.35, 0.75, curve: Curves.easeOut),
              ),
            ),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.m),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.l,
            vertical: AppSpacing.m,
          ),
          child: Row(
            children: [
              Icon(
                Icons.explicit_rounded,
                size: 20,
                color: state.draft.isExplicit
                    ? AppColors.coral
                    : textPrimary.withValues(alpha: 0.5),
              ),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Explicit Content',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      'Mark if your podcast contains explicit material',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        color: textPrimary.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: state.draft.isExplicit,
                onChanged: (v) =>
                    ref.read(podcastUploadProvider.notifier).updateExplicit(v),
                activeThumbColor: AppColors.coral,
                activeTrackColor: AppColors.coral.withValues(alpha: 0.3),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Copyright Section ───────────────────────────────────────────────

  Widget _buildCopyrightSection(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.4, 0.8, curve: Curves.easeOut),
              ),
            ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionLabel(
              'Copyright Declaration',
              Icons.gavel_rounded,
              false,
              textPrimary,
            ),
            const SizedBox(height: AppSpacing.s),
            ...CopyrightOption.values.map((option) {
              final isSelected = option == state.draft.copyright;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: GestureDetector(
                  onTap: () => ref
                      .read(podcastUploadProvider.notifier)
                      .updateCopyright(option),
                  child: AnimatedContainer(
                    duration: AppAnimations.press,
                    padding: const EdgeInsets.all(AppSpacing.m),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.eco.withValues(alpha: 0x14 / 255)
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.black.withValues(alpha: 0.03)),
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
                        Icon(
                          isSelected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: 20,
                          color: isSelected
                              ? AppColors.eco
                              : textPrimary.withValues(alpha: 0.3),
                        ),
                        const SizedBox(width: AppSpacing.m),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                option.label,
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
                                option.description,
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: AppTypography.meta,
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // ── Tags Section ────────────────────────────────────────────────────

  Widget _buildTagsSection(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    final error = state.errors['tags'];

    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.45, 0.85, curve: Curves.easeOut),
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
                        ref.read(podcastUploadProvider.notifier).addTag(v);
                        _tagController.clear();
                      },
                      onChanged: (v) => ref
                          .read(podcastUploadProvider.notifier)
                          .updateTagInput(v),
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.body,
                        color: textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: state.draft.tags.length >= 20
                            ? 'Maximum 20 tags'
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
                            .read(podcastUploadProvider.notifier)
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
            if (error != null) _buildFieldError(error),
            // Current tags
            if (state.draft.tags.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: state.draft.tags.map((tag) {
                  return AnimatedScale(
                    scale: 1.0,
                    duration: AppAnimations.press,
                    child: Container(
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
                          const SizedBox(width: AppSpacing.xxs),
                          GestureDetector(
                            onTap: () => ref
                                .read(podcastUploadProvider.notifier)
                                .removeTag(tag),
                            child: Icon(
                              Icons.close_rounded,
                              size: 12,
                              color: AppColors.eco.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            // Trending tags
            if (state.draft.tags.length < 20) ...[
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
                          ref.read(podcastUploadProvider.notifier).addTag(tag);
                          HapticFeedback.lightImpact();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.s,
                            vertical: AppSpacing.xxs,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.black.withValues(alpha: 0.04),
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

  // ── Visibility Section ──────────────────────────────────────────────

  Widget _buildVisibilitySection(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
    Color textPrimary,
    Color textSecondary,
  ) {
    return FadeTransition(
      opacity: _progressAnimation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: _progressAnimation,
                curve: const Interval(0.5, 0.9, curve: Curves.easeOut),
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
            ...PodcastVisibility.values.map((vis) {
              final isSelected = vis == state.draft.visibility;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s),
                child: GestureDetector(
                  onTap: () {
                    ref
                        .read(podcastUploadProvider.notifier)
                        .updateVisibility(vis);
                    HapticFeedback.selectionClick();
                  },
                  child: AnimatedContainer(
                    duration: AppAnimations.press,
                    padding: const EdgeInsets.all(AppSpacing.m),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.eco.withValues(alpha: 0x14 / 255)
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.black.withValues(alpha: 0.03)),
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
                          width: 40,
                          height: 40,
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
                            size: 20,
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

            // Scheduled date picker (conditional)
            if (state.draft.visibility == PodcastVisibility.scheduled) ...[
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
                        .read(podcastUploadProvider.notifier)
                        .updateScheduledDate(picked);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.m),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.black.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(AppRadius.m),
                    border: Border.all(
                      color: AppColors.amber.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 20,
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
                        size: 20,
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

  // ── Success View ────────────────────────────────────────────────────

  Widget _buildSuccessView(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Animated success icon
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
              'Podcast Published!',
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
                _buildSuccessAction(
                  context,
                  icon: Icons.podcasts_rounded,
                  label: 'View Podcast',
                  onTap: () => context.pop(),
                  isDark: isDark,
                ),
                const SizedBox(width: AppSpacing.l),
                _buildSuccessAction(
                  context,
                  icon: Icons.add_rounded,
                  label: 'New Podcast',
                  onTap: () => ref.read(podcastUploadProvider.notifier).reset(),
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

  Widget _buildSuccessAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool isDark,
    bool isPrimary = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppAnimations.press,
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

  // ── Progress Overlay ────────────────────────────────────────────────

  Widget _buildProgressOverlay(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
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

  // ── Error Banner ────────────────────────────────────────────────────

  Widget _buildErrorBanner(
    BuildContext context,
    bool isDark,
    PodcastUploadState state,
  ) {
    return Material(
      color: Colors.transparent,
      child: AnimatedContainer(
        duration: AppAnimations.press,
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

  // ── Shared Helpers ──────────────────────────────────────────────────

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
          const SizedBox(width: AppSpacing.xxs),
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

  Widget _buildPickerField({
    required BuildContext context,
    required String label,
    required IconData icon,
    required String value,
    required List<String> options,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required ValueChanged<String> onSelect,
  }) {
    return GestureDetector(
      onTap: () {
        showModalBottomSheet(
          context: context,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          builder: (_) => SheetChrome(
            title: label,
            children: [
              SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.4,
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final option = options[index];
                    final isSelected = option == value;
                    return GestureDetector(
                      onTap: () {
                        onSelect(option);
                        Navigator.pop(context);
                      },
                      child: AnimatedContainer(
                        duration: AppAnimations.press,
                        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.m,
                          vertical: AppSpacing.m,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.eco.withValues(alpha: 0x14 / 255)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.m),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                option,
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
                            ),
                            if (isSelected)
                              const Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: AppColors.eco,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.m,
        ),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.glassDarkBackground
              : AppColors.glassLightBackground,
          borderRadius: BorderRadius.circular(AppRadius.m),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: textSecondary),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      color: textSecondary,
                    ),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(Icons.expand_more_rounded, size: 18, color: textSecondary),
          ],
        ),
      ),
    );
  }
}
