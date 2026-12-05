-- Замінити ключ редагування (якщо старий загублено або він «втік»).
-- Дані не чіпає. Старий ключ одразу перестає діяти.
delete from private.settings;
with k as (select translate(encode(extensions.gen_random_bytes(18), 'base64'), '+/', '-_') as key),
     ins as (insert into private.settings (edit_key_hash)
             select encode(extensions.digest(key, 'sha256'), 'hex') from k)
select key as "НОВИЙ КЛЮЧ РЕДАГУВАННЯ — збережіть у менеджер паролів" from k;
