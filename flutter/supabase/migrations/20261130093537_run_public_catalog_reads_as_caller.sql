-- Public catalog reads respect the caller's row policies.
ALTER FUNCTION public.get_categories_with_counts() SECURITY INVOKER;
ALTER FUNCTION public.get_coin_packages(text) SECURITY INVOKER;
ALTER FUNCTION public.get_live_categories() SECURITY INVOKER;
ALTER FUNCTION public.get_podcast_languages() SECURITY INVOKER;
ALTER FUNCTION public.get_trending_hashtags(integer) SECURITY INVOKER;
