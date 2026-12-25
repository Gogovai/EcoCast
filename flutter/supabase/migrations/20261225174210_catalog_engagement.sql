alter table public.podcasts add column allow_comments boolean not null default true;
alter table public.episodes add column allow_comments boolean not null default true;
grant select (allow_comments) on public.podcasts to authenticated;
grant select (allow_comments) on public.episodes to authenticated;

create view public.open_episode_comments with (security_invoker=true) as
select e."Id",e."PublicId" from public.episodes e
left join public.podcasts p on p."Id"=e."PodcastId"
where e."IsPublished" and e."Status"='published' and e.allow_comments
and (e."PodcastId" is null or (p.allow_comments and p."IsPublic" and p."Status"='published'));

revoke all on public.open_episode_comments from public,anon,authenticated;
grant select on public.open_episode_comments to authenticated;
create policy comments_open_insert on public.comments as restrictive for insert to authenticated
with check (exists(select 1 from public.open_episode_comments e where e."Id"=episode_id));
create policy comments_open_update on public.comments as restrictive for update to authenticated
using (user_id=(select auth.uid()))
with check (exists(select 1 from public.open_episode_comments e where e."Id"=episode_id));

create policy likes_published on public.likes as restrictive for insert to authenticated
with check ((content_type='podcast' and exists(select 1 from public.podcasts p where p."Id"=content_id and p."Status"='published' and p."IsPublic"))
or (content_type='episode' and exists(select 1 from public.episodes e where e."Id"=content_id and e."IsPublished" and e."Status"='published')));

-- Only server timestamps qualify for the weekly boost.
revoke insert on public.likes from authenticated;
grant insert(user_id,content_id,content_type) on public.likes to authenticated;
create index likes_recent_catalog on public.likes(created_at desc) include(content_type,content_id,user_id);

create view public.catalog_trending with (security_invoker=true) as
with weekly as (
 select case when l.content_type='podcast' then l.content_id else e."PodcastId" end show_id,l.user_id
 from public.likes l left join public.episodes e on l.content_type='episode' and e."Id"=l.content_id and e."IsPublished" and e."Status"='published'
 where l.created_at between now()-interval '7 days' and now()
), boosts as (
 select show_id,count(distinct user_id) total from weekly w join public.podcasts p on p."Id"=w.show_id
 where w.user_id<>p."CreatorId" group by show_id
)
select p."Id",p."PublicId",p."CreatorId",p."Title",p."Description",p."Subtitle",p."Category",p."Language",p."Country",p."CoverImageUrl",p."BannerImageUrl",p."IsPublic",p."IsVerified",p."FollowersCount",p."EpisodeCount",p."TotalPlays",p."Status",p."ScheduledFor",p."PublishedAt",p."Tags",p."IsExplicit",p.age_rating,
ln(1+greatest(p."TotalPlays"::numeric,0))+ln(1+coalesce(b.total,0)::numeric) as trend_score
from public.podcasts p left join boosts b on b.show_id=p."Id"
where p."IsPublic" and p."Status"='published';
revoke all on public.catalog_trending from public,anon,authenticated;
grant select on public.catalog_trending to authenticated;
-- Batched, account-specific heart state; expose no other listener identities.
create view public.catalog_hearts with (security_invoker=true) as
select 'podcast'::text kind,p."PublicId" item,p."Id" target, l.user_id is not null liked
from public.podcasts p left join public.likes l on l.content_type='podcast' and l.content_id=p."Id" and l.user_id=(select auth.uid())
where p."Status"='published' and p."IsPublic"
union all
select 'episode',e."PublicId",e."Id",l.user_id is not null
from public.episodes e left join public.likes l on l.content_type='episode' and l.content_id=e."Id" and l.user_id=(select auth.uid())
where e."Status"='published' and e."IsPublished";
revoke all on public.catalog_hearts from public,anon,authenticated;
grant select on public.catalog_hearts to authenticated;
