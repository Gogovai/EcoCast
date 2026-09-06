-- Featured collections only expose public, published content.
-- Keep the RPC callable by anonymous listeners without SECURITY DEFINER
-- privileges; the underlying tables already have public SELECT policies.
create or replace function public.get_featured_collections()
returns jsonb
language plpgsql
security invoker
set search_path = public
as $function$
declare
  result jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', fc.id,
    'slug', fc.slug,
    'title', fc.title,
    'description', fc.description,
    'accent', fc.accent,
    'cover_url', fc.cover_url,
    'collection_type', fc.collection_type,
    'category', fc.category,
    'podcasts', coalesce((
      select jsonb_agg(row_to_json(t))
      from (
        select p.*, pr.display_name as creator_name, pr.avatar_url as creator_avatar
        from public.podcasts p
        left join public.profiles pr on pr.id = p."CreatorId"
        where p."Status" = 'published'
          and (fc.collection_type <> 'category' or p."Category" = fc.category)
          and (fc.collection_type <> 'new_releases' or p."PublishedAt" >= now() - interval '30 days')
        order by case fc.collection_type
                   when 'editor_picks' then p."TotalPlays"
                   when 'trending_week' then p."TotalPlays"
                   when 'most_shared' then p."FollowersCount"
                   when 'new_releases' then extract(epoch from p."PublishedAt")
                   else p."TotalPlays"
                 end desc, p."TotalPlays" desc
        limit 6
      ) t), '[]'::jsonb)
    ) order by fc.sort_order, fc.id)) into result
  from public.featured_collections fc
  where fc.is_active;

  return coalesce(result, '[]'::jsonb);
end;
$function$;
