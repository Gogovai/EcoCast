-- ═════════════════════════════════════════════════════════════════════
-- More native regional coin pricing — Tanzania, Uganda, South Africa
--
-- Follows `20260823000000_native_coin_pricing.sql`: one row per
-- (package, country) in `coin_package_prices`. Rates are rounded from
-- mid-2026 mid-market FX (TZS ≈ 2,647, UGX ≈ 3,683, ZAR ≈ 16.15 per USD)
-- against the USD base prices; an admin can tune per package without
-- touching the USD `PriceAmount`. Countries without a row keep falling
-- back to USD automatically — no code change needed.
-- ═════════════════════════════════════════════════════════════════════

INSERT INTO public.coin_package_prices (package_id, country_code, currency, price)
VALUES
  -- Tanzania (TZS)
  ('60000000-0000-0000-0000-000000000101', 'TZ', 'TZS', 13200.00),
  ('60000000-0000-0000-0000-000000000102', 'TZ', 'TZS', 26500.00),
  ('60000000-0000-0000-0000-000000000103', 'TZ', 'TZS', 50000.00),
  ('60000000-0000-0000-0000-000000000104', 'TZ', 'TZS', 119000.00),
  -- Uganda (UGX)
  ('60000000-0000-0000-0000-000000000101', 'UG', 'UGX', 18400.00),
  ('60000000-0000-0000-0000-000000000102', 'UG', 'UGX', 36800.00),
  ('60000000-0000-0000-0000-000000000103', 'UG', 'UGX', 70000.00),
  ('60000000-0000-0000-0000-000000000104', 'UG', 'UGX', 166000.00),
  -- South Africa (ZAR)
  ('60000000-0000-0000-0000-000000000101', 'ZA', 'ZAR', 81.00),
  ('60000000-0000-0000-0000-000000000102', 'ZA', 'ZAR', 161.00),
  ('60000000-0000-0000-0000-000000000103', 'ZA', 'ZAR', 307.00),
  ('60000000-0000-0000-0000-000000000104', 'ZA', 'ZAR', 727.00)
ON CONFLICT (package_id, country_code) DO NOTHING;
