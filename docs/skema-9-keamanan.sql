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
