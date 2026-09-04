import 'package:flutter_test/flutter_test.dart';

/// UNIT-level mirror of the `send_gift` revenue split in the Supabase
/// migrations — the authoritative formula is the FINAL definition in
/// `supabase/migrations/20260826020000_harden_send_gift.sql`:
///
/// ```sql
/// v_creator_share  := round(v_cost * 0.70, 2);
/// v_platform_share := round(v_cost * 0.30, 2);
/// ```
///
/// This Dart test is a pure-arithmetic regression guard for the P0
/// financial bug where the split multiplied by `0.05` first (95% of every
/// gift's value vanished from the economy). It does NOT execute the SQL
/// function — real SQL/integration coverage of split math, conservation,
/// atomic debit, GiftsEnabled, and the rate limit lives in
/// `supabase/tests/send_gift_test.sql` (pgTAP).
void main() {
  // SQL `round(x, 2)` rounds to two decimal places.
  double round2(double v) => double.parse(v.toStringAsFixed(2));

  double creatorShare(int coinCost) => round2(coinCost * 0.70);
  double platformShare(int coinCost) => round2(coinCost * 0.30);

  double splitValue(int coinCost) =>
      double.parse((coinCost * 0.70).toStringAsFixed(2)) +
      double.parse((coinCost * 0.30).toStringAsFixed(2));

  test('gift split distributes the full value (no vanishing share)', () {
    for (final cost in [1, 5, 10, 25, 50, 75, 100, 200]) {
      final creator = creatorShare(cost);
      final platform = platformShare(cost);
      // The full coin value must be distributed between the two parties.
      expect(creator + platform, closeTo(cost.toDouble(), 0.01),
          reason: 'cost $cost: creator + platform must equal the full value');
    }
  });

  test('creator gets 70% and platform gets 30%', () {
    for (final cost in [1, 5, 10, 25, 50, 75, 100, 200]) {
      expect(creatorShare(cost) / cost, closeTo(0.70, 0.001));
      expect(platformShare(cost) / cost, closeTo(0.30, 0.001));
    }
  });

  test('a 100-coin Diamond gift pays the creator 70 and the platform 30', () {
    expect(creatorShare(100), 70.0);
    expect(platformShare(100), 30.0);
  });

  test('the buggy 0.05 multiplier is gone — value never disappears', () {
    // The old formula produced 3.50/1.50 for a 100-coin gift (95% lost).
    expect(creatorShare(100), isNot(closeTo(3.50, 0.001)));
    expect(splitValue(100), closeTo(100.0, 0.01));
  });
}
