-- Mission 14 — схема бази (v3).
-- Виконати в Supabase → SQL Editor → New query → Run.
-- Після нього виконати 003-plot-names.sql (правила назв ділянок для адрес).
-- Ключ редагування НЕ змінює (він у private.settings; новий ключ — new-edit-key.sql).
-- УВАГА: видаляє і створює таблиці заново (усі ділянки й дерева буде стерто).
--
-- Модель доступу:
--   * читати ділянки й мітки може будь-хто;
--   * прямий запис у таблиці закритий для всіх;
--   * писати можна лише через функції publish_plot / delete_plot, які перевіряють ключ
--     (у базі зберігається тільки sha256-хеш ключа).

drop table if exists public.trees;
drop table if exists public.plots;
drop function if exists public.is_editor();

create table public.plots (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  boundary    jsonb not null,               -- [[lat,lng], ...] — вершини багатокутника
  created_at  timestamptz not null default now()
);

create table public.trees (                 -- мітки дерев
  plot_id  uuid not null references public.plots(id) on delete cascade,
  num      int  not null,                   -- номер мітки на ділянці
  lat      double precision not null,
  lng      double precision not null,
  primary key (plot_id, num)
);

create schema if not exists private;
create table if not exists private.settings (edit_key_hash text not null);
revoke all on schema private from anon, authenticated;

create or replace function private.key_ok(k text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.settings
    where edit_key_hash = encode(extensions.digest(coalesce(k, ''), 'sha256'), 'hex'));
$$;

-- Перевірка ключа для кнопки «Редагувати»
create or replace function public.check_edit_key(k text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.key_ok(k);
$$;

-- Опублікувати ділянку разом з мітками: p_trees = [[lat,lng], ...]
create or replace function public.publish_plot(k text, p_name text, p_boundary jsonb, p_trees jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare new_id uuid;
begin
  if not private.key_ok(k) then raise exception 'Невірний ключ редагування'; end if;
  if jsonb_array_length(p_boundary) < 3 then raise exception 'Межа має мати щонайменше 3 точки'; end if;
  insert into public.plots (name, boundary) values (p_name, p_boundary) returning id into new_id;
  insert into public.trees (plot_id, num, lat, lng)
    select new_id, e.n, (e.v->>0)::double precision, (e.v->>1)::double precision
    from jsonb_array_elements(p_trees) with ordinality as e(v, n);
  return new_id;
end $$;

-- Видалити ділянку (мітки видаляються каскадно)
create or replace function public.delete_plot(k text, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.key_ok(k) then raise exception 'Невірний ключ редагування'; end if;
  delete from public.plots where id = p_id;
end $$;

alter table public.plots enable row level security;
alter table public.trees enable row level security;
create policy "read" on public.plots for select using (true);
create policy "read" on public.trees for select using (true);

grant usage on schema public to anon;
grant select on public.plots, public.trees to anon;
revoke insert, update, delete on public.plots, public.trees from anon, authenticated;
revoke execute on function private.key_ok(text) from public, anon, authenticated;
grant execute on function public.check_edit_key(text), public.publish_plot(text, text, jsonb, jsonb),
  public.delete_plot(text, uuid) to anon;

-- PostgREST: одразу підхопити нові функції
notify pgrst, 'reload schema';
