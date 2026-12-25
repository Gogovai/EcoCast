import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/skeleton.dart';
import '../../repositories/fan_club_repository.dart';

class FanClubPage extends ConsumerStatefulWidget {
  const FanClubPage({super.key, this.creatorId});

  final String? creatorId;

  @override
  ConsumerState<FanClubPage> createState() => _FanClubPageState();
}

class _FanClubPageState extends ConsumerState<FanClubPage>
    with SingleTickerProviderStateMixin {
  bool _isCreator = false;
  bool _loading = true;
  String? _error;
  List<FanClubTier> _tiers = [];
  List<FanClubMember> _members = [];
  List<FanClubMember> _myMemberships = [];
  List<FanClubPost> _posts = [];
  FanClubTier? _selectedTierForMembers;
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  FanClubRepository get _repo => ref.read(fanClubRepositoryProvider);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final creatorId = widget.creatorId;
      if (creatorId != null) {
        _isCreator = false;
        _tiers = await _repo.getCreatorTiers(creatorId);
        _myMemberships = await _repo.getMyMemberships();
        _posts = await _repo.getPosts(creatorId);
      } else {
        _isCreator = true;
        _tiers = await _repo.getMyTiers();
        _posts = await _repo.getPosts('');
        if (_tiers.isNotEmpty) {
          _selectedTierForMembers = _tiers.first;
          _members = await _repo.getMembers(_tiers.first.id);
        }
      }
    } catch (e) {
      _error = 'Something went wrong. Please try again.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _parseColor(String hex) {
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('FF');
    buffer.write(hex.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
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
          _isCreator ? 'Fan Club' : 'Join Fan Club',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: AppTypography.headlineS,
            fontWeight: FontWeight.w800,
            letterSpacing: AppTypography.trackingTight,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          if (_isCreator)
            IconButton(
              icon: const Icon(Icons.add_rounded, color: AppColors.eco),
              onPressed: _showCreateTierSheet,
            ),
        ],
        bottom: _isCreator
            ? TabBar(
                controller: _tabController,
                labelColor: AppColors.eco,
                unselectedLabelColor: AppColors.textTertiary,
                labelStyle: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.meta,
                  fontWeight: FontWeight.w700,
                ),
                indicatorColor: AppColors.eco,
                indicatorWeight: 2,
                tabs: const [
                  Tab(text: 'Tiers'),
                  Tab(text: 'Members'),
                  Tab(text: 'Posts'),
                ],
              )
            : null,
      ),
      body: _loading
          ? ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                SkeletonBlock(width: 160, height: 18),
                SizedBox(height: 16),
                SkeletonListRow(),
                SkeletonListRow(),
                SkeletonListRow(),
                SkeletonListRow(),
              ],
            )
          : _error != null
              ? _buildError()
              : _isCreator
                  ? _buildCreatorBody()
                  : _buildListenerBody(),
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

  Widget _buildCreatorBody() {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.eco,
      backgroundColor: AppColors.surface,
      child: TabBarView(
        controller: _tabController,
        children: [
          _buildTiersTab(),
          _buildMembersTab(),
          _buildPostsTab(),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl, AppSpacing.section, AppSpacing.xl, AppSpacing.m,
      ),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.section,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0x15 / 255),
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: AppSpacing.xs),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.micro,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyTiers() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          children: [
            const Icon(Icons.star_border_rounded, size: 40, color: AppColors.textTertiary),
            const SizedBox(height: AppSpacing.m),
            Text(
              _isCreator ? 'No tiers yet' : 'No fan club tiers available',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _isCreator
                  ? 'Create your first tier to start offering exclusive perks to your fans.'
                  : 'This creator has not set up a fan club yet.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: AppColors.textTertiary,
              ),
            ),
            if (_isCreator) ...[
              const SizedBox(height: AppSpacing.l),
              FilledButton.icon(
                onPressed: _showCreateTierSheet,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Create Tier'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.eco,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyMembers() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.people_outline_rounded, size: 40, color: AppColors.textTertiary),
            const SizedBox(height: AppSpacing.m),
            Text(
              'No members yet',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.body,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Members will appear here once they join this tier.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.caption,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyPosts() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        children: [
          const Icon(Icons.article_outlined, size: 40, color: AppColors.textTertiary),
          const SizedBox(height: AppSpacing.m),
          Text(
            'No exclusive posts yet',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.body,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Share exclusive content with your fan club members.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: AppTypography.caption,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreatorTierCard(FanClubTier tier) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.xs),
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
                Container(
                  width: 10, height: 10,
                  decoration: BoxDecoration(color: _parseColor(tier.badgeColor), shape: BoxShape.circle),
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Text(
                    tier.name,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleM,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (!tier.isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: AppSpacing.xxs),
                    decoration: BoxDecoration(
                      color: AppColors.textTertiary.withValues(alpha: 0x15 / 255),
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                    child: Text(
                      'Inactive',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                const SizedBox(width: AppSpacing.xs),
                _TierMenu(tier: tier, onEdit: _showEditTierSheet, onDelete: _deleteTier),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Text(
                  '${tier.priceCoinsMonthly} coins/mo',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w800,
                    color: AppColors.eco,
                  ),
                ),
                if (tier.priceCoinsYearly != null) ...[
                  const SizedBox(width: AppSpacing.s),
                  Text(
                    '${tier.priceCoinsYearly} coins/yr',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
                const Spacer(),
                const Icon(Icons.people_rounded, size: 14, color: AppColors.textTertiary),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '${tier.memberCount} members',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            if (tier.description != null && tier.description!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Text(
                tier.description!,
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
            if (tier.perks.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: tier.perks.map((perk) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: AppSpacing.xxs),
                    decoration: BoxDecoration(
                      color: AppColors.containerFill,
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                    child: Text(
                      perk,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.micro,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTiersTab() {
    if (_tiers.isEmpty) return _buildEmptyTiers();
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.l, AppSpacing.xl, AppSpacing.m),
            child: Row(
              children: [
                _buildStatChip(icon: Icons.layers_rounded, label: '${_tiers.length} tiers', color: AppColors.eco),
                const SizedBox(width: AppSpacing.s),
                _buildStatChip(
                  icon: Icons.people_rounded,
                  label: '${_tiers.fold<int>(0, (s, t) => s + t.memberCount)} members',
                  color: AppColors.violet,
                ),
              ],
            ),
          ),
        ),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, i) => _buildCreatorTierCard(_tiers[i]),
            childCount: _tiers.length,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }

  Widget _buildMembersTab() {
    return Column(
      children: [
        if (_tiers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.m, AppSpacing.xl, AppSpacing.s),
            child: SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _tiers.length,
                separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s),
                itemBuilder: (context, i) {
                  final tier = _tiers[i];
                  final selected = _selectedTierForMembers?.id == tier.id;
                  return GestureDetector(
                    onTap: () => _selectTierForMembers(tier),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m, vertical: AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.eco : AppColors.containerFill,
                        borderRadius: BorderRadius.circular(AppRadius.circle),
                        border: Border.all(color: selected ? AppColors.eco : AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8, height: 8,
                            decoration: BoxDecoration(color: _parseColor(tier.badgeColor), shape: BoxShape.circle),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            tier.name,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.meta,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        Expanded(
          child: _members.isEmpty
              ? _buildEmptyMembers()
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.s),
                  itemCount: _members.length,
                  itemBuilder: (context, i) => _buildMemberRow(_members[i]),
                ),
        ),
      ],
    );
  }

  Future<void> _selectTierForMembers(FanClubTier tier) async {
    setState(() {
      _selectedTierForMembers = tier;
      _members = [];
    });
    try {
      final members = await _repo.getMembers(tier.id);
      if (mounted) setState(() => _members = members);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  Widget _buildMemberRow(FanClubMember member) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m, vertical: AppSpacing.s),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.surfaceSubtle,
              backgroundImage: member.memberAvatar != null && member.memberAvatar!.isNotEmpty
                  ? NetworkImage(member.memberAvatar!)
                  : null,
              child: member.memberAvatar == null || member.memberAvatar!.isEmpty
                  ? const Icon(Icons.person_rounded, size: 18, color: AppColors.textTertiary)
                  : null,
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          member.memberName ?? 'Member',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.body,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (member.tier != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          width: 6, height: 6,
                          decoration: BoxDecoration(
                            color: _parseColor(member.tier!.badgeColor),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    'Joined ${_formatDate(member.joinedAt)}',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: AppSpacing.xxs),
              decoration: BoxDecoration(
                color: AppColors.eco.withValues(alpha: 0x15 / 255),
                borderRadius: BorderRadius.circular(AppRadius.circle),
              ),
              child: Text(
                'Active',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.micro,
                  fontWeight: FontWeight.w700,
                  color: AppColors.eco,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostsTab() {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.l, AppSpacing.xl, AppSpacing.m),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _showCreatePostSheet,
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: const Text('New Exclusive Post'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.eco,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ),
        ),
        if (_posts.isEmpty)
          SliverToBoxAdapter(child: _buildEmptyPosts())
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => _buildPostCard(_posts[i]),
              childCount: _posts.length,
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }

  Widget _buildListenerBody() {
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.eco,
      backgroundColor: AppColors.surface,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_tiers.isEmpty)
            SliverToBoxAdapter(child: _buildEmptyTiers())
          else ...[
            SliverToBoxAdapter(child: _buildSectionHeader('Membership Tiers')),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => _buildListenerTierCard(_tiers[i]),
                childCount: _tiers.length,
              ),
            ),
          ],
          if (_posts.isNotEmpty) ...[
            SliverToBoxAdapter(child: _buildSectionHeader('Exclusive Content')),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => _buildPostCard(_posts[i]),
                childCount: _posts.length,
              ),
            ),
          ],
          if (_myMemberships.isNotEmpty) ...[
            SliverToBoxAdapter(child: _buildSectionHeader('Your Memberships')),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => _buildMembershipCard(_myMemberships[i]),
                childCount: _myMemberships.length,
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }

  Widget _buildListenerTierCard(FanClubTier tier) {
    final membership = _myMemberships
        .where((m) => m.tierId == tier.id && m.isActive)
        .toList();
    final isMember = membership.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.xs),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
          border: isMember
              ? Border.all(color: _parseColor(tier.badgeColor).withValues(alpha: 0x40 / 255))
              : null,
        ),
        padding: const EdgeInsets.all(AppSpacing.mPlus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10, height: 10,
                  decoration: BoxDecoration(color: _parseColor(tier.badgeColor), shape: BoxShape.circle),
                ),
                const SizedBox(width: AppSpacing.s),
                Expanded(
                  child: Text(
                    tier.name,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleM,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (isMember)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: AppSpacing.xxs),
                    decoration: BoxDecoration(
                      color: _parseColor(tier.badgeColor).withValues(alpha: 0x15 / 255),
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6, height: 6,
                          decoration: BoxDecoration(color: _parseColor(tier.badgeColor), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Text(
                          'Member',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.micro,
                            fontWeight: FontWeight.w700,
                            color: _parseColor(tier.badgeColor),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  FilledButton(
                    onPressed: () => _joinTier(tier),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.eco,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m, vertical: AppSpacing.xs),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      '${tier.priceCoinsMonthly} coins/mo',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.meta,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Text(
                  '${tier.priceCoinsMonthly} coins',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.body,
                    fontWeight: FontWeight.w800,
                    color: AppColors.eco,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '/month',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textTertiary,
                  ),
                ),
                if (tier.priceCoinsYearly != null) ...[
                  const SizedBox(width: AppSpacing.m),
                  Text(
                    '${tier.priceCoinsYearly} coins/yr',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.meta,
                      fontWeight: FontWeight.w600,
                      color: AppColors.emerald,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Save ${(tier.yearlyDiscount * 100).round()}%',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w700,
                      color: AppColors.emerald,
                    ),
                  ),
                ],
                const Spacer(),
                const Icon(Icons.people_rounded, size: 14, color: AppColors.textTertiary),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '${tier.memberCount}',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: AppTypography.meta,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            if (tier.description != null && tier.description!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Text(
                tier.description!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.bodyS,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            if (tier.perks.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              ...tier.perks.map((perk) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.eco),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            perk,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.bodyS,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPostCard(FanClubPost post) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.xs),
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
                if (post.isPinned) ...[
                  const Icon(Icons.push_pin_rounded, size: 14, color: AppColors.eco),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Expanded(
                  child: Text(
                    post.title,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.titleM,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (post.isExclusive && post.tier != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: AppSpacing.xxs),
                    decoration: BoxDecoration(
                      color: _parseColor(post.tier!.badgeColor).withValues(alpha: 0x15 / 255),
                      borderRadius: BorderRadius.circular(AppRadius.circle),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6, height: 6,
                          decoration: BoxDecoration(
                            color: _parseColor(post.tier!.badgeColor),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        Text(
                          post.tier!.name,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: AppTypography.micro,
                            fontWeight: FontWeight.w700,
                            color: _parseColor(post.tier!.badgeColor),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (post.body != null && post.body!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s),
              Text(
                post.body!,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s),
            Text(
              _formatDate(post.createdAt),
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w500,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMembershipCard(FanClubMember membership) {
    final tier = membership.tier;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.xs),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Row(
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: tier != null
                    ? _parseColor(tier.badgeColor).withValues(alpha: 0x15 / 255)
                    : AppColors.containerFill,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.star_rounded,
                color: tier != null ? _parseColor(tier.badgeColor) : AppColors.eco,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tier?.name ?? 'Fan Club',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.body,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'Expires ${_formatDate(membership.expiresAt ?? membership.joinedAt.add(const Duration(days: 30)))}',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            _MemberStatusChip(status: membership.status),
          ],
        ),
      ),
    );
  }

  Future<void> _joinTier(FanClubTier tier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Join ${tier.name}?',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          'You will be charged ${tier.priceCoinsMonthly} coins per month. You will get exclusive access and a member badge.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.eco),
            child: const Text('Join'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _repo.joinTier(tier.id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Welcome to ${tier.name}!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  Future<void> _deleteTier(FanClubTier tier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Delete "${tier.name}"?',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          'This will permanently remove the tier and cancel all active memberships.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.coral),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _repo.deleteTier(tier.id);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  void _showCreateTierSheet() => _showTierSheet();

  void _showEditTierSheet(FanClubTier tier) => _showTierSheet(tier: tier);

  void _showTierSheet({FanClubTier? tier}) {
    final nameCtrl = TextEditingController(text: tier?.name ?? '');
    final descCtrl = TextEditingController(text: tier?.description ?? '');
    final monthlyCtrl = TextEditingController(
      text: tier?.priceCoinsMonthly.toString() ?? '',
    );
    final yearlyCtrl = TextEditingController(
      text: tier?.priceCoinsYearly?.toString() ?? '',
    );
    final perksCtrl = TextEditingController(
      text: tier?.perks.join(', ') ?? '',
    );
    final badgeCtrl = TextEditingController(
      text: tier?.badgeColor ?? '#F5A623',
    );
    bool isActive = tier?.isActive ?? true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.l)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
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
                        width: 36, height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.textDim,
                          borderRadius: BorderRadius.circular(AppRadius.circle),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.l),
                    Text(
                      tier == null ? 'Create Tier' : 'Edit Tier',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: AppTypography.titleL,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    _buildLabel('Tier Name'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(nameCtrl, 'e.g. Gold Fan Club'),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Description (optional)'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(descCtrl, 'What do members get?', maxLines: 2),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Monthly price (coins)'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(monthlyCtrl, 'e.g. 100', keyboardType: TextInputType.number),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Yearly price (coins, optional)'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(yearlyCtrl, 'e.g. 1000', keyboardType: TextInputType.number),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Badge color (hex)'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(badgeCtrl, '#F5A623'),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Perks (comma-separated)'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(perksCtrl, 'e.g. Exclusive content, Badge, Early access'),
                    if (tier != null) ...[
                      const SizedBox(height: AppSpacing.m),
                      Row(
                        children: [
                          Text(
                            'Active',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          Switch(
                            value: isActive,
                            onChanged: (v) => setSheetState(() => isActive = v),
                            activeThumbColor: AppColors.eco,
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          final monthly = int.tryParse(monthlyCtrl.text.trim()) ?? 0;
                          if (name.isEmpty || monthly <= 0) return;

                          final yearly = int.tryParse(yearlyCtrl.text.trim());
                          final perks = perksCtrl.text
                              .split(',')
                              .map((p) => p.trim())
                              .where((p) => p.isNotEmpty)
                              .toList();
                          final badge = badgeCtrl.text.trim().isEmpty
                              ? '#F5A623'
                              : badgeCtrl.text.trim();

                          try {
                            if (tier == null) {
                              await _repo.createTier(
                                name: name,
                                description: descCtrl.text.trim().isEmpty
                                    ? null
                                    : descCtrl.text.trim(),
                                priceCoinsMonthly: monthly,
                                priceCoinsYearly: yearly,
                                perks: perks,
                                badgeColor: badge,
                              );
                            } else {
                              await _repo.updateTier(
                                tier.id,
                                name: name,
                                description: descCtrl.text.trim().isEmpty
                                    ? null
                                    : descCtrl.text.trim(),
                                priceCoinsMonthly: monthly,
                                priceCoinsYearly: yearly,
                                perks: perks,
                                badgeColor: badge,
                                isActive: isActive,
                              );
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) await _load();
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
                          tier == null ? 'Create Tier' : 'Save Changes',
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
      },
    );
  }

  void _showCreatePostSheet() {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String? selectedTierId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.l)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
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
                        width: 36, height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.textDim,
                          borderRadius: BorderRadius.circular(AppRadius.circle),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.l),
                    Text(
                      'New Exclusive Post',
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
                    _buildTextField(titleCtrl, 'Post title'),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Content'),
                    const SizedBox(height: AppSpacing.xs),
                    _buildTextField(bodyCtrl, 'Write your exclusive content...', maxLines: 4),
                    const SizedBox(height: AppSpacing.m),
                    _buildLabel('Required tier (optional)'),
                    const SizedBox(height: AppSpacing.xs),
                    if (_tiers.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
                        decoration: BoxDecoration(
                          color: AppColors.containerFill,
                          borderRadius: BorderRadius.circular(AppRadius.m),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            value: selectedTierId,
                            isExpanded: true,
                            dropdownColor: AppColors.surface,
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: AppTypography.body,
                              color: AppColors.textPrimary,
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Public (all fans)'),
                              ),
                              ..._tiers.map((t) => DropdownMenuItem(
                                    value: t.id,
                                    child: Text('${t.name} only'),
                                  )),
                            ],
                            onChanged: (v) => setSheetState(() => selectedTierId = v),
                          ),
                        ),
                      )
                    else
                      Text(
                        'No tiers available. Create a tier first.',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: AppTypography.caption,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.xl),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () async {
                          final title = titleCtrl.text.trim();
                          final body = bodyCtrl.text.trim();
                          if (title.isEmpty) return;

                          try {
                            await _repo.createPost(
                              widget.creatorId ?? '',
                              title,
                              body,
                              tierId: selectedTierId,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) await _load();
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
                        child: const Text(
                          'Publish Post',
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
          horizontal: AppSpacing.m, vertical: AppSpacing.s,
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

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = date.difference(now);
    if (diff.inDays <= 0) return 'Today';
    if (diff.inDays == 1) return 'Tomorrow';
    if (diff.inDays < 7) return 'In ${diff.inDays} days';
    return '${date.month}/${date.day}/${date.year}';
  }
}

class _TierMenu extends StatelessWidget {
  const _TierMenu({
    required this.tier,
    required this.onEdit,
    required this.onDelete,
  });

  final FanClubTier tier;
  final void Function(FanClubTier) onEdit;
  final Future<void> Function(FanClubTier) onDelete;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (value) {
        if (value == 'edit') onEdit(tier);
        if (value == 'delete') onDelete(tier);
      },
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.m),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              const Icon(Icons.edit_rounded, size: 16, color: AppColors.textSecondary),
              const SizedBox(width: AppSpacing.s),
              Text(
                'Edit',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              const Icon(Icons.delete_rounded, size: 16, color: AppColors.coral),
              const SizedBox(width: AppSpacing.s),
              Text(
                'Delete',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: AppTypography.body,
                  color: AppColors.coral,
                ),
              ),
            ],
          ),
        ),
      ],
      child: const Icon(
        Icons.more_vert_rounded,
        size: 20,
        color: AppColors.textTertiary,
      ),
    );
  }
}

class _MemberStatusChip extends StatelessWidget {
  const _MemberStatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      'active' => (AppColors.eco, 'Active'),
      'expired' => (AppColors.amber, 'Expired'),
      'cancelled' => (AppColors.coral, 'Cancelled'),
      _ => (AppColors.textTertiary, status),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s, vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0x15 / 255),
        borderRadius: BorderRadius.circular(AppRadius.circle),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: AppTypography.micro,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
