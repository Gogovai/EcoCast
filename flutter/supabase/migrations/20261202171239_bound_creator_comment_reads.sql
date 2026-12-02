create or replace function public.get_creator_comments(p_limit integer default 50)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(page) order by created_at desc,id desc),'[]'::jsonb)
    from (
      select c.id,e."PublicId" as episode_public_id,e."Title" as episode_title,
             c.body,c.likes_count as likes,c.created_at,u.full_name as author_name,u.avatar_url as author_avatar
      from public.comments c
      join public.episodes e on e."Id"=c.episode_id
      join public.podcasts p on p."Id"=e."PodcastId"
      join public.users u on u.id=c.user_id
      where p."CreatorId"=v_uid
      order by c.created_at desc,c.id desc
      limit greatest(1,least(coalesce(p_limit,50),100))
    ) page
  );
end;
$$;
