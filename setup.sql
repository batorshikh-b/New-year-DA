-- Digital Apex New Year 2026-2027. Run once in the connected Supabase SQL Editor.
-- Safe to rerun against tables created by this script. No existing records are deleted.
begin;
create sequence if not exists public.da_lucky_seq as integer minvalue 100 maxvalue 999 start 100 no cycle;
create table if not exists public.da_rsvps (
  id bigint generated always as identity primary key,
  edit_token uuid not null unique,
  name text not null check (char_length(name) between 2 and 60),
  phone text not null unique check (phone ~ '^[0-9]{8,15}$'),
  attend boolean not null,
  lucky_no integer unique check (lucky_no between 100 and 999),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (not attend or lucky_no is not null)
);
create table if not exists public.da_wishes (
  id uuid primary key,
  name text not null check (char_length(name) between 1 and 60),
  message text not null check (char_length(message) between 1 and 400),
  photo text check (photo is null or (char_length(photo) <= 120000 and photo ~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$')),
  created_at timestamptz not null default now()
);
alter table public.da_rsvps enable row level security;
alter table public.da_wishes enable row level security;
revoke all on public.da_rsvps, public.da_wishes from public, anon, authenticated;
revoke all on sequence public.da_lucky_seq from public, anon, authenticated;

-- Only a holder of the random browser edit token can retrieve or change an RSVP.
-- Lock serializes ticket assignment and phone uniqueness checks for this small event.
create or replace function public.da_save_rsvp(p_token uuid, p_name text, p_phone text, p_attend boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_phone text := pg_catalog.regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
  v_name text := pg_catalog.btrim(coalesce(p_name,''));
  v_row public.da_rsvps%rowtype;
  v_lucky integer;
begin
  if char_length(v_phone)=11 and left(v_phone,3)='976' then v_phone:=right(v_phone,8); end if;
  if p_token is null or char_length(v_name) not between 2 and 60 or v_phone !~ '^[0-9]{8,15}$' or p_attend is null then
    raise exception 'DA_INVALID_RSVP';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(20261219,1);
  if exists(select 1 from public.da_rsvps where phone=v_phone and edit_token<>p_token) then
    raise exception 'DA_DUPLICATE_PHONE';
  end if;
  select * into v_row from public.da_rsvps where edit_token=p_token;
  v_lucky:=v_row.lucky_no;
  if p_attend and v_lucky is null then
    v_lucky:=pg_catalog.nextval('public.da_lucky_seq'::regclass);
  end if;
  insert into public.da_rsvps(edit_token,name,phone,attend,lucky_no)
  values(p_token,v_name,v_phone,p_attend,v_lucky)
  on conflict(edit_token) do update set name=excluded.name,phone=excluded.phone,
    attend=excluded.attend,lucky_no=excluded.lucky_no,updated_at=now()
  returning * into v_row;
  return pg_catalog.jsonb_build_object('name',v_row.name,'phone',v_row.phone,
    'attend',case when v_row.attend then 'yes' else 'no' end,
    'lucky_no',case when v_row.attend then v_row.lucky_no else null end);
end; $$;
create or replace function public.da_get_rsvp(p_token uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select pg_catalog.jsonb_build_object('name',name,'phone',phone,
    'attend',case when attend then 'yes' else 'no' end,
    'lucky_no',case when attend then lucky_no else null end)
  from public.da_rsvps where edit_token=p_token;
$$;

-- The wish wall is public by design. Only these display fields are returned.
create or replace function public.da_list_wishes()
returns table(id uuid,name text,"text" text,photo text) language sql stable security definer set search_path = '' as $$
  select w.id,w.name,w.message,w.photo from public.da_wishes w order by w.created_at,w.id limit 32;
$$;
create or replace function public.da_add_wish(p_id uuid,p_name text,p_text text,p_photo text)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  if p_id is null or char_length(btrim(coalesce(p_name,''))) not between 1 and 60
    or char_length(btrim(coalesce(p_text,''))) not between 1 and 400
    or (p_photo is not null and (char_length(p_photo)>120000 or p_photo !~ '^data:image/jpeg;base64,[A-Za-z0-9+/]+={0,2}$')) then
    raise exception 'DA_INVALID_WISH';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(20261219,2);
  if exists(select 1 from public.da_wishes where id=p_id) then return p_id; end if;
  if (select count(*) from public.da_wishes)>=32 then raise exception 'DA_TREE_FULL'; end if;
  insert into public.da_wishes(id,name,message,photo) values(p_id,btrim(p_name),btrim(p_text),p_photo);
  return p_id;
end; $$;
revoke all on function public.da_save_rsvp(uuid,text,text,boolean), public.da_get_rsvp(uuid), public.da_list_wishes(), public.da_add_wish(uuid,text,text,text) from public, anon, authenticated;
grant execute on function public.da_save_rsvp(uuid,text,text,boolean), public.da_get_rsvp(uuid), public.da_list_wishes(), public.da_add_wish(uuid,text,text,text) to anon, authenticated;
notify pgrst, 'reload schema';
commit;
