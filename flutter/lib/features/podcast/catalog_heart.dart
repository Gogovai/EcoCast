import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/supabase_config.dart';
import '../../core/theme/app_colors.dart';
import '../../repositories/authentication_repository.dart';
import '../home/home_provider.dart' show trendingProvider;

typedef HeartKey = ({String viewer, String kind, int item});
typedef HeartState = ({String target, bool liked});

class CatalogHearts {
  final _pending = <HeartKey, Completer<HeartState?>>{};
  Future<HeartState?> read(HeartKey key) {
    if (_pending.isEmpty) scheduleMicrotask(_flush);
    return (_pending[key] ??= Completer<HeartState?>()).future;
  }

  Future<void> _flush() async {
    final requests = Map.of(_pending);
    _pending.clear();
    final client = SupabaseConfig.tryResolveClient();
    for (final kind in ['episode', 'podcast']) {
      final keys = requests.keys
          .where(
            (k) => k.kind == kind && k.viewer == client?.auth.currentUser?.id,
          )
          .toList();
      for (var i = 0; i < keys.length; i += 64) {
        final batch = keys.skip(i).take(64).toList();
        try {
          final rows = await client!
              .from('catalog_hearts')
              .select('item,target,liked')
              .eq('kind', kind)
              .inFilter('item', batch.map((k) => k.item).toList());
          for (final row in rows) {
            final key = (
              viewer: batch.first.viewer,
              kind: kind,
              item: row['item'] as int,
            );
            requests[key]?.complete((
              target: row['target'] as String,
              liked: row['liked'] == true,
            ));
          }
        } catch (_) {
          for (final key in batch) {
            if (!requests[key]!.isCompleted)
              requests[key]!.completeError(StateError('Unavailable'));
          }
        }
      }
    }
    for (final c in requests.values) {
      if (!c.isCompleted) c.complete(null);
    }
  }

  Future<void> save(HeartKey key, HeartState next) async {
    final client = SupabaseConfig.tryResolveClient();
    if (client == null || client.auth.currentUser?.id != key.viewer)
      throw StateError('Sign in');
    final values = {
      'user_id': key.viewer,
      'content_type': key.kind,
      'content_id': next.target,
    };
    if (next.liked) {
      await client
          .from('likes')
          .upsert(
            values,
            onConflict: 'user_id,content_type,content_id',
            ignoreDuplicates: true,
          );
    } else {
      await client.from('likes').delete().match(values);
    }
  }
}

final catalogHeartsProvider = Provider((ref) => CatalogHearts());
final catalogHeartProvider = FutureProvider.autoDispose
    .family<HeartState?, HeartKey>(
      (ref, key) => ref.watch(catalogHeartsProvider).read(key),
    );

class CatalogHeart extends ConsumerStatefulWidget {
  const CatalogHeart({
    super.key,
    required this.item,
    this.kind = 'episode',
    this.label = false,
  });
  final int? item;
  final String kind;
  final bool label;
  @override
  ConsumerState<CatalogHeart> createState() => _CatalogHeartState();
}

class _CatalogHeartState extends ConsumerState<CatalogHeart> {
  HeartKey? _pending;
  @override
  Widget build(BuildContext context) {
    final viewer = ref.watch(currentUserProvider)?.id;
    final item = widget.item;
    if (viewer == null || item == null || item <= 0)
      return const SizedBox.shrink();
    final key = (viewer: viewer, kind: widget.kind, item: item);
    final data = ref.watch(catalogHeartProvider(key));
    final current = data.value;
    final busy = _pending == key;
    final liked = (current?.liked ?? false) != busy;
    final title = liked ? 'Unlike' : 'Like';
    Future<void> toggle() async {
      if (_pending != null) return;
      if (current == null) {
        ref.invalidate(catalogHeartProvider(key));
        return;
      }
      setState(() => _pending = key);
      try {
        await ref.read(catalogHeartsProvider).save(key, (
          target: current.target,
          liked: !current.liked,
        ));
        if (!mounted) return;
        ref.invalidate(catalogHeartProvider(key));
        ref.invalidate(trendingProvider);
        await ref.read(catalogHeartProvider(key).future);
      } catch (_) {
        if (context.mounted)
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Couldn’t update your like. Try again.'),
            ),
          );
      } finally {
        if (mounted) setState(() => _pending = null);
      }
    }

    final icon = Icon(
      liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      color: liked ? AppColors.coral : AppColors.textSecondary,
      size: 21,
    );
    final action = busy || data.isLoading ? null : toggle;
    return widget.label
        ? TextButton.icon(
            onPressed: action,
            icon: icon,
            label: Text(title),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              minimumSize: const Size(44, 46),
              backgroundColor: AppColors.surfaceSubtle,
            ),
          )
        : IconButton(
            tooltip: '$title ${widget.kind}',
            onPressed: action,
            icon: icon,
          );
  }
}
