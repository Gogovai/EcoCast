-- Editorial recognition only. No paid entitlement or role is granted.
create table public.creator_gold_badges (
  user_id uuid primary key references public.creator_profiles(user_id) on delete cascade
);
alter table public.creator_gold_badges enable row level security;
revoke all on public.creator_gold_badges from public, anon, authenticated;
grant select on public.creator_gold_badges to authenticated;
create policy "Read verified creator badges" on public.creator_gold_badges
  for select to authenticated using (exists (
    select 1 from public.creator_profiles c
    where c.user_id = creator_gold_badges.user_id and c.is_verified
  ));
