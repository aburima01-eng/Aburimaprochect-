create extension if not exists pgcrypto;

create type public.app_role as enum ('administrator', 'normal_user');
create type public.message_kind as enum (
  'text',
  'image',
  'video',
  'audio',
  'sticker',
  'gif'
);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique,
  display_name text not null,
  bio text not null default '',
  avatar_url text,
  role public.app_role not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint fixed_usernames check (username in ('aburima', 'aam'))
);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'private',
  created_at timestamptz not null default now(),
  constraint single_conversation check (kind = 'private')
);

create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  pinned boolean not null default false,
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete restrict,
  sender_id uuid not null references public.profiles(id) on delete restrict,
  kind public.message_kind not null default 'text',
  body text,
  reply_to uuid references public.messages(id) on delete set null,
  edited_at timestamptz,
  deleted_at timestamptz,
  deleted_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.message_attachments (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages(id) on delete cascade,
  storage_bucket text not null default 'aa-shat-media',
  storage_path text not null,
  original_path text,
  mime_type text,
  byte_size bigint,
  width integer,
  height integer,
  duration_ms integer,
  created_at timestamptz not null default now()
);

create table public.message_reactions (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  emoji text not null,
  created_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create table public.message_reads (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  delivered_at timestamptz,
  read_at timestamptz,
  primary key (message_id, user_id)
);

create table public.pinned_messages (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  message_id uuid not null references public.messages(id) on delete cascade,
  pinned_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (conversation_id, message_id)
);

create table public.starred_messages (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

create table public.user_nicknames (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  target_id uuid not null references public.profiles(id) on delete cascade,
  nickname text not null,
  updated_at timestamptz not null default now(),
  primary key (owner_id, target_id),
  constraint different_nickname_targets check (owner_id <> target_id)
);

create table public.user_settings (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  font_scale numeric not null default 1,
  background_key text not null default 'default',
  notifications_enabled boolean not null default true,
  hide_lock_screen_content boolean not null default true,
  app_lock_enabled boolean not null default false,
  app_lock_timeout_minutes integer not null default 5,
  updated_at timestamptz not null default now()
);

create table public.user_theme_settings (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  theme_key text not null default 'green',
  custom_primary text,
  is_dark boolean not null default false,
  updated_at timestamptz not null default now()
);

create table public.user_presence (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  is_online boolean not null default false,
  last_seen_at timestamptz,
  typing_in uuid references public.conversations(id),
  recording_in uuid references public.conversations(id),
  updated_at timestamptz not null default now()
);

create table public.call_history (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  caller_id uuid not null references public.profiles(id) on delete restrict,
  callee_id uuid not null references public.profiles(id) on delete restrict,
  call_type text not null check (call_type in ('audio', 'video')),
  status text not null check (status in ('completed', 'missed', 'declined', 'failed')),
  started_at timestamptz,
  ended_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.backup_metadata (
  id uuid primary key default gen_random_uuid(),
  backup_type text not null,
  storage_path text,
  status text not null default 'pending',
  byte_size bigint,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

create index messages_conversation_created_idx
  on public.messages(conversation_id, created_at desc);
create index messages_deleted_idx
  on public.messages(deleted_at) where deleted_at is not null;
create index attachments_message_idx
  on public.message_attachments(message_id);
create index call_history_created_idx
  on public.call_history(created_at desc);

insert into public.conversations(id, kind)
values ('00000000-0000-4000-8000-000000000001', 'private')
on conflict (id) do nothing;

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
declare
  fixed_username text;
begin
  fixed_username := split_part(coalesce(new.email, ''), '@', 1);
  if fixed_username not in ('aburima', 'aam') then
    raise exception 'Only fixed application accounts are permitted';
  end if;
  insert into public.profiles(
    id, username, display_name, role
  ) values (
    new.id,
    fixed_username,
    fixed_username,
    case when fixed_username = 'aburima'
      then 'administrator'::public.app_role
      else 'normal_user'::public.app_role
    end
  ) on conflict (id) do update set
    username = excluded.username,
    role = excluded.role;

  insert into public.conversation_members(conversation_id, user_id)
  values ('00000000-0000-4000-8000-000000000001', new.id)
  on conflict do nothing;

  insert into public.user_settings(user_id) values (new.id) on conflict do nothing;
  insert into public.user_theme_settings(user_id) values (new.id) on conflict do nothing;
  insert into public.user_presence(user_id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_auth_user();

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer set search_path = public
as $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid() and role = 'administrator'
  );
$$;

create or replace function public.is_conversation_member(target_conversation uuid)
returns boolean
language sql
stable
security definer set search_path = public
as $$
  select exists (
    select 1
    from public.conversation_members
    where conversation_id = target_conversation and user_id = auth.uid()
  );
$$;

alter table public.profiles enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.message_attachments enable row level security;
alter table public.message_reactions enable row level security;
alter table public.message_reads enable row level security;
alter table public.pinned_messages enable row level security;
alter table public.starred_messages enable row level security;
alter table public.user_nicknames enable row level security;
alter table public.user_settings enable row level security;
alter table public.user_theme_settings enable row level security;
alter table public.user_presence enable row level security;
alter table public.call_history enable row level security;
alter table public.backup_metadata enable row level security;

create policy "profiles_read" on public.profiles
  for select to authenticated using (true);
create policy "profiles_update_own" on public.profiles
  for update to authenticated using (id = auth.uid())
  with check (id = auth.uid());

create policy "conversation_read" on public.conversations
  for select to authenticated using (public.is_conversation_member(id));

create policy "conversation_members_read" on public.conversation_members
  for select to authenticated using (public.is_conversation_member(conversation_id));
create policy "conversation_members_update_own" on public.conversation_members
  for update to authenticated using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "messages_read_member" on public.messages
  for select to authenticated using (public.is_conversation_member(conversation_id));
create policy "messages_insert_member" on public.messages
  for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.is_conversation_member(conversation_id)
  );
create policy "messages_update_sender" on public.messages
  for update to authenticated using (sender_id = auth.uid())
  with check (sender_id = auth.uid());

create policy "attachments_member" on public.message_attachments
  for all to authenticated using (
    exists (
      select 1
      from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  ) with check (
    exists (
      select 1
      from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  );

create policy "reactions_member" on public.message_reactions
  for all to authenticated using (
    exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  ) with check (user_id = auth.uid());

create policy "reads_member" on public.message_reads
  for all to authenticated using (
    exists (
      select 1 from public.messages m
      where m.id = message_id
        and public.is_conversation_member(m.conversation_id)
    )
  ) with check (user_id = auth.uid());

create policy "pinned_member" on public.pinned_messages
  for all to authenticated using (public.is_conversation_member(conversation_id))
  with check (pinned_by = auth.uid());

create policy "starred_own" on public.starred_messages
  for all to authenticated using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "nicknames_own" on public.user_nicknames
  for all to authenticated using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

create policy "settings_own" on public.user_settings
  for all to authenticated using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "theme_own" on public.user_theme_settings
  for all to authenticated using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "presence_member" on public.user_presence
  for all to authenticated using (true)
  with check (user_id = auth.uid());

create policy "calls_member" on public.call_history
  for all to authenticated using (
    public.is_conversation_member(conversation_id)
  ) with check (
    caller_id = auth.uid()
    and public.is_conversation_member(conversation_id)
  );

create policy "backups_admin" on public.backup_metadata
  for all to authenticated using (public.is_admin())
  with check (public.is_admin());

insert into storage.buckets(id, name, public)
values ('aa-shat-media', 'aa-shat-media', false)
on conflict (id) do update set public = false;

create policy "media_read_member"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'aa-shat-media'
    and public.is_conversation_member(
      '00000000-0000-4000-8000-000000000001'
    )
  );

create policy "media_insert_member"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'aa-shat-media'
    and (storage.foldername(name))[1] = (
      select username from public.profiles where id = auth.uid()
    )
  );

alter table public.messages replica identity full;
alter table public.message_reactions replica identity full;
alter table public.message_reads replica identity full;
alter table public.user_presence replica identity full;
alter publication supabase_realtime add table
  public.messages,
  public.message_reactions,
  public.message_reads,
  public.user_presence,
  public.conversation_members;
