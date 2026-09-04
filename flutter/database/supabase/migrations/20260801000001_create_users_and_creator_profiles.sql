-- EcoCast Supabase schema foundation
-- Creates the core profile tables used by authenticated users and creators.

create extension if not exists pgcrypto;

create table if not exists public.users (
    id uuid primary key references auth.users (id) on delete cascade,
    email text not null unique,
    username text not null unique,
    avatar_url text,
    role text not null default 'listener' check (role in ('listener', 'creator', 'admin')),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create table if not exists public.creator_profiles (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null unique references public.users (id) on delete cascade,
    creator_name text not null,
    category text not null,
    wallet_connection text,
    bio text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

create index if not exists idx_creator_profiles_user_id on public.creator_profiles (user_id);

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    insert into public.users (id, email, username, avatar_url, role, created_at, updated_at)
    values (
        new.id,
        coalesce(new.email, ''),
        coalesce(new.raw_user_meta_data ->> 'username', split_part(coalesce(new.email, ''), '@', 1)),
        new.raw_user_meta_data ->> 'avatar_url',
        coalesce(new.raw_user_meta_data ->> 'role', 'listener'),
        now(),
        now()
    )
    on conflict (id) do update
        set email = excluded.email,
            username = excluded.username,
            avatar_url = excluded.avatar_url,
            role = excluded.role,
            updated_at = now();
    return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;

create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_auth_user();
