import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/ad_repository.dart';

class AdMarketplacePage extends ConsumerStatefulWidget {
  const AdMarketplacePage({super.key});

  @override
  ConsumerState<AdMarketplacePage> createState() => _AdMarketplacePageState();
}

class _AdMarketplacePageState extends ConsumerState<AdMarketplacePage> {
  bool _loading = true;
  String? _error;
  List<Ad> _ads = [];
  final Map<String, AdStats> _stats = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  AdRepository get _repo => ref.read(adRepositoryProvider);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _ads = await _repo.getMyAds();
      for (final ad in _ads) {
        _stats[ad.id] = await _repo.getAdStats(ad.id);
      }
    } catch (e) {
      _error = 'Something went wrong. Please try again.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: false,
        title: Text(
          'Ad Marketplace',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.headlineS,
            fontWeight: FontWeight.w800,
            letterSpacing: AppTypography.trackingTight,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: AppColors.eco),
            onPressed: _showCreateAdSheet,
          ),
        ],
      ),
      body: _loading
          ? ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                SkeletonBlock(height: 100, radius: AppRadius.l),
                SizedBox(height: 12),
                SkeletonBlock(height: 100, radius: AppRadius.l),
                SizedBox(height: 12),
                SkeletonBlock(height: 100, radius: AppRadius.l),
              ],
            )
          : _error != null
              ? _buildError()
              : RefreshIndicator(
                  onRefresh: _load,
                  color: AppColors.eco,
                  backgroundColor: AppColors.surface,
                  child: _ads.isEmpty ? _buildEmpty() : _buildAdList(),
                ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: AppColors.textTertiary),
            const SizedBox(height: AppSpacing.m),
            Text(
              'Something went wrong',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _error ?? 'Unknown error',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.eco,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      children: [
        const SizedBox(height: 120),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.l),
            ),
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              children: [
                const Icon(Icons.campaign_rounded, size: 40, color: AppColors.textTertiary),
                const SizedBox(height: AppSpacing.m),
                Text(
                  'No ads yet',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Create your first ad campaign to reach listeners across the platform.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.caption,
                    color: AppColors.textTertiary,
                  ),
                ),
                const SizedBox(height: AppSpacing.l),
                FilledButton.icon(
                  onPressed: _showCreateAdSheet,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create Ad'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.eco,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAdList() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
      itemCount: _ads.length,
      itemBuilder: (context, i) => _buildAdCard(_ads[i]),
    );
  }

  Widget _buildAdCard(Ad ad) {
    final stats = _stats[ad.id];
    final isActive = ad.status == 'active';

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xs,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ad.title,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleM,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: (isActive ? AppColors.eco : AppColors.textTertiary)
                        .withValues(alpha: 0x15 / 255),
                    borderRadius: BorderRadius.circular(AppRadius.circle),
                  ),
                  child: Text(
                    isActive ? 'Active' : ad.status[0].toUpperCase() + ad.status.substring(1),
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      color: isActive ? AppColors.eco : AppColors.textTertiary,
                    ),
                  ),
                ),
              ],
            ),
            if (ad.body != null && ad.body!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                ad.body!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyS,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.m),
            Row(
              children: [
                _StatChip(label: '${ad.impressionsCount}', icon: Icons.visibility_rounded),
                const SizedBox(width: AppSpacing.s),
                _StatChip(label: '${ad.clicksCount}', icon: Icons.touch_app_rounded),
                if (stats != null) ...[
                  const SizedBox(width: AppSpacing.s),
                  _StatChip(
                    label: '${(stats.ctr * 100).toStringAsFixed(1)}%',
                    icon: Icons.show_chart_rounded,
                  ),
                ],
                const Spacer(),
                Text(
                  '${ad.spentCoins}/${ad.budgetCoins} coins',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isActive ? () => _pauseAd(ad) : () => _resumeAd(ad),
                    icon: Icon(
                      isActive ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                    label: Text(isActive ? 'Pause' : 'Resume'),
                    style: FilledButton.styleFrom(
                      backgroundColor: isActive ? AppColors.amber : AppColors.eco,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pauseAd(Ad ad) async {
    try {
      await _repo.pauseAd(ad.id);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  Future<void> _resumeAd(Ad ad) async {
    try {
      await _repo.resumeAd(ad.id);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  void _showCreateAdSheet() {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final audioCtrl = TextEditingController();
    final durationCtrl = TextEditingController(text: '30');
    final budgetCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.l)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.xl,
            AppSpacing.xl,
            MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textDim,
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.l),
                Text(
                  'Create Ad',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.titleL,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                _buildLabel('Title'),
                const SizedBox(height: AppSpacing.xs),
                _buildTextField(titleCtrl, 'Ad campaign title'),
                const SizedBox(height: AppSpacing.m),
                _buildLabel('Body (optional)'),
                const SizedBox(height: AppSpacing.xs),
                _buildTextField(bodyCtrl, 'Ad description', maxLines: 2),
                const SizedBox(height: AppSpacing.m),
                _buildLabel('Audio URL'),
                const SizedBox(height: AppSpacing.xs),
                _buildTextField(audioCtrl, 'https://...'),
                const SizedBox(height: AppSpacing.m),
                _buildLabel('Duration (seconds)'),
                const SizedBox(height: AppSpacing.xs),
                _buildTextField(durationCtrl, '30', keyboardType: TextInputType.number),
                const SizedBox(height: AppSpacing.m),
                _buildLabel('Budget (coins)'),
                const SizedBox(height: AppSpacing.xs),
                _buildTextField(budgetCtrl, '1000', keyboardType: TextInputType.number),
                const SizedBox(height: AppSpacing.m),
                _buildLabel('Category (optional)'),
                const SizedBox(height: AppSpacing.xs),
                _buildTextField(categoryCtrl, 'e.g. Tech, Health'),
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final title = titleCtrl.text.trim();
                      final audioUrl = audioCtrl.text.trim();
                      final duration = int.tryParse(durationCtrl.text.trim()) ?? 30;
                      if (title.isEmpty || audioUrl.isEmpty) return;

                      try {
                        await _repo.createAd(
                          title: title,
                          body: bodyCtrl.text.trim().isEmpty ? null : bodyCtrl.text.trim(),
                          audioUrl: audioUrl,
                          durationSeconds: duration,
                          category: categoryCtrl.text.trim().isEmpty ? null : categoryCtrl.text.trim(),
                          budgetCoins: int.tryParse(budgetCtrl.text.trim()) ?? 0,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Something went wrong. Please try again.')),
                          );
                        }
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.eco,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
                    ),
                    child: Text(
                      'Create Ad',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.button,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.bodyS,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController ctrl,
    String hint, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppTypography.body,
        color: AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.body,
          color: AppColors.textDim,
        ),
        filled: true,
        fillColor: AppColors.containerFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
          borderSide: const BorderSide(color: AppColors.eco),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: AppColors.containerFill,
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.textTertiary),
          const SizedBox(width: AppSpacing.xxs),
          Text(
            label,
            style: TextStyle(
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
