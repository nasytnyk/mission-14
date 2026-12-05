-- Mission 14 — схема бази (v2: без користувачів, режим редагування за ключем).
-- Виконати в Supabase → SQL Editor → New query → Run.
-- УВАГА: видаляє і створює таблиці заново (усі ділянки й дерева буде стерто).
-- В кінці покаже НОВИЙ КЛЮЧ РЕДАГУВАННЯ — збережіть його, він показується один раз.

drop table if exists public.trees;
drop table if exists public.plots;

create table public.plots (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  boundary    jsonb not null,               -- [[lat,lng], ...]
  created_at  timestamptz not null default now()
);

create table public.trees (
  plot_id      uuid not null references public.plots(id) on delete cascade,
  num          int  not null,               -- номер дерева на ділянці
  lat          double precision not null,
  lng          double precision not null,
  status       text not null default 'planned' check (status in ('planned','planted')),
  planted_at   timestamptz,
  planted_lat  double precision,
  planted_lng  double precision,
  primary key (plot_id, num)
);

-- Хеш ключа редагування. Схема private не доступна через API.
create schema if not exists private;
create table if not exists private.settings (edit_key_hash text not null);
revoke all on schema private from anon, authenticated;

-- true, якщо запит прийшов із правильним заголовком x-edit-key
create or replace function public.is_editor() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from private.settings
    where edit_key_hash = encode(extensions.digest(
      coalesce(current_setting('request.headers', true)::json->>'x-edit-key', ''), 'sha256'), 'hex'));
$$;

-- Для кнопки «Редагувати»: перевірити ключ, нічого не змінюючи
create or replace function public.check_edit_key(k text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.settings
    where edit_key_hash = encode(extensions.digest(k, 'sha256'), 'hex'));
$$;

alter table public.plots enable row level security;
alter table public.trees enable row level security;

-- Читати можуть усі
create policy "read"  on public.plots for select using (true);
create policy "read"  on public.trees for select using (true);
-- Писати — лише з ключем
create policy "edit"  on public.plots for all using (public.is_editor()) with check (public.is_editor());
create policy "edit"  on public.trees for all using (public.is_editor()) with check (public.is_editor());

-- Доступ ролей до таблиць (рядки однаково фільтрує RLS вище)
grant usage on schema public to anon;
grant select, insert, update, delete on public.plots, public.trees to anon;
grant execute on function public.is_editor(), public.check_edit_key(text) to anon;

-- Живе оновлення статусів між телефонами
alter publication supabase_realtime add table public.trees;

-- Згенерувати ключ редагування (старі ключі видаляються)
delete from private.settings;
with k as (select translate(encode(extensions.gen_random_bytes(18), 'base64'), '+/', '-_') as key),
     ins as (insert into private.settings (edit_key_hash)
             select encode(extensions.digest(key, 'sha256'), 'hex') from k)
select key as "НОВИЙ КЛЮЧ РЕДАГУВАННЯ — збережіть у менеджер паролів" from k;
