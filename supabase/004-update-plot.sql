-- Mission 14 — редагування опублікованої ділянки (назва, межа, мітки).
-- Виконати один раз у Supabase → SQL Editor → Run. Дані не видаляє.

create or replace function public.update_plot(k text, p_id uuid, p_name text, p_boundary jsonb, p_trees jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private.key_ok(k) then raise exception 'Невірний ключ редагування'; end if;
  if not exists (select 1 from public.plots where id = p_id) then raise exception 'Ділянку не знайдено'; end if;
  if jsonb_array_length(p_boundary) < 3 then raise exception 'Межа має мати щонайменше 3 точки'; end if;
  if p_name !~ '^[^\s/?#%\\]+$' then raise exception 'Назва без пробілів і символів / ? # %% \'; end if;
  if exists (select 1 from public.plots where lower(name) = lower(p_name) and id <> p_id) then
    raise exception 'Ділянка з назвою «%» вже існує', p_name; end if;
  update public.plots set name = p_name, boundary = p_boundary where id = p_id;
  delete from public.trees where plot_id = p_id;
  insert into public.trees (plot_id, num, lat, lng)
    select p_id, e.n, (e.v->>0)::double precision, (e.v->>1)::double precision
    from jsonb_array_elements(p_trees) with ordinality as e(v, n);
end $$;

grant execute on function public.update_plot(text, uuid, text, jsonb, jsonb) to anon;
notify pgrst, 'reload schema';
