import 'package:flutter/widgets.dart';

/// Exposes the active shell tab index to every branch below the shell.
///
/// GoRouter re-invokes the `StatefulShellRoute` builder with a fresh
/// [StatefulNavigationShell] whenever the active branch changes, so
/// [AppShell] rebuilds with the new index and this scope notifies dependents
/// (e.g. [BranchEntrance] widgets) that the active tab changed.
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.currentIndex,
    required super.child,
  });

  /// Index of the currently active shell branch (0..4).
  final int currentIndex;

  /// Registers a dependency and returns the nearest scope.
  static ShellScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    assert(scope != null, 'ShellScope not found above this context');
    return scope!;
  }

  @override
  bool updateShouldNotify(ShellScope oldWidget) =>
      oldWidget.currentIndex != currentIndex;
}
