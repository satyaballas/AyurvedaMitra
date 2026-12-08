-- AyurvedaMitra: run once in Supabase → SQL Editor → New query → Run.
-- Each person can only read and write their own rows (row-level security).

create table if not exists public.profiles (
  user_id    uuid primary key references auth.users (id) on delete cascade default auth.uid(),
  data       jsonb not null default '{}'::jsonb,   -- profile, vitals and Prakriti answers
  updated_at timestamptz not null default now()
);

-- One compact row per dish eaten (no photos; those stay on the phone).
create table if not exists public.meals (
  id         text primary key,                      -- generated on the phone
  user_id    uuid not null references auth.users (id) on delete cascade default auth.uid(),
  eaten_at   timestamptz not null,
  slot       text not null,
  food_id    text not null,
  servings   real not null,
  kcal       real not null,
  custom     jsonb,                                 -- only for dishes outside the catalogue
  deleted    boolean not null default false,
  updated_at timestamptz not null default now()
);

create index if not exists meals_user_time on public.meals (user_id, eaten_at desc);

alter table public.profiles enable row level security;
alter table public.meals enable row level security;

-- Only signed-in users reach these tables through the API; the anonymous role gets nothing.
revoke all on public.profiles, public.meals from anon;
grant select, insert, update, delete on public.profiles, public.meals to authenticated;

drop policy if exists "own profile" on public.profiles;
create policy "own profile" on public.profiles
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "own meals" on public.meals;
create policy "own meals" on public.meals
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
