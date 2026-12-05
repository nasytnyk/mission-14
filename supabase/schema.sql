-- Mission 14 — схема бази. Виконати один раз у Supabase → SQL Editor → New query → Run.

create table if not exists public.plots (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  boundary    jsonb not null,               -- [[lat,lng], ...]
  created_by  uuid not null default auth.uid() references auth.users(id),
  created_at  timestamptz not null default now()
);

create table if not exists public.trees (
  plot_id      uuid not null references public.plots(id) on delete cascade,
  num          int  not null,               -- номер дерева на ділянці
  lat          double precision not null,
  lng          double precision not null,
  status       text not null default 'planned' check (status in ('planned','planted')),
  planted_at   timestamptz,
  planted_lat  double precision,
  planted_lng  double precision,
  planted_by   uuid references auth.users(id),
  primary key (plot_id, num)
);

alter table public.plots enable row level security;
alter table public.trees enable row level security;

-- Читати можуть усі (карта публічна)
create policy "plots read"  on public.plots for select using (true);
create policy "trees read"  on public.trees for select using (true);

-- Ділянки створює/змінює/видаляє лише автор
create policy "plots insert" on public.plots for insert to authenticated with check (created_by = auth.uid());
create policy "plots update" on public.plots for update to authenticated using (created_by = auth.uid());
create policy "plots delete" on public.plots for delete to authenticated using (created_by = auth.uid());

-- Дерева додає/видаляє лише автор ділянки
create policy "trees insert" on public.trees for insert to authenticated
  with check (exists (select 1 from public.plots p where p.id = plot_id and p.created_by = auth.uid()));
create policy "trees delete" on public.trees for delete to authenticated
  using (exists (select 1 from public.plots p where p.id = plot_id and p.created_by = auth.uid()));

-- Позначати посадку може будь-який залогінений, але тільки поля посадки
create policy "trees plant" on public.trees for update to authenticated using (true) with check (true);
revoke update on public.trees from authenticated, anon;
grant update (status, planted_at, planted_lat, planted_lng, planted_by) on public.trees to authenticated;

-- Живе оновлення статусів між телефонами
alter publication supabase_realtime add table public.trees;
