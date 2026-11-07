-- Production migration recovered from recorded Supabase SQL; version 20261106044921.
CREATE OR REPLACE FUNCTION public.has_active_premium()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $$
 SELECT EXISTS (
  SELECT 1 FROM public.subscriptions
  WHERE user_id = (SELECT auth.uid())
    AND status IN ('active','trialing')
    AND current_period_end IS NOT NULL
    AND current_period_end > now()
 );
$$;
