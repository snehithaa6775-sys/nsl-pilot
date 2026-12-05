-- NSL Farmer Testimonials — Supabase setup
-- Paste all of this into Supabase → SQL Editor → New query, then click Run. Safe to run again.
--
-- Who can do what:
--   • MDO phones (not signed in): read the product/jacket settings, log in by Employee ID or mobile,
--     upload their own video files and save a video record. They cannot read, change or delete other videos.
--   • Marketing admins (signed in with the email/password you create in Authentication): everything.
--   Turn OFF "Allow new users to sign up" in Authentication so only the admins you add can sign in.

-- ---------- tables ----------
create table if not exists public.app_settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.mdos (
  mdo_id text primary key,
  name text not null,
  mobile text unique,
  district text,
  state text,
  active boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.videos (
  id text primary key,
  mdo_id text not null references public.mdos (mdo_id),
  mdo_name text, state text, district text,
  crop text, product_id integer, variety text, product_code text,
  language text, orientation text,
  farmer_name text, farmer_village text, farmer_taluka text, farmer_district text, farmer_state text, farmer_phone text,
  has_ticker boolean not null default false,
  duration real, size bigint, mime text,
  path text, thumb_path text, processing text not null default 'done',
  recorded_at timestamptz, uploaded_at timestamptz not null default now(),
  qc_status text not null default 'Pending' check (qc_status in ('Pending', 'Approved', 'Rejected', 'Featured')),
  reject_reason text, reviewed_at timestamptz
);
create index if not exists videos_recorded_idx on public.videos (recorded_at desc);
create index if not exists videos_mdo_idx on public.videos (mdo_id);

alter table public.app_settings enable row level security;
alter table public.mdos enable row level security;
alter table public.videos enable row level security;

-- Data API access (needed when "Grant API access to new tables automatically" was left off)
grant usage on schema public to anon, authenticated;
grant select on public.app_settings to anon;
grant select, insert, update, delete on public.app_settings, public.mdos, public.videos to authenticated;

-- ---------- table rules ----------
drop policy if exists "settings readable by everyone" on public.app_settings;
create policy "settings readable by everyone" on public.app_settings for select to anon, authenticated using (true);
drop policy if exists "settings managed by admins" on public.app_settings;
create policy "settings managed by admins" on public.app_settings for all to authenticated using (true) with check (true);

drop policy if exists "mdos managed by admins" on public.mdos;
create policy "mdos managed by admins" on public.mdos for all to authenticated using (true) with check (true);

drop policy if exists "videos managed by admins" on public.videos;
create policy "videos managed by admins" on public.videos for all to authenticated using (true) with check (true);

-- ---------- MDO login and video submit (run with owner rights, checks the MDO is active) ----------
create or replace function public.mdo_login(p_id text)
returns json
language sql
security definer
set search_path = public
as $$
  select json_build_object('mdo_id', m.mdo_id, 'name', m.name, 'district', m.district, 'state', m.state, 'mobile', m.mobile)
  from public.mdos m
  where m.active
    and (
      upper(m.mdo_id) = upper(trim(p_id))
      or (length(regexp_replace(p_id, '[^0-9]', '', 'g')) >= 10
          and m.mobile = right(regexp_replace(p_id, '[^0-9]', '', 'g'), 10))
    )
  limit 1;
$$;

create or replace function public.submit_video(p_mdo text, p jsonb)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  m public.mdos%rowtype;
begin
  select * into m from public.mdos where mdo_id = p_mdo and active;
  if not found then
    raise exception 'MDO % is not active', p_mdo;
  end if;
  if coalesce(p->>'id', '') !~ '^[A-Za-z0-9-]{8,64}$' then
    raise exception 'bad video id';
  end if;
  insert into public.videos (
    id, mdo_id, mdo_name, state, district, crop, product_id, variety, product_code, language, orientation,
    farmer_name, farmer_village, farmer_taluka, farmer_district, farmer_state, farmer_phone,
    has_ticker, duration, size, mime, path, thumb_path, recorded_at)
  values (
    p->>'id', m.mdo_id, m.name, coalesce(nullif(p->>'state', ''), m.state), m.district,
    p->>'crop', nullif(p->>'product_id', '')::integer, p->>'variety', p->>'product_code', p->>'language', p->>'orientation',
    p->>'farmer_name', p->>'farmer_village', p->>'farmer_taluka', p->>'farmer_district', p->>'farmer_state', p->>'farmer_phone',
    coalesce((p->>'has_ticker')::boolean, false), nullif(p->>'duration', '')::real, nullif(p->>'size', '')::bigint, p->>'mime',
    p->>'path', p->>'thumb_path', coalesce(nullif(p->>'recorded_at', '')::timestamptz, now()))
  on conflict (id) do nothing;   -- the offline queue may send the same video twice
  return json_build_object('ok', true);
end;
$$;

revoke all on function public.mdo_login(text) from public;
revoke all on function public.submit_video(text, jsonb) from public;
grant execute on function public.mdo_login(text) to anon, authenticated;
grant execute on function public.submit_video(text, jsonb) to anon, authenticated;

-- ---------- file storage ----------
-- brand: jackets, packshots, outros, logo (public, so every phone can load them)
-- videos: testimonial videos and thumbnails (private; admins get short-lived links)
insert into storage.buckets (id, name, public, file_size_limit)
values ('brand', 'brand', true, 20971520)
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit;

insert into storage.buckets (id, name, public, file_size_limit)
values ('videos', 'videos', false, 52428800)
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit;

drop policy if exists "brand files: admins upload" on storage.objects;
create policy "brand files: admins upload" on storage.objects for insert to authenticated with check (bucket_id = 'brand');
drop policy if exists "brand files: admins change" on storage.objects;
create policy "brand files: admins change" on storage.objects for update to authenticated using (bucket_id = 'brand');
drop policy if exists "files: admins read" on storage.objects;
create policy "files: admins read" on storage.objects for select to authenticated using (bucket_id in ('brand', 'videos'));
drop policy if exists "files: admins delete" on storage.objects;
create policy "files: admins delete" on storage.objects for delete to authenticated using (bucket_id in ('brand', 'videos'));
drop policy if exists "videos: phones upload" on storage.objects;
create policy "videos: phones upload" on storage.objects for insert to anon, authenticated with check (bucket_id = 'videos');

-- ---------- sample MDOs for testing (switch them off in the dashboard before the pilot) ----------
insert into public.mdos (mdo_id, name, mobile, district, state) values
  ('MDO1001', 'Ravi Kumar', '9876500001', 'Guntur', 'Andhra Pradesh'),
  ('MDO1002', 'Suresh Patil', '9876500002', 'Jalgaon', 'Maharashtra'),
  ('MDO1003', 'Anil Yadav', '9876500003', 'Bahraich', 'Uttar Pradesh')
on conflict (mdo_id) do nothing;

select 'NSL setup complete' as result;
