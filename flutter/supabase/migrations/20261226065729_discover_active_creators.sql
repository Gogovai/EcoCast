-- Keep the older public rankings separate from the signed-in directory.
create function rpc_internal.discover_creators(p_after uuid default null)
returns table(user_id uuid, full_name text, username text, avatar_url text,
              is_verified boolean, followers bigint, podcast_count bigint)
language sql stable security definer set search_path = pg_catalog as $$
  with page as materialized (
    select u.id, u.username, u.avatar_url, u.full_name
    from public.users u
    where u.status = 'active' and u.role in ('creator','admin')
      and (p_after is null or u.id > p_after)
      and u.id <> (select auth.uid())
      and exists (select from public.users me where me.id = (select auth.uid()) and me.status = 'active')
      and not exists (
        select from public.user_blocks b
        where (b.blocker_id = (select auth.uid()) and b.blocked_id = u.id)
           or (b.blocked_id = (select auth.uid()) and b.blocker_id = u.id)
      )
    order by u.id limit 100
  )
  select u.id,
    coalesce(nullif(trim(p.display_name),''),
      case when u.full_name not like '%@%' then nullif(trim(u.full_name),'') end,
      nullif(p.username,''), nullif(u.username,''), 'Creator')::text,
    coalesce(nullif(p.username,''),u.username,'')::text,
    coalesce(nullif(p.avatar_url,''),u.avatar_url,'')::text,
    coalesce(cp.is_verified,false),
    (select count(*) from public.user_follows f where f.following_id = u.id),
    (select count(*) from public.podcasts s where s."CreatorId" = u.id and s."Status" = 'published' and s."IsPublic")
  from page u
  left join public.profiles p on p.id = u.id
  left join public.creator_profiles cp on cp.user_id = u.id
  order by u.id
$$;

create function public.discover_creators(p_after uuid default null)
returns table(user_id uuid, full_name text, username text, avatar_url text,
              is_verified boolean, followers bigint, podcast_count bigint)
language sql stable security invoker set search_path = pg_catalog as $$
  select * from rpc_internal.discover_creators(p_after) order by user_id
$$;

revoke all on function rpc_internal.discover_creators(uuid), public.discover_creators(uuid) from public, anon;
grant execute on function rpc_internal.discover_creators(uuid), public.discover_creators(uuid) to authenticated;
