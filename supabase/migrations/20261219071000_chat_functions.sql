create or replace function public.soft_delete_message(target_message uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  update public.messages
  set deleted_at = now(),
      deleted_by = auth.uid(),
      updated_at = now()
  where id = target_message
    and is_conversation_member(conversation_id)
    and deleted_at is null;
end;
$$;

create or replace function public.edit_message(target_message uuid, new_body text)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  if coalesce(length(trim(new_body)), 0) = 0 then
    raise exception 'Message body is required';
  end if;

  update public.messages
  set body = trim(new_body),
      edited_at = now(),
      updated_at = now()
  where id = target_message
    and sender_id = auth.uid()
    and deleted_at is null;
end;
$$;

create or replace function public.mark_message_read(target_message uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.message_reads(message_id, user_id, read_at)
  select target_message, auth.uid(), now()
  where exists (
    select 1
    from public.messages m
    where m.id = target_message
      and is_conversation_member(m.conversation_id)
  )
  on conflict (message_id, user_id)
  do update set
    delivered_at = coalesce(public.message_reads.delivered_at, now()),
    read_at = now();
end;
$$;

grant execute on function public.soft_delete_message(uuid) to authenticated;
grant execute on function public.edit_message(uuid, text) to authenticated;
grant execute on function public.mark_message_read(uuid) to authenticated;
