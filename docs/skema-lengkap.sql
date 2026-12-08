-- =====================================================================
-- Dompet Kita 3.0.1 · SKEMA LENGKAP SUPABASE
--
-- Gabungan SQL 1 sampai 9 sesuai urutan aslinya, untuk menyiapkan project
-- Supabase BARU dalam sekali jalan: SQL Editor → New query → tempel semua → Run.
--
-- Sebelum menjalankan:
--   1. Buat Edge Function "kirim-notif" dulu (lihat PANDUAN-SUPABASE.md, langkah 5).
--   2. Kalau project-nya baru, ganti semua "xieegzgahzbuavgkpnkl" dengan ref project baru
--      dan "sb_publishable_..." dengan publishable key project baru (bagian 4, 5, 7).
--
-- Aman dijalankan ulang: tabel memakai "if not exists", fungsi "create or replace",
-- policy dihapus dulu sebelum dibuat ulang. Fungsi versi lama yang diganti di bagian
-- berikutnya sengaja dihapus (drop function) supaya hasil akhirnya sama dengan project sekarang.
--
-- File ini hanya berisi alamat project dan publishable key (aman untuk publik).
-- Tidak ada password, service_role key, atau rahasia lain.
-- =====================================================================


-- #####################################################################
-- BAGIAN 1 · Fondasi: rumah, anggota, brankas, kode QR
-- (asal: dompet-kita-supabase.sql)
-- #####################################################################

-- =====================================================================
-- Dompet Kita · brankas sinkron terenkripsi (Supabase)
-- Jalankan SEKALI di Supabase: SQL Editor → New query → tempel → Run.
-- Server hanya menyimpan data yang SUDAH dienkripsi dengan PIN di perangkat.
-- =====================================================================

-- 1. Tabel ------------------------------------------------------------
-- "rumah" = satu Dompet Kita (kamu + pasangan + semua perangkat kalian)
create table if not exists public.rumah (
  id      uuid primary key default gen_random_uuid(),
  dibuat  timestamptz not null default now()
);

-- akun login (Google atau perangkat hasil scan QR) yang boleh membuka rumah
create table if not exists public.anggota (
  rumah_id uuid not null references public.rumah(id) on delete cascade,
  user_id  uuid not null references auth.users(id) on delete cascade,
  label    text,
  dibuat   timestamptz not null default now(),
  primary key (rumah_id, user_id)
);

-- isi brankas terenkripsi: meta, data pribadi tiap orang, data bersama
create table if not exists public.brankas (
  rumah_id    uuid not null references public.rumah(id) on delete cascade,
  kunci       text not null,
  isi         jsonb not null,
  versi       bigint not null default 1,
  diubah      timestamptz not null default now(),
  diubah_oleh uuid references auth.users(id) on delete set null,
  primary key (rumah_id, kunci)
);

-- kode sekali pakai untuk scan QR (Zee), berlaku 5 menit
create table if not exists public.kode_pasang (
  kode         text primary key,
  rumah_id     uuid not null references public.rumah(id) on delete cascade,
  dibuat_oleh  uuid not null references auth.users(id) on delete cascade,
  kedaluwarsa  timestamptz not null,
  dipakai_oleh uuid
);

-- 2. Kunci semua tabel (Row Level Security) ----------------------------
alter table public.rumah       enable row level security;
alter table public.anggota     enable row level security;
alter table public.brankas     enable row level security;
alter table public.kode_pasang enable row level security;
revoke all on public.rumah, public.anggota, public.brankas, public.kode_pasang from anon;

-- apakah akun yang sedang masuk adalah anggota rumah ini?
create or replace function public.anggota_dari(p_rumah uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.anggota where rumah_id = p_rumah and user_id = auth.uid());
$$;

drop policy if exists "anggota lihat rumah" on public.rumah;
create policy "anggota lihat rumah" on public.rumah
  for select to authenticated using (public.anggota_dari(id));

drop policy if exists "anggota lihat anggota" on public.anggota;
create policy "anggota lihat anggota" on public.anggota
  for select to authenticated using (public.anggota_dari(rumah_id));

drop policy if exists "anggota hapus perangkat" on public.anggota;
create policy "anggota hapus perangkat" on public.anggota
  for delete to authenticated using (public.anggota_dari(rumah_id));

drop policy if exists "anggota baca brankas" on public.brankas;
create policy "anggota baca brankas" on public.brankas
  for select to authenticated using (public.anggota_dari(rumah_id));

drop policy if exists "anggota hapus brankas" on public.brankas;
create policy "anggota hapus brankas" on public.brankas
  for delete to authenticated using (public.anggota_dari(rumah_id));
-- menulis brankas & kode QR hanya lewat fungsi di bawah (tidak ada policy insert/update)

