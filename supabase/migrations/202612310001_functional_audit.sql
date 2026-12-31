create or replace function public.audit_personal_record_changes()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  changed_record jsonb;
  owner_id uuid;
  record_id uuid;
begin
  if tg_op = 'DELETE' then
    changed_record := to_jsonb(old);
  else
    changed_record := to_jsonb(new);
  end if;
  owner_id := coalesce(
    nullif(changed_record->>'user_id', '')::uuid,
    nullif(changed_record->>'id', '')::uuid
  );
  record_id := coalesce(
    nullif(changed_record->>'id', '')::uuid,
    nullif(changed_record->>'user_id', '')::uuid
  );

  if owner_id is not null then
    insert into public.audit_logs (user_id, action, entity_type, entity_id)
    values (owner_id, lower(tg_op), tg_table_name, record_id);
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists audit_profile_changes on public.profiles;
create trigger audit_profile_changes
after insert or update or delete on public.profiles
for each row execute function public.audit_personal_record_changes();

drop trigger if exists audit_settings_changes on public.user_settings;
create trigger audit_settings_changes
after insert or update or delete on public.user_settings
for each row execute function public.audit_personal_record_changes();
