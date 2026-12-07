import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Keep distinct page identities while showing the destination on the next frame.
Page<void> instantPage(Widget child, String routeKey) =>
    NoTransitionPage<void>(key: ValueKey(routeKey), child: child);
