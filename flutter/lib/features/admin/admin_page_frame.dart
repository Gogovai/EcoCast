import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/widgets/detail_scaffold.dart';

class AdminPageFrame extends StatelessWidget {
  const AdminPageFrame({
    super.key,
    required this.title,
    required this.child,
    this.embedded = false,
  });

  final String title;
  final Widget child;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    if (embedded) return child;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: DetailScaffold(
            title: title,
            child: SafeArea(top: false, child: child),
          ),
        ),
      ),
    );
  }
}

class AdminMetricPair extends StatelessWidget {
  const AdminMetricPair({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final paired =
          constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(320);
      final width = paired
          ? (constraints.maxWidth - gap) / 2
          : constraints.maxWidth;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final card in children) SizedBox(width: width, child: card),
        ],
      );
    },
  );
}

class AdminDetailRow extends StatelessWidget {
  const AdminDetailRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Text(
      label,
      style: theme.textTheme.labelMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final content = SelectableText(value, style: theme.textTheme.bodyMedium);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth <
              MediaQuery.textScalerOf(context).scale(400)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [heading, const SizedBox(height: 2), content],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 144, child: heading),
              Expanded(child: content),
            ],
          );
        },
      ),
    );
  }
}

/// Review actions share column edges even when the buttons need two rows.
class AdminActionGroup extends StatelessWidget {
  const AdminActionGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final minWidth = MediaQuery.textScalerOf(context).scale(140);
        final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
            .floor()
            .clamp(1, children.length);
        final width = math.min(
          (constraints.maxWidth - (columns - 1) * gap) / columns,
          minWidth * 1.5,
        );
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final action in children)
              SizedBox(width: width, child: action),
          ],
        );
      },
    );
  }
}
