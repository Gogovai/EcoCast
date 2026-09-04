-- ═════════════════════════════════════════════════════════════════════
-- Native regional coin pricing
--
-- Replaces the single USD → GHS FX conversion with *native* prices per
-- country, stored in `coin_package_prices`. Each active `coin_packages`
-- row keeps its USD `PriceAmount` as the universal fallback; countries
-- with a native price row display and charge that price in their own
-- currency (e.g. GH → GHS, NG → NGN, KE → KES).
--
--   • `coin_package_prices`        — (package, country) → native price
--   • `get_coin_packages(p_country)` — the only client read path: returns
--     every active package with the price/currency resolved for the
--     caller's country (falls back to USD when no native row exists).
--
-- The Edge Functions (`stripe-checkout`, `mobile-money-checkout`) resolve
-- the charge amount from the same table, so what the client displays is
-- exactly what the user is charged — never a client-supplied amount.
-- ═════════════════════════════════════════════════════════════════════

-- ── 1. Native price rows ─────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.coin_package_prices (
  package_id uuid NOT NULL REFERENCES public.coin_packages ("Id") ON DELETE CASCADE,
  country_code text NOT NULL,
  currency text NOT NULL,
  price numeric NOT NULL CHECK (price > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (package_id, country_code)
);

CREATE INDEX IF NOT EXISTS idx_coin_package_prices_country
  ON public.coin_package_prices (country_code);

-- Prices are public catalog data (same as `coin_packages`).
ALTER TABLE public.coin_package_prices ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "coin_package_prices_select_public" ON public.coin_package_prices;
CREATE POLICY "coin_package_prices_select_public" ON public.coin_package_prices
  FOR SELECT TO anon, authenticated USING (true);

GRANT SELECT ON public.coin_package_prices TO anon, authenticated;
GRANT ALL ON public.coin_package_prices TO service_role;

-- ── 2. Country-resolved package list ─────────────────────────────────
-- The client calls this with its ISO country code (from the device
-- locale). Returns every active package with the native price/currency
-- for that country, falling back to the USD `PriceAmount`.
CREATE OR REPLACE FUNCTION public.get_coin_packages(p_country text)
RETURNS TABLE (
  "CoinAmount" integer,
  price numeric,
  currency text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT cp."CoinAmount",
         COALESCE(cpp.price, cp."PriceAmount") AS price,
         COALESCE(cpp.currency, 'USD') AS currency
  FROM public.coin_packages cp
  LEFT JOIN public.coin_package_prices cpp
    ON cpp.package_id = cp."Id"
   AND upper(cpp.country_code) = upper(p_country)
  WHERE cp."Status" = 'active'
  ORDER BY cp."SortOrder";
$$;

GRANT EXECUTE ON FUNCTION public.get_coin_packages(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_coin_packages(text) TO service_role;

-- ── 3. Seeds — native prices for the seeded packages ─────────────────
-- Ghana (GHS), Nigeria (NGN) and Kenya (KES). These are starting points
-- an admin can tune per package without touching the USD base price.
INSERT INTO public.coin_package_prices (package_id, country_code, currency, price)
VALUES
  -- 500 coins
  ('60000000-0000-0000-0000-000000000101', 'GH', 'GHS', 75.00),
  ('60000000-0000-0000-0000-000000000101', 'NG', 'NGN', 7000.00),
  ('60000000-0000-0000-0000-000000000101', 'KE', 'KES', 640.00),
  -- 1,000 coins
  ('60000000-0000-0000-0000-000000000102', 'GH', 'GHS', 145.00),
  ('60000000-0000-0000-0000-000000000102', 'NG', 'NGN', 13500.00),
  ('60000000-0000-0000-0000-000000000102', 'KE', 'KES', 1250.00),
  -- 2,000 coins
  ('60000000-0000-0000-0000-000000000103', 'GH', 'GHS', 275.00),
  ('60000000-0000-0000-0000-000000000103', 'NG', 'NGN', 25000.00),
  ('60000000-0000-0000-0000-000000000103', 'KE', 'KES', 2400.00),
  -- 5,000 coins
  ('60000000-0000-0000-0000-000000000104', 'GH', 'GHS', 650.00),
  ('60000000-0000-0000-0000-000000000104', 'NG', 'NGN', 60000.00),
  ('60000000-0000-0000-0000-000000000104', 'KE', 'KES', 5750.00)
ON CONFLICT (package_id, country_code) DO NOTHING;
