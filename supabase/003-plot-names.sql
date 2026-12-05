-- Mission 14 — назва ділянки стає її адресою: https://nasytnyk.github.io/mission-14/<назва>
-- Виконати один раз у Supabase → SQL Editor → Run. Дані не видаляє.
-- Правила назви: без пробілів і без символів / ? # % \ ; унікальна без огляду на регістр.

update public.plots set name = regexp_replace(name, '[\s/?#%\\]+', '-', 'g')
  where name ~ '[\s/?#%\\]';

alter table public.plots drop constraint if exists plots_name_format;
alter table public.plots add constraint plots_name_format
  check (name ~ '^[^\s/?#%\\]+$' and char_length(name) <= 80);
create unique index if not exists plots_name_unique on public.plots (lower(name));

create or replace function public.publish_plot(k text, p_name text, p_boundary jsonb, p_trees jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare new_id uuid;
begin
  if not private.key_ok(k) then raise exception 'Невірний ключ редагування'; end if;
  if jsonb_array_length(p_boundary) < 3 then raise exception 'Межа має мати щонайменше 3 точки'; end if;
  if p_name !~ '^[^\s/?#%\\]+$' then raise exception 'Назва без пробілів і символів / ? # %% \'; end if;
  if exists (select 1 from public.plots where lower(name) = lower(p_name)) then
    raise exception 'Ділянка з назвою «%» вже існує', p_name; end if;
  insert into public.plots (name, boundary) values (p_name, p_boundary) returning id into new_id;
  insert into public.trees (plot_id, num, lat, lng)
    select new_id, e.n, (e.v->>0)::double precision, (e.v->>1)::double precision
    from jsonb_array_elements(p_trees) with ordinality as e(v, n);
  return new_id;
end $$;

notify pgrst, 'reload schema';
