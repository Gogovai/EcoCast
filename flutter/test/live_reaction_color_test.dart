import 'package:flutter_test/flutter_test.dart';
import 'package:ecocast/core/theme/app_colors.dart';
import 'package:ecocast/features/live/live_reaction.dart';

void main() {
  test('all live-room reaction animations use the red accent', () {
    for (final reaction in ReactionType.values) {
      expect(reaction.color, AppColors.red, reason: '${reaction.name} reaction');
    }
  });
}
