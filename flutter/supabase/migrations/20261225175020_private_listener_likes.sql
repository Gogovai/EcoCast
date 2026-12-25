-- Keep listener identities private while ranking public shows across accounts.
revoke all on public.likes from anon, public;
revoke update, truncate, references, trigger on public.likes from authenticated;
alter policy likes_select_public on public.likes to authenticated using(user_id=(select auth.uid()));
alter policy likes_select_public on public.likes rename to likes_select_own;

create schema if not exists catalog_internal;
revoke all on schema catalog_internal from public, anon, authenticated;
grant usage on schema catalog_internal to authenticated;
-- No parameters, dynamic SQL, account IDs or private content in the output.
create function catalog_internal.weekly_show_counts()
returns table(show_id uuid,total bigint)
language sql stable security definer set search_path=''
as $counts$
with weekly as (
 select case when l.content_type='podcast' then l.content_id else e."PodcastId" end show_id,l.user_id
 from public.likes l left join public.episodes e on l.content_type='episode' and e."Id"=l.content_id and e."IsPublished" and e."Status"='published'
 where l.created_at between now()-interval '7 days' and now() and (select auth.uid()) is not null
)
select w.show_id,count(distinct w.user_id) from weekly w join public.podcasts p on p."Id"=w.show_id
where p."IsPublic" and p."Status"='published' and w.user_id<>p."CreatorId" group by w.show_id
$counts$;
revoke all on function catalog_internal.weekly_show_counts() from public,anon,authenticated;
grant execute on function catalog_internal.weekly_show_counts() to authenticated;

create or replace view public.catalog_trending with (security_invoker=true) as
select p."Id",p."PublicId",p."CreatorId",p."Title",p."Description",p."Subtitle",p."Category",p."Language",p."Country",p."CoverImageUrl",p."BannerImageUrl",p."IsPublic",p."IsVerified",p."FollowersCount",p."EpisodeCount",p."TotalPlays",p."Status",p."ScheduledFor",p."PublishedAt",p."Tags",p."IsExplicit",p.age_rating,
ln(1+greatest(p."TotalPlays"::numeric,0))+ln(1+coalesce(b.total,0)::numeric) as trend_score
from public.podcasts p left join catalog_internal.weekly_show_counts() b on b.show_id=p."Id"
where p."IsPublic" and p."Status"='published';
