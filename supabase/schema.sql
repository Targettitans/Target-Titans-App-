-- TARGET TITANS: Supabase schema
create extension if not exists pgcrypto;
create table if not exists public.teams(id uuid primary key default gen_random_uuid(),name text not null,invite_enabled boolean not null default true,created_at timestamptz default now());
create table if not exists public.profiles(id uuid primary key references auth.users(id) on delete cascade,team_id uuid references public.teams(id),player_name text not null,role text not null default 'player' check(role in ('captain','player')),created_at timestamptz default now());
create table if not exists public.team_invites(id uuid primary key default gen_random_uuid(),team_id uuid not null references public.teams(id),code text unique not null default encode(gen_random_bytes(18),'hex'),active boolean not null default true,created_by uuid references auth.users(id),created_at timestamptz default now());
create table if not exists public.games(id uuid primary key default gen_random_uuid(),team_id uuid not null references public.teams(id),opponent text not null,starts_at timestamptz not null,venue text,address text not null,created_by uuid references auth.users(id),created_at timestamptz default now());
create table if not exists public.votes(game_id uuid references public.games(id) on delete cascade,user_id uuid references auth.users(id) on delete cascade,status text not null check(status in ('Dabei','Vielleicht','Nicht dabei')),updated_at timestamptz default now(),primary key(game_id,user_id));
create table if not exists public.player_stats(user_id uuid primary key references public.profiles(id) on delete cascade,games int not null default 0,wins int not null default 0,losses int not null default 0,legs_won int not null default 0,legs_lost int not null default 0,one_eighties int not null default 0,high_finish int,average numeric(5,2),updated_at timestamptz default now());
create or replace function public.is_team_member(tid uuid) returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from profiles where id=auth.uid() and team_id=tid) $$;
create or replace function public.is_captain(tid uuid) returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from profiles where id=auth.uid() and team_id=tid and role='captain') $$;
alter table public.teams enable row level security; alter table public.profiles enable row level security; alter table public.team_invites enable row level security; alter table public.games enable row level security; alter table public.votes enable row level security; alter table public.player_stats enable row level security;
create policy "team members read team" on public.teams for select using(public.is_team_member(id));
create policy "members read profiles" on public.profiles for select using(public.is_team_member(team_id));
create policy "members read games" on public.games for select using(public.is_team_member(team_id));
create policy "captain manage games" on public.games for all using(public.is_captain(team_id)) with check(public.is_captain(team_id));
create policy "members read votes" on public.votes for select using(exists(select 1 from games g where g.id=game_id and is_team_member(g.team_id)));
create policy "players manage own vote" on public.votes for insert with check(user_id=auth.uid() and exists(select 1 from games g where g.id=game_id and is_team_member(g.team_id)));
create policy "players update own vote" on public.votes for update using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "members read stats" on public.player_stats for select using(exists(select 1 from profiles p where p.id=user_id and is_team_member(p.team_id)));
create policy "captain manage stats" on public.player_stats for all using(exists(select 1 from profiles p where p.id=user_id and is_captain(p.team_id))) with check(exists(select 1 from profiles p where p.id=user_id and is_captain(p.team_id)));
-- Registration hook: validate invite code and create profile. Configure as Supabase Auth Custom Access Token Hook is NOT sufficient;
-- safest production implementation is a database webhook/Edge Function after email verification. See README before public launch.
