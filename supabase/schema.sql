-- MeFrita — schema inicial para Supabase
-- Execute no SQL Editor de um projeto Supabase novo.
-- O frontend estático NÃO deve receber a service_role key.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  handle text not null unique check (handle ~ '^[a-zA-Z0-9_]{3,24}$'),
  display_name text not null check (char_length(display_name) between 1 and 60),
  bio text not null default '' check (char_length(bio) <= 160),
  avatar_path text,
  adult_confirmed boolean not null default false,
  accepted_terms_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  caption text not null default '' check (char_length(caption) <= 1000),
  image_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  is_hidden boolean not null default false,
  constraint post_has_content check (char_length(trim(caption)) > 0 or image_path is not null)
);

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now(),
  is_hidden boolean not null default false
);

create table if not exists public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  followed_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followed_id),
  constraint no_self_follow check (follower_id <> followed_id)
);

create table if not exists public.fires (
  user_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid references public.posts(id) on delete cascade,
  comment_id uuid references public.comments(id) on delete cascade,
  reason text not null check (char_length(reason) between 3 and 500),
  status text not null default 'pending' check (status in ('pending','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now(),
  constraint report_has_target check (post_id is not null or comment_id is not null)
);

create index if not exists posts_feed_idx on public.posts (created_at desc) where is_hidden = false;
create index if not exists posts_user_idx on public.posts (user_id, created_at desc);
create index if not exists comments_post_idx on public.comments (post_id, created_at asc);
create index if not exists follows_followed_idx on public.follows (followed_id);
create index if not exists fires_post_idx on public.fires (post_id);

-- Cria perfil automaticamente quando o usuário confirma o cadastro no Supabase Auth.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  safe_handle text;
begin
  safe_handle := coalesce(
    nullif(regexp_replace(lower(coalesce(new.raw_user_meta_data->>'handle','')), '[^a-z0-9_]', '', 'g'), ''),
    'user_' || substr(new.id::text, 1, 8)
  );
  insert into public.profiles (id, handle, display_name, adult_confirmed, accepted_terms_at)
  values (
    new.id,
    left(safe_handle, 24),
    left(coalesce(nullif(new.raw_user_meta_data->>'display_name',''), 'Pessoa nova'), 60),
    coalesce((new.raw_user_meta_data->>'adult_confirmed')::boolean, false),
    case when coalesce((new.raw_user_meta_data->>'terms_accepted')::boolean, false) then now() else null end
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.posts enable row level security;
alter table public.comments enable row level security;
alter table public.follows enable row level security;
alter table public.fires enable row level security;
alter table public.reports enable row level security;

-- Perfis públicos; cada pessoa só altera o próprio perfil.
drop policy if exists "Profiles are public" on public.profiles;
create policy "Profiles are public" on public.profiles for select using (true);
drop policy if exists "Users update own profile" on public.profiles;
create policy "Users update own profile" on public.profiles for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

-- Publicações públicas, mas só o dono pode criar/editar/apagar.
drop policy if exists "Visible posts are public" on public.posts;
create policy "Visible posts are public" on public.posts for select using (is_hidden = false);
drop policy if exists "Adults with accepted terms create posts" on public.posts;
create policy "Adults with accepted terms create posts" on public.posts for insert to authenticated
with check (
  auth.uid() = user_id and exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.adult_confirmed = true and p.accepted_terms_at is not null
  )
);
drop policy if exists "Owners update posts" on public.posts;
create policy "Owners update posts" on public.posts for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "Owners delete posts" on public.posts;
create policy "Owners delete posts" on public.posts for delete to authenticated using (auth.uid() = user_id);

-- Comentários públicos; criação e remoção pertencem à própria conta.
drop policy if exists "Visible comments are public" on public.comments;
create policy "Visible comments are public" on public.comments for select using (is_hidden = false);
drop policy if exists "Authenticated users comment" on public.comments;
create policy "Authenticated users comment" on public.comments for insert to authenticated with check (
  auth.uid() = user_id and exists (
    select 1 from public.profiles p where p.id = auth.uid() and p.adult_confirmed = true and p.accepted_terms_at is not null
  )
);
drop policy if exists "Owners delete comments" on public.comments;
create policy "Owners delete comments" on public.comments for delete to authenticated using (auth.uid() = user_id);

-- Seguir pessoas e reagir com fogo.
drop policy if exists "Follows are public" on public.follows;
create policy "Follows are public" on public.follows for select using (true);
drop policy if exists "Users manage own follows" on public.follows;
create policy "Users manage own follows" on public.follows for all to authenticated
using (auth.uid() = follower_id) with check (auth.uid() = follower_id and follower_id <> followed_id);

drop policy if exists "Fires are public" on public.fires;
create policy "Fires are public" on public.fires for select using (true);
drop policy if exists "Users manage own fires" on public.fires;
create policy "Users manage own fires" on public.fires for all to authenticated
using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Denúncias são privadas para quem denuncia e para a equipe com acesso administrativo.
drop policy if exists "Users submit reports" on public.reports;
create policy "Users submit reports" on public.reports for insert to authenticated with check (auth.uid() = reporter_id);
drop policy if exists "Users view own reports" on public.reports;
create policy "Users view own reports" on public.reports for select to authenticated using (auth.uid() = reporter_id);

-- Bucket público para fotos de perfil e publicações. Uploads só na pasta do próprio UID.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mefrita-public', 'mefrita-public', true, 8388608, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Public can view MeFrita images" on storage.objects;
create policy "Public can view MeFrita images" on storage.objects for select using (bucket_id = 'mefrita-public');
drop policy if exists "Users upload own MeFrita images" on storage.objects;
create policy "Users upload own MeFrita images" on storage.objects for insert to authenticated
with check (bucket_id = 'mefrita-public' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "Users update own MeFrita images" on storage.objects;
create policy "Users update own MeFrita images" on storage.objects for update to authenticated
using (bucket_id = 'mefrita-public' and (storage.foldername(name))[1] = auth.uid()::text)
with check (bucket_id = 'mefrita-public' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "Users delete own MeFrita images" on storage.objects;
create policy "Users delete own MeFrita images" on storage.objects for delete to authenticated
using (bucket_id = 'mefrita-public' and (storage.foldername(name))[1] = auth.uid()::text);