-- 3. Fungsi ------------------------------------------------------------
-- buat rumah baru (hanya akun Google, bukan perangkat QR)
create or replace function public.buat_rumah(p_label text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare r uuid;
begin
  if auth.uid() is null then raise exception 'Belum masuk'; end if;
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    raise exception 'Masuk dengan Google dulu untuk membuat Dompet Kita baru';
  end if;
  select rumah_id into r from public.anggota where user_id = auth.uid() limit 1;
  if r is not null then return r; end if;
  insert into public.rumah default values returning id into r;
  insert into public.anggota (rumah_id, user_id, label) values (r, auth.uid(), p_label);
  return r;
end $$;

-- simpan isi brankas dengan cek versi (mencegah saling timpa antarperangkat)
-- hasil > 0 = versi baru; hasil <= 0 = bentrok (minus versi terbaru di server)
create or replace function public.simpan_brankas(p_rumah uuid, p_kunci text, p_isi jsonb, p_versi_lama bigint)
returns bigint language plpgsql security definer set search_path = public as $$
declare v bigint;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  if p_versi_lama = 0 then
    insert into public.brankas (rumah_id, kunci, isi, versi, diubah, diubah_oleh)
    values (p_rumah, p_kunci, p_isi, 1, now(), auth.uid())
    on conflict (rumah_id, kunci) do nothing
    returning versi into v;
  else
    update public.brankas
       set isi = p_isi, versi = versi + 1, diubah = now(), diubah_oleh = auth.uid()
     where rumah_id = p_rumah and kunci = p_kunci and versi = p_versi_lama
    returning versi into v;
  end if;
  if v is null then
    select versi into v from public.brankas where rumah_id = p_rumah and kunci = p_kunci;
    return -coalesce(v, 0);
  end if;
  return v;
end $$;

-- buat kode QR sekali pakai (5 menit)
create or replace function public.buat_kode_pasang(p_rumah uuid)
returns text language plpgsql security definer set search_path = public as $$
declare k text;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  delete from public.kode_pasang where kedaluwarsa < now() - interval '1 day';
  k := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  insert into public.kode_pasang (kode, rumah_id, dibuat_oleh, kedaluwarsa)
  values (k, p_rumah, auth.uid(), now() + interval '5 minutes');
  return k;
end $$;

-- pakai kode QR: perangkat baru (atau akun Google pasangan) bergabung ke rumah
create or replace function public.pakai_kode_pasang(p_kode text, p_label text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare r uuid;
begin
  if auth.uid() is null then raise exception 'Belum masuk'; end if;
  update public.kode_pasang set dipakai_oleh = auth.uid()
   where kode = p_kode and dipakai_oleh is null and kedaluwarsa > now()
  returning rumah_id into r;
  if r is null then raise exception 'Kode QR tidak berlaku atau sudah kedaluwarsa'; end if;
  insert into public.anggota (rumah_id, user_id, label) values (r, auth.uid(), p_label)
  on conflict do nothing;
  return r;
end $$;

-- 4. Hak akses fungsi: hanya untuk yang sudah masuk --------------------
revoke all on function public.anggota_dari(uuid)                          from public, anon;
revoke all on function public.buat_rumah(text)                            from public, anon;
revoke all on function public.simpan_brankas(uuid, text, jsonb, bigint)   from public, anon;
revoke all on function public.buat_kode_pasang(uuid)                      from public, anon;
revoke all on function public.pakai_kode_pasang(text, text)               from public, anon;
grant execute on function public.anggota_dari(uuid)                        to authenticated;
grant execute on function public.buat_rumah(text)                          to authenticated;
grant execute on function public.simpan_brankas(uuid, text, jsonb, bigint) to authenticated;
grant execute on function public.buat_kode_pasang(uuid)                    to authenticated;
grant execute on function public.pakai_kode_pasang(text, text)             to authenticated;

-- Selesai. Kalau muncul "Success. No rows returned", berarti berhasil.


-- #####################################################################
-- BAGIAN 2 · Daftar perangkat
-- (asal: dompet-kita-supabase-2.sql)
-- #####################################################################

-- =====================================================================
-- Dompet Kita · tambahan 2: daftar perangkat per perangkat
-- Jalankan SEKALI di Supabase: SQL Editor → New query → tempel → Run.
-- (SQL pertama tetap dipakai; ini hanya tambahan.)
-- =====================================================================

create table if not exists public.perangkat (
  rumah_id     uuid not null references public.rumah(id) on delete cascade,
  perangkat_id text not null,
  user_id      uuid not null references auth.users(id) on delete cascade,
  label        text,
  akun         text,
  lewat_qr     boolean not null default false,
  dibuat       timestamptz not null default now(),
  terakhir     timestamptz not null default now(),
  dicabut      boolean not null default false,
  primary key (rumah_id, perangkat_id)
);
alter table public.perangkat enable row level security;
revoke all on public.perangkat from anon;

drop policy if exists "anggota lihat perangkat" on public.perangkat;
create policy "anggota lihat perangkat" on public.perangkat
  for select to authenticated using (public.anggota_dari(rumah_id));

-- perangkat melapor "masih aktif"; hasil true = perangkat ini sudah dikeluarkan
create or replace function public.lapor_perangkat(p_rumah uuid, p_perangkat text, p_label text)
returns boolean language plpgsql security definer set search_path = public as $$
declare d boolean;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  select dicabut into d from public.perangkat where rumah_id = p_rumah and perangkat_id = p_perangkat;
  if d then return true; end if;
  insert into public.perangkat (rumah_id, perangkat_id, user_id, label, akun, lewat_qr)
  values (p_rumah, p_perangkat, auth.uid(), p_label, coalesce(auth.jwt() ->> 'email', ''),
          coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false))
  on conflict (rumah_id, perangkat_id) do update
    set terakhir = now(), label = excluded.label, user_id = excluded.user_id, akun = excluded.akun, lewat_qr = excluded.lewat_qr;
  return false;
end $$;

-- keluarkan satu perangkat; perangkat hasil scan QR langsung kehilangan akses
create or replace function public.cabut_perangkat(p_rumah uuid, p_perangkat text)
returns void language plpgsql security definer set search_path = public as $$
declare u uuid; q boolean;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  update public.perangkat set dicabut = true
   where rumah_id = p_rumah and perangkat_id = p_perangkat
  returning user_id, lewat_qr into u, q;
  if q and u <> auth.uid() then
    delete from public.anggota where rumah_id = p_rumah and user_id = u;
  end if;
end $$;

-- hapus catatan perangkat yang sudah dikeluarkan dari daftar
create or replace function public.hapus_catatan_perangkat(p_rumah uuid, p_perangkat text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  delete from public.perangkat where rumah_id = p_rumah and perangkat_id = p_perangkat and dicabut;
end $$;

revoke all on function public.lapor_perangkat(uuid, text, text)       from public, anon;
revoke all on function public.cabut_perangkat(uuid, text)             from public, anon;
revoke all on function public.hapus_catatan_perangkat(uuid, text)     from public, anon;
grant execute on function public.lapor_perangkat(uuid, text, text)    to authenticated;
grant execute on function public.cabut_perangkat(uuid, text)          to authenticated;
grant execute on function public.hapus_catatan_perangkat(uuid, text)  to authenticated;

-- Selesai. Kalau muncul "Success. No rows returned", berarti berhasil.


-- #####################################################################
-- BAGIAN 3 · Lokasi perangkat (1.4.1)
-- (asal: dompet-kita-supabase-3.sql)
-- #####################################################################

-- =====================================================================
-- Dompet Kita · tambahan 3 (versi 1.4.1): lokasi perangkat
-- Jalankan SEKALI di Supabase: SQL Editor → New query → tempel → Run.
-- (SQL pertama dan kedua tetap dipakai; ini hanya tambahan.)
-- =====================================================================

-- kota & provinsi perangkat (bukan titik koordinat), contoh: "ID|Jombang, Jawa Timur"
alter table public.perangkat add column if not exists lokasi text;

-- versi lama fungsi lapor (3 parameter) diganti versi baru yang ikut mengirim lokasi
drop function if exists public.lapor_perangkat(uuid, text, text);

create or replace function public.lapor_perangkat(p_rumah uuid, p_perangkat text, p_label text, p_lokasi text default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare d boolean;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  select dicabut into d from public.perangkat where rumah_id = p_rumah and perangkat_id = p_perangkat;
  if d then return true; end if;
  insert into public.perangkat (rumah_id, perangkat_id, user_id, label, akun, lewat_qr, lokasi)
  values (p_rumah, p_perangkat, auth.uid(), p_label, coalesce(auth.jwt() ->> 'email', ''),
          coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false), nullif(left(coalesce(p_lokasi, ''), 120), ''))
  on conflict (rumah_id, perangkat_id) do update
    set terakhir = now(), label = excluded.label, user_id = excluded.user_id, akun = excluded.akun,
        lewat_qr = excluded.lewat_qr, lokasi = excluded.lokasi;
  return false;
end $$;

revoke all on function public.lapor_perangkat(uuid, text, text, text) from public, anon;
grant execute on function public.lapor_perangkat(uuid, text, text, text) to authenticated;

-- Selesai. Kalau muncul "Success. No rows returned", berarti berhasil.


-- #####################################################################
-- BAGIAN 4 · Notifikasi saat aplikasi tertutup (1.4.3)
-- (asal: dompet-kita-supabase-4.sql)
-- #####################################################################

-- =====================================================================
-- Dompet Kita · tambahan 4 (versi 1.4.3): notifikasi tagihan saat aplikasi tertutup
-- PENTING: buat Edge Function "kirim-notif" dulu (lihat panduan), baru jalankan SQL ini.
-- Jalankan SEKALI di Supabase: SQL Editor → New query → tempel → Run.
-- Server hanya menyimpan waktu kirim dan teks umum seperti "Ada 2 tagihan besok".
-- Nama tagihan dan nominal tidak pernah dikirim ke sini.
-- =====================================================================

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- 1. Kunci server (kunci VAPID dibuat otomatis oleh Edge Function, rahasia cron dibuat di sini)
create table if not exists public.notif_kunci (
  id           int primary key default 1 check (id = 1),
  vapid_publik text,
  vapid_privat jsonb,
  rahasia_cron text not null default (replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
);
insert into public.notif_kunci (id) values (1) on conflict (id) do nothing;

-- 2. Langganan notifikasi per perangkat dan profil, beserta jadwal kirimnya
create table if not exists public.notif_langganan (
  id           uuid primary key default gen_random_uuid(),
  rumah_id     uuid not null references public.rumah(id) on delete cascade,
  user_id      uuid not null,
  perangkat_id text not null,
  profil       text not null,
  endpoint     text not null,
  p256dh       text not null,
  auth         text not null,
  diperbarui   timestamptz not null default now(),
  unique (rumah_id, perangkat_id, profil)
);
create table if not exists public.notif_jadwal (
  id           bigserial primary key,
  langganan_id uuid not null references public.notif_langganan(id) on delete cascade,
  kirim_pada   timestamptz not null,
  judul        text not null,
  isi          text not null,
  tag          text,
  terkirim     timestamptz
);
create index if not exists notif_jadwal_antre on public.notif_jadwal (kirim_pada) where terkirim is null;

alter table public.notif_kunci     enable row level security;
alter table public.notif_langganan enable row level security;
alter table public.notif_jadwal    enable row level security;
revoke all on public.notif_kunci, public.notif_langganan, public.notif_jadwal from anon, authenticated;

-- 3. Fungsi untuk aplikasi (pengguna yang sudah masuk)
create or replace function public.notif_vapid()
returns text language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Belum masuk'; end if;
  return (select vapid_publik from notif_kunci where id = 1);
end $$;

create or replace function public.notif_simpan(p_rumah uuid, p_perangkat text, p_profil text,
  p_endpoint text, p_p256dh text, p_auth text, p_jadwal jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare l uuid; n int;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  if p_endpoint !~ '^https://' or length(p_endpoint) > 1000 or length(p_p256dh) > 200 or length(p_auth) > 100 then raise exception 'Data langganan tidak valid'; end if;
  if jsonb_typeof(p_jadwal) <> 'array' or jsonb_array_length(p_jadwal) > 200 then raise exception 'Jadwal tidak valid'; end if;
  insert into notif_langganan (rumah_id, user_id, perangkat_id, profil, endpoint, p256dh, auth)
  values (p_rumah, auth.uid(), left(p_perangkat, 80), left(p_profil, 80), p_endpoint, p_p256dh, p_auth)
  on conflict (rumah_id, perangkat_id, profil) do update
    set endpoint = excluded.endpoint, p256dh = excluded.p256dh, auth = excluded.auth, user_id = excluded.user_id, diperbarui = now()
  returning id into l;
  delete from notif_jadwal where langganan_id = l and terkirim is null;
  insert into notif_jadwal (langganan_id, kirim_pada, judul, isi, tag)
  select l, (x ->> 'waktu')::timestamptz, left(x ->> 'judul', 80), left(x ->> 'isi', 240), left(coalesce(x ->> 'tag', 'dompet-kita'), 40)
    from jsonb_array_elements(p_jadwal) x
   where (x ->> 'waktu')::timestamptz > now() - interval '10 minutes'
     and (x ->> 'waktu')::timestamptz < now() + interval '120 days';
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.notif_hapus(p_rumah uuid, p_perangkat text, p_profil text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  delete from notif_langganan where rumah_id = p_rumah and perangkat_id = p_perangkat and profil = p_profil;
end $$;

-- 4. Fungsi untuk Edge Function (hanya bisa dipakai dengan rahasia cron)
create or replace function public.notif_ambil(p_rahasia text, p_hanya_kunci boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare k notif_kunci; v jsonb; hasil jsonb := '[]'::jsonb;
begin
  select * into k from notif_kunci where id = 1;
  if k.rahasia_cron is null or p_rahasia is distinct from k.rahasia_cron then raise exception 'Tidak diizinkan'; end if;
  v := case when k.vapid_publik is null then null else jsonb_build_object('publik', k.vapid_publik, 'privat', k.vapid_privat) end;
  if p_hanya_kunci then return jsonb_build_object('vapid', v); end if;
  with ambil as (
    update notif_jadwal j set terkirim = now()
     where j.id in (select id from notif_jadwal where terkirim is null and kirim_pada <= now() order by kirim_pada limit 300 for update skip locked)
    returning j.*
  )
  select coalesce(jsonb_agg(jsonb_build_object('langganan_id', l.id, 'endpoint', l.endpoint, 'p256dh', l.p256dh, 'auth', l.auth,
           'judul', a.judul, 'isi', a.isi, 'tag', a.tag)), '[]'::jsonb)
    into hasil
    from ambil a join notif_langganan l on l.id = a.langganan_id
   where a.kirim_pada > now() - interval '1 day';
  delete from notif_jadwal where terkirim < now() - interval '7 days';
  return jsonb_build_object('vapid', v, 'kirim', hasil);
end $$;

create or replace function public.notif_simpan_vapid(p_rahasia text, p_publik text, p_privat jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_rahasia is distinct from (select rahasia_cron from notif_kunci where id = 1) then raise exception 'Tidak diizinkan'; end if;
  update notif_kunci set vapid_publik = p_publik, vapid_privat = p_privat where id = 1 and vapid_publik is null;
end $$;

create or replace function public.notif_hapus_langganan(p_rahasia text, p_ids uuid[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_rahasia is distinct from (select rahasia_cron from notif_kunci where id = 1) then raise exception 'Tidak diizinkan'; end if;
  delete from notif_langganan where id = any(p_ids);
end $$;

revoke all on function public.notif_vapid()                                              from public, anon;
revoke all on function public.notif_simpan(uuid, text, text, text, text, text, jsonb)   from public, anon;
revoke all on function public.notif_hapus(uuid, text, text)                              from public, anon;
grant execute on function public.notif_vapid()                                            to authenticated;
grant execute on function public.notif_simpan(uuid, text, text, text, text, text, jsonb) to authenticated;
grant execute on function public.notif_hapus(uuid, text, text)                            to authenticated;
revoke all on function public.notif_ambil(text, boolean)                 from public;
revoke all on function public.notif_simpan_vapid(text, text, jsonb)      from public;
revoke all on function public.notif_hapus_langganan(text, uuid[])        from public;
grant execute on function public.notif_ambil(text, boolean)              to anon, authenticated;
grant execute on function public.notif_simpan_vapid(text, text, jsonb)   to anon, authenticated;
grant execute on function public.notif_hapus_langganan(text, uuid[])     to anon, authenticated;

-- 5. Jadwal: setiap 5 menit, database memanggil Edge Function kirim-notif
do $$ begin
  if exists (select 1 from cron.job where jobname = 'dompet-kita-notif') then perform cron.unschedule('dompet-kita-notif'); end if;
end $$;
select cron.schedule('dompet-kita-notif', '*/5 * * * *', $cron$
  select net.http_post(
    url := 'https://xieegzgahzbuavgkpnkl.supabase.co/functions/v1/kirim-notif',
    headers := jsonb_build_object('Content-Type', 'application/json',
                                  'apikey', 'sb_publishable_5q1UjEyBYoNutSKTbN11Qg_g74L8xJ8',
                                  'x-rahasia-cron', (select rahasia_cron from public.notif_kunci where id = 1)),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000);
$cron$);

-- 6. Panggil sekali sekarang supaya kunci notifikasi langsung dibuat
select net.http_post(
  url := 'https://xieegzgahzbuavgkpnkl.supabase.co/functions/v1/kirim-notif',
  headers := jsonb_build_object('Content-Type', 'application/json',
                                'apikey', 'sb_publishable_5q1UjEyBYoNutSKTbN11Qg_g74L8xJ8',
                                'x-rahasia-cron', (select rahasia_cron from public.notif_kunci where id = 1)),
  body := '{}'::jsonb,
  timeout_milliseconds := 30000);

-- Selesai. Kalau di bawah muncul satu angka (nomor permintaan), berarti berhasil.


-- #####################################################################
-- BAGIAN 5 · Obrolan (1.5.0)
-- (asal: dompet-kita-supabase-5.sql)
-- #####################################################################

-- =====================================================================
-- Dompet Kita · tambahan 5 (versi 1.5.0): Obrolan dengan pasangan (Boo)
-- Jalankan SEKALI di Supabase: SQL Editor → New query → tempel → Run.
-- Isi pesan dikunci dengan kunci area Bersama sebelum dikirim, jadi server
-- hanya menyimpan teks acak yang tidak bisa dibaca siapa pun.
-- =====================================================================

-- 1. Pesan (terenkripsi) dan penanda "sudah dibaca"
create table if not exists public.obrolan (
  id       uuid primary key,
  rumah_id uuid not null references public.rumah(id) on delete cascade,
  dari     text not null,
  isi      jsonb not null,
  dibuat   timestamptz not null default now(),
  diubah   timestamptz not null default now(),
  dihapus  boolean not null default false,
  constraint obrolan_ukuran check (pg_column_size(isi) < 32000)
);
create index if not exists obrolan_rumah_diubah on public.obrolan (rumah_id, diubah);

create table if not exists public.obrolan_baca (
  rumah_id uuid not null references public.rumah(id) on delete cascade,
  profil   text not null,
  sampai   timestamptz not null,
  primary key (rumah_id, profil)
);

-- waktu dibuat dan diubah selalu dari jam server
create or replace function public.obrolan_waktu()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then new.dibuat := now(); end if;
  new.diubah := now();
  return new;
end $$;
drop trigger if exists obrolan_waktu on public.obrolan;
create trigger obrolan_waktu before insert or update on public.obrolan
  for each row execute function public.obrolan_waktu();

-- 2. Hak akses: hanya anggota Dompet Kita yang sama
alter table public.obrolan      enable row level security;
alter table public.obrolan_baca enable row level security;
revoke all on public.obrolan, public.obrolan_baca from anon;
grant select, insert, update on public.obrolan      to authenticated;
grant select, insert, update on public.obrolan_baca to authenticated;

drop policy if exists "anggota baca obrolan"   on public.obrolan;
drop policy if exists "anggota kirim obrolan"  on public.obrolan;
drop policy if exists "anggota ubah obrolan"   on public.obrolan;
create policy "anggota baca obrolan"  on public.obrolan for select to authenticated using (public.anggota_dari(rumah_id));
create policy "anggota kirim obrolan" on public.obrolan for insert to authenticated with check (public.anggota_dari(rumah_id));
create policy "anggota ubah obrolan"  on public.obrolan for update to authenticated using (public.anggota_dari(rumah_id)) with check (public.anggota_dari(rumah_id));

drop policy if exists "anggota baca penanda"  on public.obrolan_baca;
drop policy if exists "anggota tulis penanda" on public.obrolan_baca;
drop policy if exists "anggota ubah penanda"  on public.obrolan_baca;
create policy "anggota baca penanda"  on public.obrolan_baca for select to authenticated using (public.anggota_dari(rumah_id));
create policy "anggota tulis penanda" on public.obrolan_baca for insert to authenticated with check (public.anggota_dari(rumah_id));
create policy "anggota ubah penanda"  on public.obrolan_baca for update to authenticated using (public.anggota_dari(rumah_id)) with check (public.anggota_dari(rumah_id));

-- 3. Notifikasi "Ada pesan baru" ke HP pasangan (memakai notifikasi Pipo dari versi 1.4.3)
--    Isinya umum, tanpa isi pesan. Paling sering satu notifikasi per 2 menit.
create or replace function public.obrolan_notif()
returns trigger language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into notif_jadwal (langganan_id, kirim_pada, judul, isi, tag)
  select l.id, now(), 'Boo: pesan baru', 'Ada pesan baru dari pasanganmu di Dompet Kita.', 'dompet-kita-obrolan'
    from notif_langganan l
   where l.rumah_id = new.rumah_id and l.profil <> new.dari
     and not exists (select 1 from notif_jadwal j
                      where j.langganan_id = l.id and j.tag = 'dompet-kita-obrolan'
                        and (j.terkirim is null or j.terkirim > now() - interval '2 minutes'));
  get diagnostics n = row_count;
  if n > 0 then
    perform net.http_post(
      url := 'https://xieegzgahzbuavgkpnkl.supabase.co/functions/v1/kirim-notif',
      headers := jsonb_build_object('Content-Type', 'application/json',
                                    'apikey', 'sb_publishable_5q1UjEyBYoNutSKTbN11Qg_g74L8xJ8',
                                    'x-rahasia-cron', (select rahasia_cron from notif_kunci where id = 1)),
      body := '{}'::jsonb,
      timeout_milliseconds := 30000);
  end if;
  return new;
exception when others then
  return new; -- pesan tetap tersimpan walaupun notifikasi gagal disiapkan
end $$;
drop trigger if exists obrolan_notif on public.obrolan;
create trigger obrolan_notif after insert on public.obrolan
  for each row execute function public.obrolan_notif();

-- Selesai. Kalau muncul "Success. No rows returned", berarti berhasil.


-- #####################################################################
-- BAGIAN 6 · Foto & voice note Obrolan (1.8.0)
-- (asal: dompet-kita-supabase-6.sql)
-- #####################################################################

-- =====================================================================
-- Dompet Kita · tambahan 6 (versi 1.8.0): foto & voice note di Obrolan
-- Jalankan SEKALI di Supabase: SQL Editor → New query → tempel → Run.
--
-- Berkas foto dan suara DIKUNCI di HP/laptop pengirim (kunci area Bersama)
-- sebelum diunggah. Supabase hanya menyimpan data acak yang tidak bisa
-- dibuka siapa pun, termasuk pemilik proyek.
-- =====================================================================

-- 1. Tempat berkas (bucket) privat "obrolan": maks 3 MB per berkas
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('obrolan', 'obrolan', false, 3145728, array['application/octet-stream'])
on conflict (id) do update
  set public = false, file_size_limit = 3145728, allowed_mime_types = array['application/octet-stream'];

-- 2. Hak akses berkas: hanya anggota Dompet Kita yang sama.
--    Setiap berkas disimpan di folder bernama id Dompet Kita: <rumah_id>/<id_berkas>
create or replace function public.rumah_dari_path(p_nama text)
returns uuid language plpgsql immutable set search_path = public as $$
begin
  return split_part(p_nama, '/', 1)::uuid;
exception when others then
  return null;
end $$;

drop policy if exists "anggota baca media obrolan"  on storage.objects;
drop policy if exists "anggota unggah media obrolan" on storage.objects;
drop policy if exists "anggota hapus media obrolan" on storage.objects;
create policy "anggota baca media obrolan" on storage.objects for select to authenticated
  using (bucket_id = 'obrolan' and public.anggota_dari(public.rumah_dari_path(name)));
create policy "anggota unggah media obrolan" on storage.objects for insert to authenticated
  with check (bucket_id = 'obrolan' and public.anggota_dari(public.rumah_dari_path(name)));
create policy "anggota hapus media obrolan" on storage.objects for delete to authenticated
  using (bucket_id = 'obrolan' and public.anggota_dari(public.rumah_dari_path(name)));

-- 3. Catatan tiap berkas: kapan kedaluwarsa dan siapa yang sudah menyimpan ke galeri
--    Foto: 3 bulan. Setelah ada yang menyimpan ke galeri: 15 hari sejak saat itu.
--    Voice note: tidak kedaluwarsa (kedaluwarsa = null).
create table if not exists public.obrolan_media (
  id          uuid primary key,
  rumah_id    uuid not null references public.rumah(id) on delete cascade,
  dari        text not null,
  jenis       text not null check (jenis in ('foto', 'suara')),
  ukuran      integer not null default 0,
  dibuat      timestamptz not null default now(),
  kedaluwarsa timestamptz,
  galeri      jsonb not null default '{}'::jsonb,
  dihapus     boolean not null default false,
  diubah      timestamptz not null default now()
);
create index if not exists obrolan_media_rumah on public.obrolan_media (rumah_id, diubah);

create or replace function public.obrolan_media_waktu()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.dibuat := now();
    new.kedaluwarsa := case when new.jenis = 'foto' then now() + interval '3 months' else null end;
    new.galeri := '{}'::jsonb; new.dihapus := false;
  end if;
  new.diubah := now();
  return new;
end $$;
drop trigger if exists obrolan_media_waktu on public.obrolan_media;
create trigger obrolan_media_waktu before insert or update on public.obrolan_media
  for each row execute function public.obrolan_media_waktu();

alter table public.obrolan_media enable row level security;
revoke all on public.obrolan_media from anon;
grant select, insert on public.obrolan_media to authenticated;
drop policy if exists "anggota baca media"   on public.obrolan_media;
drop policy if exists "anggota catat media"  on public.obrolan_media;
create policy "anggota baca media"  on public.obrolan_media for select to authenticated using (public.anggota_dari(rumah_id));
create policy "anggota catat media" on public.obrolan_media for insert to authenticated with check (public.anggota_dari(rumah_id));

-- 4. Simpan ke galeri: masa simpan di server jadi 15 hari (untuk kalian berdua)
create or replace function public.media_simpan_galeri(p_id uuid, p_profil text)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare m obrolan_media;
begin
  select * into m from obrolan_media where id = p_id;
  if m.id is null or not public.anggota_dari(m.rumah_id) then raise exception 'Tidak diizinkan'; end if;
  update obrolan_media
     set galeri = galeri || jsonb_build_object(left(p_profil, 64), now()),
         kedaluwarsa = case when jenis = 'foto' then least(coalesce(kedaluwarsa, now() + interval '15 days'), now() + interval '15 days') else kedaluwarsa end
   where id = p_id
  returning kedaluwarsa into m.kedaluwarsa;
  return m.kedaluwarsa;
end $$;
grant execute on function public.media_simpan_galeri(uuid, text) to authenticated;

-- 5. Tandai berkas sudah dihapus dari tempat penyimpanan
--    (dipanggil aplikasi setelah membersihkan berkas kedaluwarsa, atau saat pesannya dihapus)
create or replace function public.media_tandai_hapus(p_ids uuid[])
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update obrolan_media set dihapus = true
   where id = any(p_ids) and public.anggota_dari(rumah_id) and not dihapus;
  get diagnostics n = row_count;
  return n;
end $$;
grant execute on function public.media_tandai_hapus(uuid[]) to authenticated;

-- 6. Meteran penyimpanan: total ukuran berkas Obrolan kalian (byte)
create or replace function public.media_pemakaian(p_rumah uuid)
returns bigint language plpgsql security definer set search_path = public, storage as $$
declare n bigint;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Tidak diizinkan'; end if;
  select coalesce(sum((metadata->>'size')::bigint), 0) into n
    from storage.objects where bucket_id = 'obrolan' and name like p_rumah::text || '/%';
  return n;
end $$;
grant execute on function public.media_pemakaian(uuid) to authenticated;

-- 7. Batas ukuran isi pesan dilonggarkan sedikit untuk pratinjau foto kecil di dalam pesan
alter table public.obrolan drop constraint if exists obrolan_ukuran;
alter table public.obrolan add constraint obrolan_ukuran check (pg_column_size(isi) < 48000);

-- Selesai. Kalau muncul "Success. No rows returned", berarti berhasil.


-- #####################################################################
-- BAGIAN 7 · Reaksi, nama panggilan notifikasi, bahasa notifikasi (2.0.0)
-- (asal: dompet-kita-supabase-7.sql)
-- #####################################################################

-- Dompet Kita 2.0.0 — tambahan ke-7
-- Jalankan SEKALI di Supabase → SQL Editor → New query → tempel semua → Run.
-- Aman dijalankan ulang. Butuh SQL 1–6 sudah terpasang.
--
-- Isi:
--   1. Reaksi pesan Obrolan (👍 ❤️ 😂 …), terenkripsi, TANPA notifikasi
--   2. Nama panggilan untuk notifikasi "Ada pesan baru dari Bubu"
--   3. Bahasa notifikasi per perangkat (Indonesia / English)

-- 1. Reaksi --------------------------------------------------------------
create table if not exists public.obrolan_reaksi (
  pesan_id uuid not null references public.obrolan(id) on delete cascade,
  rumah_id uuid not null references public.rumah(id) on delete cascade,
  dari     text not null,
  isi      jsonb,                       -- emoji terenkripsi; null = reaksi dibatalkan
  diubah   timestamptz not null default now(),
  primary key (pesan_id, dari),
  constraint obrolan_reaksi_ukuran check (isi is null or pg_column_size(isi) < 1000)
);
create index if not exists obrolan_reaksi_rumah_diubah on public.obrolan_reaksi (rumah_id, diubah);

create or replace function public.obrolan_reaksi_waktu()
returns trigger language plpgsql set search_path = public as $$
begin
  new.diubah := now();
  return new;
end $$;
drop trigger if exists obrolan_reaksi_waktu on public.obrolan_reaksi;
create trigger obrolan_reaksi_waktu before insert or update on public.obrolan_reaksi
  for each row execute function public.obrolan_reaksi_waktu();

alter table public.obrolan_reaksi enable row level security;
revoke all on public.obrolan_reaksi from anon;
grant select, insert, update on public.obrolan_reaksi to authenticated;
drop policy if exists "anggota baca reaksi"  on public.obrolan_reaksi;
drop policy if exists "anggota tulis reaksi" on public.obrolan_reaksi;
drop policy if exists "anggota ubah reaksi"  on public.obrolan_reaksi;
create policy "anggota baca reaksi"  on public.obrolan_reaksi for select to authenticated using (public.anggota_dari(rumah_id));
create policy "anggota tulis reaksi" on public.obrolan_reaksi for insert to authenticated with check (public.anggota_dari(rumah_id));
create policy "anggota ubah reaksi"  on public.obrolan_reaksi for update to authenticated using (public.anggota_dari(rumah_id)) with check (public.anggota_dari(rumah_id));

-- 2. Nama panggilan untuk notifikasi ---------------------------------------
--    Hanya nama panggilan yang disimpan di server; isi pesan tetap terkunci.
create table if not exists public.rumah_profil (
  rumah_id uuid not null references public.rumah(id) on delete cascade,
  profil   text not null,
  nama     text not null check (length(nama) between 1 and 40),
  diubah   timestamptz not null default now(),
  primary key (rumah_id, profil)
);
alter table public.rumah_profil enable row level security;
revoke all on public.rumah_profil from anon;
grant select, insert, update on public.rumah_profil to authenticated;
drop policy if exists "anggota baca profil"  on public.rumah_profil;
drop policy if exists "anggota tulis profil" on public.rumah_profil;
drop policy if exists "anggota ubah profil"  on public.rumah_profil;
create policy "anggota baca profil"  on public.rumah_profil for select to authenticated using (public.anggota_dari(rumah_id));
create policy "anggota tulis profil" on public.rumah_profil for insert to authenticated with check (public.anggota_dari(rumah_id));
create policy "anggota ubah profil"  on public.rumah_profil for update to authenticated using (public.anggota_dari(rumah_id)) with check (public.anggota_dari(rumah_id));

-- 3. Bahasa notifikasi per perangkat -----------------------------------------
alter table public.notif_langganan add column if not exists bahasa text not null default 'id';

-- notif_simpan mendapat parameter bahasa (aplikasi versi lama tetap jalan: bawaannya 'id')
drop function if exists public.notif_simpan(uuid, text, text, text, text, text, jsonb);
create or replace function public.notif_simpan(p_rumah uuid, p_perangkat text, p_profil text,
  p_endpoint text, p_p256dh text, p_auth text, p_jadwal jsonb, p_bahasa text default 'id')
returns int language plpgsql security definer set search_path = public as $$
declare l uuid; n int; b text := case when p_bahasa = 'en' then 'en' else 'id' end;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  if p_endpoint !~ '^https://' or length(p_endpoint) > 1000 or length(p_p256dh) > 200 or length(p_auth) > 100 then raise exception 'Data langganan tidak valid'; end if;
  if jsonb_typeof(p_jadwal) <> 'array' or jsonb_array_length(p_jadwal) > 200 then raise exception 'Jadwal tidak valid'; end if;
  insert into notif_langganan (rumah_id, user_id, perangkat_id, profil, endpoint, p256dh, auth, bahasa)
  values (p_rumah, auth.uid(), left(p_perangkat, 80), left(p_profil, 80), p_endpoint, p_p256dh, p_auth, b)
  on conflict (rumah_id, perangkat_id, profil) do update
    set endpoint = excluded.endpoint, p256dh = excluded.p256dh, auth = excluded.auth, user_id = excluded.user_id,
        bahasa = excluded.bahasa, diperbarui = now()
  returning id into l;
  delete from notif_jadwal where langganan_id = l and terkirim is null;
  insert into notif_jadwal (langganan_id, kirim_pada, judul, isi, tag)
  select l, (x ->> 'waktu')::timestamptz, left(x ->> 'judul', 80), left(x ->> 'isi', 240), left(coalesce(x ->> 'tag', 'dompet-kita'), 40)
    from jsonb_array_elements(p_jadwal) x
   where (x ->> 'waktu')::timestamptz > now() - interval '10 minutes'
     and (x ->> 'waktu')::timestamptz < now() + interval '120 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.notif_simpan(uuid, text, text, text, text, text, jsonb, text) from public, anon;
grant execute on function public.notif_simpan(uuid, text, text, text, text, text, jsonb, text) to authenticated;

-- notifikasi pesan baru: menyebut nama pengirim, dalam bahasa HP penerima
create or replace function public.obrolan_notif()
returns trigger language plpgsql security definer set search_path = public as $$
declare n int; nm text;
begin
  select nama into nm from rumah_profil where rumah_id = new.rumah_id and profil = new.dari;
  insert into notif_jadwal (langganan_id, kirim_pada, judul, isi, tag)
  select l.id, now(),
         case when l.bahasa = 'en' then 'Boo: new message' else 'Boo: pesan baru' end,
         case when l.bahasa = 'en' then 'New message from ' || coalesce(nm, 'your partner') || ' in Dompet Kita.'
              else 'Ada pesan baru dari ' || coalesce(nm, 'pasanganmu') || ' di Dompet Kita.' end,
         'dompet-kita-obrolan'
    from notif_langganan l
   where l.rumah_id = new.rumah_id and l.profil <> new.dari
     and not exists (select 1 from notif_jadwal j
                      where j.langganan_id = l.id and j.tag = 'dompet-kita-obrolan'
                        and (j.terkirim is null or j.terkirim > now() - interval '2 minutes'));
  get diagnostics n = row_count;
  if n > 0 then
    perform net.http_post(
      url := 'https://xieegzgahzbuavgkpnkl.supabase.co/functions/v1/kirim-notif',
      headers := jsonb_build_object('Content-Type', 'application/json',
                                    'apikey', 'sb_publishable_5q1UjEyBYoNutSKTbN11Qg_g74L8xJ8',
                                    'x-rahasia-cron', (select rahasia_cron from notif_kunci where id = 1)),
      body := '{}'::jsonb,
      timeout_milliseconds := 30000);
  end if;
  return new;
exception when others then
  return new; -- pesan tetap tersimpan walaupun notifikasi gagal disiapkan
end $$;

-- Selesai. Kalau muncul "Success. No rows returned", berarti berhasil.


-- #####################################################################
-- BAGIAN 8 · Lupa PIN lewat Gmail (2.2.0)
-- (asal: dompet-kita-supabase-8.sql)
-- #####################################################################

-- Dompet Kita 2.2.0: lupa PIN lewat kode Gmail
-- Jalankan sekali di Supabase → SQL Editor. Aman dijalankan ulang.
--
-- Tabel ini menyimpan "kunci cadangan" acak tiap profil. Aplikasi tidak bisa membaca tabel ini secara langsung
-- (RLS aktif tanpa policy). Kunci hanya bisa diambil lewat fungsi pin_cadangan_ambil, dan hanya oleh sesi yang
-- BARU SAJA masuk dengan kode 6 angka yang dikirim ke email terdaftar (maks. 15 menit sebelumnya).

create table if not exists public.pin_cadangan (
  rumah_id uuid not null references public.rumah(id) on delete cascade,
  profil text not null,
  email text not null,
  kunci text not null,
  dibuat timestamptz not null default now(),
  diubah timestamptz not null default now(),
  primary key (rumah_id, profil)
);
alter table public.pin_cadangan enable row level security;
-- sengaja TIDAK ada policy: anggota rumah (termasuk pasangan) tidak bisa membaca kunci cadangan orang lain.
revoke all on table public.pin_cadangan from anon, authenticated;

-- simpan / ganti kunci cadangan (dipanggil perangkat yang tersambung sinkron, setelah email diverifikasi)
create or replace function public.pin_cadangan_simpan(p_rumah uuid, p_profil text, p_email text, p_kunci text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  if p_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(p_email) > 200 then raise exception 'Email tidak valid'; end if;
  if length(p_kunci) < 40 or length(p_kunci) > 100 or length(p_profil) > 80 then raise exception 'Data tidak valid'; end if;
  insert into pin_cadangan (rumah_id, profil, email, kunci) values (p_rumah, p_profil, lower(p_email), p_kunci)
  on conflict (rumah_id, profil) do update set email = excluded.email, kunci = excluded.kunci, diubah = now();
end $$;

-- matikan pemulihan lewat Gmail
create or replace function public.pin_cadangan_hapus(p_rumah uuid, p_profil text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  delete from pin_cadangan where rumah_id = p_rumah and profil = p_profil;
end $$;

-- ambil kunci cadangan: hanya untuk sesi yang baru masuk dengan kode email (OTP) ke email yang terdaftar
create or replace function public.pin_cadangan_ambil(p_rumah uuid, p_profil text)
returns text language plpgsql security definer set search_path = public as $$
declare
  e text := lower(coalesce(auth.jwt() ->> 'email', ''));
  baru boolean;
  k text;
begin
  select exists (
    select 1 from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) a
    where a ->> 'method' in ('otp', 'magiclink', 'email/signup')
      and coalesce((a ->> 'timestamp')::bigint, 0) > extract(epoch from now())::bigint - 900
  ) into baru;
  if e = '' or not baru then raise exception 'Verifikasi email dulu'; end if;
  select kunci into k from pin_cadangan where rumah_id = p_rumah and profil = p_profil and email = e;
  if k is null then raise exception 'Email tidak cocok dengan profil ini'; end if;
  return k;
end $$;

revoke all on function public.pin_cadangan_simpan(uuid, text, text, text) from public, anon;
revoke all on function public.pin_cadangan_hapus(uuid, text) from public, anon;
revoke all on function public.pin_cadangan_ambil(uuid, text) from public, anon;
grant execute on function public.pin_cadangan_simpan(uuid, text, text, text) to authenticated;
grant execute on function public.pin_cadangan_hapus(uuid, text) to authenticated;
grant execute on function public.pin_cadangan_ambil(uuid, text) to authenticated;


-- #####################################################################
-- BAGIAN 9 · Pengamanan server: rate limit, izin, realtime privat (3.0.1)
-- (asal: skema-9-keamanan.sql)
-- #####################################################################

-- =====================================================================
-- Dompet Kita 3.0.1 · tambahan 9: pengamanan server
-- Jalankan SEKALI di Supabase → SQL Editor → New query → tempel semua → Run.
-- Butuh SQL 1–8 sudah terpasang. Aman dijalankan ulang.
--
-- Isi:
--   1. Pembatas laju (rate limit) untuk SEMUA permintaan tulis ke API data,
--      plus batas lebih ketat untuk endpoint sensitif (kode QR, lupa PIN, dst.)
--   2. Batas unggah foto & voice note Obrolan (jumlah per 10 menit dan total ukuran)
--   3. Pengecekan izin dan isi yang lebih ketat di fungsi dan tabel
--   4. Siaran realtime (sedang mengetik, sudah dibaca) hanya untuk anggota Dompet Kita yang sama
--
-- Catatan project bersama: pembatas laju (bagian 1) berlaku untuk semua aplikasi
-- di project Supabase ini. Batas umumnya longgar (600 permintaan tulis per 5 menit
-- per akun), jadi aplikasi lain tetap jalan normal.
--
-- Tidak ada password, service_role key, atau rahasia lain di file ini.
-- =====================================================================

-- 0. Skema "privat": tempat fungsi & tabel bantu. Tidak terbuka lewat API.
create schema if not exists privat;
revoke all on schema privat from public;
grant usage on schema privat to anon, authenticated;

-- 1. Pembatas laju ------------------------------------------------------
create table if not exists privat.batas_laju (
  kunci   text not null,
  jendela timestamptz not null,
  jumlah  int not null default 0,
  primary key (kunci, jendela)
);
alter table privat.batas_laju enable row level security;
revoke all on privat.batas_laju from public, anon, authenticated;

-- hitung satu permintaan; kalau lewat batas, API menjawab HTTP 429
create or replace function privat.cek_laju(p_kunci text, p_maks int, p_detik int)
returns void language plpgsql security definer set search_path = privat, public as $$
declare
  w timestamptz := to_timestamp(floor(extract(epoch from now()) / p_detik) * p_detik);
  n int;
begin
  insert into privat.batas_laju as b (kunci, jendela, jumlah) values (left(p_kunci, 200), w, 1)
  on conflict (kunci, jendela) do update set jumlah = b.jumlah + 1
  returning jumlah into n;
  if n > p_maks then
    raise sqlstate 'PGRST' using
      message = json_build_object('code', 'DK429',
        'message', 'Terlalu banyak permintaan. Coba lagi sebentar lagi.')::text,
      detail = json_build_object('status', 429, 'headers', json_build_object('Retry-After',
        greatest(1, ceil(extract(epoch from (w + make_interval(secs => p_detik) - now()))))::int::text))::text;
  end if;
end $$;
revoke all on function privat.cek_laju(text, int, int) from public, anon, authenticated;

-- dijalankan otomatis sebelum SETIAP permintaan ke API data (PostgREST)
create or replace function privat.cek_permintaan()
returns void language plpgsql security definer set search_path = privat, public as $$
declare
  metode text := current_setting('request.method', true);
  jalur  text := coalesce(current_setting('request.path', true), '');
  klaim  jsonb;
  kepala jsonb;
  nama   text;
  siapa  text;
begin
  -- baca saja (GET/HEAD) tidak bisa dihitung (transaksinya read-only); dibatasi RLS & platform Supabase
  if metode is null or upper(metode) in ('GET', 'HEAD', 'OPTIONS') then return; end if;
  if current_setting('transaction_read_only', true) = 'on' then return; end if;
  begin klaim := nullif(current_setting('request.jwt.claims', true), '')::jsonb; exception when others then klaim := null; end;
  if coalesce(klaim ->> 'role', '') = 'service_role' then return; end if;
  begin kepala := nullif(current_setting('request.headers', true), '')::jsonb; exception when others then kepala := null; end;

  siapa := case
    when coalesce(klaim ->> 'sub', '') <> '' then 'u:' || (klaim ->> 'sub')
    else 'ip:' || coalesce(nullif(trim(split_part(coalesce(kepala ->> 'x-forwarded-for', ''), ',', 1)), ''), '?')
  end;
  nama := case when jalur like '%/rpc/%' then 'rpc/' || regexp_replace(jalur, '^.*/', '') else regexp_replace(jalur, '^/+', '') end;

  -- batas umum (semua aplikasi di project ini): 600 permintaan tulis per 5 menit per akun / alamat IP
  perform privat.cek_laju(siapa || '|semua', 600, 300);

  -- batas khusus endpoint sensitif Dompet Kita
  case nama
    when 'rpc/buat_rumah'              then perform privat.cek_laju(siapa || '|' || nama, 10, 3600);
    when 'rpc/buat_kode_pasang'        then perform privat.cek_laju(siapa || '|' || nama, 20, 600);
    when 'rpc/pakai_kode_pasang'       then perform privat.cek_laju(siapa || '|' || nama, 10, 600);
    when 'rpc/pin_cadangan_ambil'      then perform privat.cek_laju(siapa || '|' || nama, 10, 900);
    when 'rpc/pin_cadangan_simpan'     then perform privat.cek_laju(siapa || '|' || nama, 20, 3600);
    when 'rpc/pin_cadangan_hapus'      then perform privat.cek_laju(siapa || '|' || nama, 20, 3600);
    when 'rpc/cabut_perangkat'         then perform privat.cek_laju(siapa || '|' || nama, 30, 600);
    when 'rpc/hapus_catatan_perangkat' then perform privat.cek_laju(siapa || '|' || nama, 30, 600);
    when 'rpc/notif_simpan'            then perform privat.cek_laju(siapa || '|' || nama, 120, 600);
    when 'rpc/media_simpan_galeri'     then perform privat.cek_laju(siapa || '|' || nama, 120, 600);
    when 'obrolan'                     then perform privat.cek_laju(siapa || '|' || nama, 120, 60);
    when 'obrolan_reaksi'              then perform privat.cek_laju(siapa || '|' || nama, 120, 60);
    when 'obrolan_media'               then perform privat.cek_laju(siapa || '|' || nama, 60, 600);
    when 'rpc/notif_ambil', 'rpc/notif_simpan_vapid', 'rpc/notif_hapus_langganan' then
      -- dipanggil Edge Function kirim-notif (pakai rahasia cron); dibatasi per IP dan total
      perform privat.cek_laju(siapa || '|notif-server', 60, 60);
      perform privat.cek_laju('semua|notif-server', 300, 60);
    else null;
  end case;
end $$;
revoke all on function privat.cek_permintaan() from public;
grant execute on function privat.cek_permintaan() to anon, authenticated;

-- pasang: jalankan cek_permintaan sebelum setiap permintaan API data
alter role authenticator set pgrst.db_pre_request = 'privat.cek_permintaan';
notify pgrst, 'reload config';

-- bersihkan hitungan lama setiap jam
do $$ begin
  if exists (select 1 from cron.job where jobname = 'batas-laju-bersih') then perform cron.unschedule('batas-laju-bersih'); end if;
end $$;
select cron.schedule('batas-laju-bersih', '17 * * * *', $cron$ delete from privat.batas_laju where jendela < now() - interval '2 hours' $cron$);

-- 2. Unggah media Obrolan: hanya anggota, nama berkas rapi, maks. 60 berkas per 10 menit, total maks. 800 MB per Dompet Kita
create or replace function privat.media_boleh_unggah(p_nama text)
returns boolean language plpgsql stable security definer set search_path = public, storage as $$
declare r uuid := public.rumah_dari_path(p_nama);
begin
  if r is null or not public.anggota_dari(r) then return false; end if;
  if p_nama !~ '^[0-9a-f-]{36}/[A-Za-z0-9_-]{1,80}$' then return false; end if;
  if (select count(*) from storage.objects
       where bucket_id = 'obrolan' and name like r::text || '/%' and created_at > now() - interval '10 minutes') >= 60 then
    return false;
  end if;
  if (select coalesce(sum((metadata ->> 'size')::bigint), 0) from storage.objects
       where bucket_id = 'obrolan' and name like r::text || '/%') >= 800::bigint * 1024 * 1024 then
    return false;
  end if;
  return true;
end $$;
revoke all on function privat.media_boleh_unggah(text) from public, anon;
grant execute on function privat.media_boleh_unggah(text) to authenticated;

drop policy if exists "anggota unggah media obrolan" on storage.objects;
create policy "anggota unggah media obrolan" on storage.objects for insert to authenticated
  with check (bucket_id = 'obrolan' and privat.media_boleh_unggah(name));

-- 3. Izin & isi yang lebih ketat ----------------------------------------

-- 3a. fungsi media tidak bisa dipanggil tanpa login
revoke all on function public.media_simpan_galeri(uuid, text) from public, anon;
revoke all on function public.media_tandai_hapus(uuid[])      from public, anon;
revoke all on function public.media_pemakaian(uuid)           from public, anon;
revoke all on function public.rumah_dari_path(text)           from public, anon;
grant execute on function public.media_simpan_galeri(uuid, text) to authenticated;
grant execute on function public.media_tandai_hapus(uuid[])      to authenticated;
grant execute on function public.media_pemakaian(uuid)           to authenticated;
grant execute on function public.rumah_dari_path(text)           to authenticated;

-- 3b. brankas: kunci harus dikenal, ukuran wajar, tidak bisa dihapus langsung lewat API
create or replace function public.simpan_brankas(p_rumah uuid, p_kunci text, p_isi jsonb, p_versi_lama bigint)
returns bigint language plpgsql security definer set search_path = public as $$
declare v bigint;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  if p_kunci is null or p_kunci !~ '^(meta|bersama|pribadi\.[A-Za-z0-9_-]{1,64})$' then raise exception 'Kunci brankas tidak valid'; end if;
  if p_isi is null or jsonb_typeof(p_isi) <> 'object' then raise exception 'Isi brankas tidak valid'; end if;
  if pg_column_size(p_isi) > 8 * 1024 * 1024 then raise exception 'Isi brankas terlalu besar'; end if;
  if p_versi_lama is null or p_versi_lama < 0 then raise exception 'Versi tidak valid'; end if;
  if p_versi_lama = 0 then
    insert into public.brankas (rumah_id, kunci, isi, versi, diubah, diubah_oleh)
    values (p_rumah, p_kunci, p_isi, 1, now(), auth.uid())
    on conflict (rumah_id, kunci) do nothing
    returning versi into v;
  else
    update public.brankas
       set isi = p_isi, versi = versi + 1, diubah = now(), diubah_oleh = auth.uid()
     where rumah_id = p_rumah and kunci = p_kunci and versi = p_versi_lama
    returning versi into v;
  end if;
  if v is null then
    select versi into v from public.brankas where rumah_id = p_rumah and kunci = p_kunci;
    return -coalesce(v, 0);
  end if;
  return v;
end $$;
revoke all on function public.simpan_brankas(uuid, text, jsonb, bigint) from public, anon;
grant execute on function public.simpan_brankas(uuid, text, jsonb, bigint) to authenticated;
-- aplikasi tidak pernah menghapus brankas atau anggota langsung; mengeluarkan perangkat lewat cabut_perangkat
drop policy if exists "anggota hapus brankas" on public.brankas;
drop policy if exists "anggota hapus perangkat" on public.anggota;

-- 3c. kode QR: maksimal 5 kode aktif per Dompet Kita
create or replace function public.buat_kode_pasang(p_rumah uuid)
returns text language plpgsql security definer set search_path = public as $$
declare k text;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  delete from public.kode_pasang where kedaluwarsa < now() - interval '1 day';
  if (select count(*) from public.kode_pasang where rumah_id = p_rumah and dipakai_oleh is null and kedaluwarsa > now()) >= 5 then
    raise exception 'Terlalu banyak kode QR aktif. Tunggu 5 menit.';
  end if;
  k := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  insert into public.kode_pasang (kode, rumah_id, dibuat_oleh, kedaluwarsa)
  values (k, p_rumah, auth.uid(), now() + interval '5 minutes');
  return k;
end $$;
revoke all on function public.buat_kode_pasang(uuid) from public, anon;
grant execute on function public.buat_kode_pasang(uuid) to authenticated;

-- 3d. lapor perangkat: panjang teks dibatasi
create or replace function public.lapor_perangkat(p_rumah uuid, p_perangkat text, p_label text, p_lokasi text default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare d boolean;
begin
  if not public.anggota_dari(p_rumah) then raise exception 'Bukan anggota Dompet Kita ini'; end if;
  if p_perangkat is null or length(p_perangkat) not between 1 and 80 then raise exception 'Perangkat tidak valid'; end if;
  select dicabut into d from public.perangkat where rumah_id = p_rumah and perangkat_id = p_perangkat;
  if d then return true; end if;
  insert into public.perangkat (rumah_id, perangkat_id, user_id, label, akun, lewat_qr, lokasi)
  values (p_rumah, p_perangkat, auth.uid(), left(coalesce(p_label, ''), 80), left(coalesce(auth.jwt() ->> 'email', ''), 200),
          coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false), nullif(left(coalesce(p_lokasi, ''), 120), ''))
  on conflict (rumah_id, perangkat_id) do update
    set terakhir = now(), label = excluded.label, user_id = excluded.user_id, akun = excluded.akun,
        lewat_qr = excluded.lewat_qr, lokasi = excluded.lokasi;
  return false;
end $$;
revoke all on function public.lapor_perangkat(uuid, text, text, text) from public, anon;
grant execute on function public.lapor_perangkat(uuid, text, text, text) to authenticated;

-- 3e. reaksi hanya untuk pesan di Dompet Kita yang sama
drop policy if exists "anggota tulis reaksi" on public.obrolan_reaksi;
drop policy if exists "anggota ubah reaksi"  on public.obrolan_reaksi;
create policy "anggota tulis reaksi" on public.obrolan_reaksi for insert to authenticated
  with check (public.anggota_dari(rumah_id)
    and exists (select 1 from public.obrolan o where o.id = pesan_id and o.rumah_id = obrolan_reaksi.rumah_id));
create policy "anggota ubah reaksi" on public.obrolan_reaksi for update to authenticated
  using (public.anggota_dari(rumah_id))
  with check (public.anggota_dari(rumah_id)
    and exists (select 1 from public.obrolan o where o.id = pesan_id and o.rumah_id = obrolan_reaksi.rumah_id));

-- 3f. batas panjang kolom teks yang ditulis langsung lewat API (baris lama tidak diperiksa ulang)
alter table public.obrolan        drop constraint if exists obrolan_dari_pendek;
alter table public.obrolan        add  constraint obrolan_dari_pendek check (length(dari) between 1 and 80) not valid;
alter table public.obrolan_baca   drop constraint if exists obrolan_baca_profil_pendek;
alter table public.obrolan_baca   add  constraint obrolan_baca_profil_pendek check (length(profil) between 1 and 80) not valid;
alter table public.obrolan_reaksi drop constraint if exists obrolan_reaksi_dari_pendek;
alter table public.obrolan_reaksi add  constraint obrolan_reaksi_dari_pendek check (length(dari) between 1 and 80) not valid;
alter table public.rumah_profil   drop constraint if exists rumah_profil_profil_pendek;
alter table public.rumah_profil   add  constraint rumah_profil_profil_pendek check (length(profil) between 1 and 80) not valid;
alter table public.obrolan_media  drop constraint if exists obrolan_media_rapi;
alter table public.obrolan_media  add  constraint obrolan_media_rapi
  check (length(dari) between 1 and 80 and ukuran between 0 and 4 * 1024 * 1024) not valid;

-- 4. Siaran realtime khusus anggota ---------------------------------------
--    Aplikasi 3.0.1 bergabung ke channel "dompet-kita-<id rumah>" sebagai channel privat.
create or replace function privat.rumah_dari_topik(p_topik text)
returns uuid language plpgsql immutable set search_path = public as $$
begin
  if p_topik is null or p_topik !~ '^dompet-kita-[0-9a-f-]{36}$' then return null; end if;
  return substring(p_topik from 13)::uuid;
exception when others then
  return null;
end $$;
revoke all on function privat.rumah_dari_topik(text) from public, anon;
grant execute on function privat.rumah_dari_topik(text) to authenticated;

drop policy if exists "dompet kita: anggota terima siaran" on realtime.messages;
drop policy if exists "dompet kita: anggota kirim siaran"  on realtime.messages;
create policy "dompet kita: anggota terima siaran" on realtime.messages for select to authenticated
  using (realtime.messages.extension in ('broadcast', 'presence')
    and public.anggota_dari(privat.rumah_dari_topik((select realtime.topic()))));
create policy "dompet kita: anggota kirim siaran" on realtime.messages for insert to authenticated
  with check (realtime.messages.extension in ('broadcast', 'presence')
    and public.anggota_dari(privat.rumah_dari_topik((select realtime.topic()))));

-- Selesai. Kalau muncul angka (nomor jadwal) atau "Success", berarti berhasil.
--
-- Kalau suatu saat SEMUA penyimpanan ke server gagal setelah SQL ini (sangat kecil kemungkinannya),
-- matikan pembatas laju dengan menjalankan dua baris ini, lalu kabari aku:
--   alter role authenticator reset pgrst.db_pre_request;
--   notify pgrst, 'reload config';
