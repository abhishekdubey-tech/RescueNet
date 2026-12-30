-- RescueNet core schema. Apply in Supabase SQL editor or with `supabase db push`.
create extension if not exists pgcrypto;
create type public.app_role as enum ('citizen','responder','admin');
create type public.request_status as enum ('Pending','Accepted','Responder on the way','Assistance provided','Resolved','Cancelled');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (char_length(full_name) between 1 and 120),
  phone text,
  role public.app_role not null default 'citizen',
  avatar_url text,
  created_at timestamptz not null default now()
);
create table public.responders (
  id uuid primary key references public.profiles(id) on delete cascade,
  skills text[] not null default '{}',
  service_area text,
  available boolean not null default false,
  verified boolean not null default false,
  verification_note text,
  updated_at timestamptz not null default now()
);
create table public.emergency_requests (
  id uuid primary key default gen_random_uuid(),
  citizen_id uuid not null references public.profiles(id),
  category text not null check(category in ('Road accident','Medical emergency','Fire','Personal safety','Other')),
  description text not null check(char_length(description) between 5 and 2000),
  address text,
  contact_phone text,
  location geography(point,4326),
  status public.request_status not null default 'Pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index emergency_requests_status_created_idx on public.emergency_requests(status,created_at desc);
create index emergency_requests_citizen_idx on public.emergency_requests(citizen_id,created_at desc);
create index emergency_requests_location_idx on public.emergency_requests using gist(location);
create table public.response_assignments (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.emergency_requests(id) on delete cascade,
  responder_id uuid not null references public.responders(id),
  accepted_at timestamptz not null default now(),
  ended_at timestamptz
);
create index assignments_responder_idx on public.response_assignments(responder_id,accepted_at desc);
create table public.emergency_status_history (
  id bigint generated always as identity primary key,
  request_id uuid not null references public.emergency_requests(id) on delete cascade,
  status public.request_status not null,
  actor_id uuid references public.profiles(id),
  note text,
  created_at timestamptz not null default now()
);
create index status_history_request_idx on public.emergency_status_history(request_id,created_at);
create table public.emergency_resources (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null,
  address text,
  phone text,
  location geography(point,4326),
  source text not null,
  source_updated_at timestamptz,
  verified boolean not null default false,
  created_at timestamptz not null default now()
);
create index resources_location_idx on public.emergency_resources using gist(location);
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  request_id uuid references public.emergency_requests(id) on delete cascade,
  title text not null,
  body text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id,created_at desc);

create or replace function public.is_admin() returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from profiles where id=auth.uid() and role='admin')
$$;

-- Atomic accept. Unique request_id and row lock guarantee one responder wins.
create or replace function public.accept_emergency_request(p_request_id uuid) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_assignment uuid;
begin
  if not exists(select 1 from responders where id=auth.uid() and verified and available) then
    raise exception 'Verified, available responder required';
  end if;
  perform 1 from emergency_requests where id=p_request_id and status='Pending' for update;
  if not found then raise exception 'Request is no longer pending'; end if;
  insert into response_assignments(request_id,responder_id) values(p_request_id,auth.uid()) returning id into v_assignment;
  update emergency_requests set status='Accepted',updated_at=now() where id=p_request_id;
  insert into emergency_status_history(request_id,status,actor_id) values(p_request_id,'Accepted',auth.uid());
  return v_assignment;
end $$;
revoke all on function public.accept_emergency_request(uuid) from public;
grant execute on function public.accept_emergency_request(uuid) to authenticated;

alter table profiles enable row level security;
alter table responders enable row level security;
alter table emergency_requests enable row level security;
alter table response_assignments enable row level security;
alter table emergency_status_history enable row level security;
alter table emergency_resources enable row level security;
alter table notifications enable row level security;
create policy profile_read_self_admin on profiles for select using(id=auth.uid() or public.is_admin());
create policy profile_update_self on profiles for update using(id=auth.uid()) with check(id=auth.uid());
create policy profile_insert_self on profiles for insert with check(id=auth.uid());
create policy responders_read_self_admin on responders for select using(id=auth.uid() or public.is_admin());
create policy responder_public_directory on responders for select using(verified and available);
create policy responder_update_self on responders for update using(id=auth.uid()) with check(id=auth.uid());
create policy responder_admin_manage on responders for all using(public.is_admin()) with check(public.is_admin());
create policy request_read_citizen_assigned_admin on emergency_requests for select using(citizen_id=auth.uid() or public.is_admin() or exists(select 1 from response_assignments a where a.request_id=id and a.responder_id=auth.uid()));
create policy citizen_create_request on emergency_requests for insert with check(citizen_id=auth.uid());
create policy citizen_cancel_own_request on emergency_requests for update using(citizen_id=auth.uid() and status='Pending') with check(citizen_id=auth.uid());
create policy admin_manage_requests on emergency_requests for all using(public.is_admin()) with check(public.is_admin());
create policy assignment_read_parties_admin on response_assignments for select using(responder_id=auth.uid() or exists(select 1 from emergency_requests e where e.id=request_id and e.citizen_id=auth.uid()) or public.is_admin());
create policy history_read_parties on emergency_status_history for select using(public.is_admin() or exists(select 1 from emergency_requests e where e.id=request_id and (e.citizen_id=auth.uid() or exists(select 1 from response_assignments a where a.request_id=e.id and a.responder_id=auth.uid()))));
create policy resources_read_authenticated on emergency_resources for select to authenticated using(true);
create policy resources_manage_admin on emergency_resources for all using(public.is_admin()) with check(public.is_admin());
create policy notifications_read_own on notifications for select using(user_id=auth.uid());
create policy notifications_update_own on notifications for update using(user_id=auth.uid()) with check(user_id=auth.uid());

-- Keep citizen coordinates private by default: request policies restrict rows; publish only
-- status history/notifications if Realtime is enabled. Never expose a service role key client-side.
