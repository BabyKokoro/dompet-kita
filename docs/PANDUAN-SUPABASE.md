# PANDUAN · Menyiapkan Supabase untuk Dompet Kita dari nol

Dipakai kalau project Supabase harus dibuat ulang atau pindah project. Project yang sekarang sudah tersetel; panduan ini tidak perlu diulang untuk update biasa.

> Nama menu di dashboard Supabase dan Google kadang berubah sedikit; cari menu dengan nama yang paling mirip.
>
> Rahasia (password database, service_role key, Client secret Google, sandi aplikasi Gmail) **hanya diketik di dashboard Supabase / Google**, tidak pernah ditempel ke repo atau chat.

## 1. Buat project

1. Buka https://supabase.com/dashboard → **New project**.
2. Organization: pilih yang sudah ada. Nama: `dompet-kita`. Region: **Southeast Asia (Singapore)**.
3. Buat **Database password** yang kuat dan simpan di password manager. Aplikasi tidak memakainya.
4. Tunggu project selesai dibuat.

## 2. Catat alamat dan publishable key

1. **Project Settings → API Keys**: salin **Publishable key** (`sb_publishable_...`).
2. **Project Settings → Data API** (atau halaman Connect): salin **Project URL** (`https://<ref>.supabase.co`).
3. Kalau project-nya baru (ref berbeda), ganti nilai lama di dua tempat:
   - `index.html`: konstanta `AWAN = {url:..., key:...}`.
   - `skema-lengkap.sql`: semua `xieegzgahzbuavgkpnkl` dan `sb_publishable_...` (bagian notifikasi).

## 3. Login

### 3a. Google
1. Google Cloud Console → **APIs & Services → Credentials → Create credentials → OAuth client ID** → *Web application*.
2. **Authorized JavaScript origins:** `https://babykokoro.github.io`
3. **Authorized redirect URIs:** `https://<ref>.supabase.co/auth/v1/callback`
4. Salin **Client ID** dan **Client secret**, lalu di Supabase: **Authentication → Sign In / Providers → Google** → aktifkan, tempel keduanya → Save.

### 3b. Anonim (untuk perangkat yang bergabung lewat scan QR)
- **Authentication → Sign In / Providers → Allow anonymous sign-ins**: aktifkan.

### 3c. Email (untuk kode lupa PIN)
- **Authentication → Sign In / Providers → Email**: aktif.
- **Email OTP Expiration**: `300` detik (5 menit, sesuai teks di aplikasi).

### 3d. Alamat aplikasi
- **Authentication → URL Configuration**
  - **Site URL:** `https://babykokoro.github.io/dompet-kita/`
  - **Redirect URLs:** tambahkan `https://babykokoro.github.io/dompet-kita/` dan `https://babykokoro.github.io/dompet-kita/**`

## 4. Pengirim email (SMTP Gmail)

1. Akun Google pengirim: aktifkan **Verifikasi 2 Langkah**, lalu buat **Sandi aplikasi** (Google Account → Security → App passwords). Simpan 16 karakternya untuk langkah berikut saja.
2. Supabase **Authentication → Emails → SMTP Settings** → Enable custom SMTP:
   - Sender email: alamat Gmail pengirim · Sender name: `Dompet Kita`
   - Host: `smtp.gmail.com` · Port: `465`
   - Username: alamat Gmail pengirim · Password: sandi aplikasi tadi
3. Peringatan "personal email provider" dari Supabase boleh diabaikan untuk pemakaian pribadi.

### Template email
**Authentication → Emails → Templates**, ubah **Magic Link** dan **Confirm signup** agar berisi kode, misalnya:

```html
<h2>Kode Dompet Kita</h2>
<p>Kode untuk membuat PIN baru:</p>
<p style="font-size:28px;font-weight:bold;letter-spacing:6px">{{ .Token }}</p>
<p>Berlaku 5 menit. Abaikan email ini kalau kamu tidak memintanya.</p>
```

## 5. Edge Function `kirim-notif` (notifikasi saat aplikasi tertutup)

Harus dibuat **sebelum** menjalankan SQL bagian notifikasi.

1. **Edge Functions → Deploy a new function → Via Editor**.
2. Nama: `kirim-notif`. Tempel isi [kirim-notif/index.ts](kirim-notif/index.ts) (kode ini tidak berisi rahasia).
3. Di pengaturan fungsi, **matikan "Verify JWT"**. Fungsi ini dipanggil oleh database dengan publishable key + rahasia cron, bukan token login.
4. Deploy. Kunci VAPID dibuat otomatis oleh fungsi ini pada panggilan pertama.

Kalau fungsinya sudah ada dan kode di repo berubah (misalnya 3.0.1): buka fungsinya → **Code** → ganti seluruh isinya dengan [kirim-notif/index.ts](kirim-notif/index.ts) → **Deploy**. "Verify JWT" tetap mati.

## 6. Jalankan SQL

1. **SQL Editor → New query**.
2. Tempel seluruh isi [skema-lengkap.sql](skema-lengkap.sql) → **Run**.
3. Berhasil kalau tidak ada pesan error merah. Bagian notifikasi menampilkan satu angka (nomor permintaan), itu normal.

SQL ini membuat semua tabel, aturan akses (RLS), fungsi, bucket Storage `obrolan`, ekstensi `pg_cron` & `pg_net`, jadwal notifikasi tiap 5 menit, pembatas laju (rate limit), dan aturan siaran realtime.

Project yang sudah berjalan cukup menjalankan SQL tambahan versi terbaru, misalnya [skema-9-keamanan.sql](skema-9-keamanan.sql) untuk 3.0.1.

## 7. Realtime

Obrolan memakai kanal **Broadcast** privat (`dompet-kita-<rumah>`) hanya untuk sinyal "ada pesan baru", "sedang mengetik", dan "sudah dibaca"; isi pesan tetap diambil dari tabel `obrolan` yang terenkripsi. Sejak 3.0.1 hanya anggota Dompet Kita yang sama yang bisa bergabung (aturan dari SQL 9).

Opsional, setelah semua perangkat memakai 3.0.1: **Realtime → Settings → matikan "Allow public access"** supaya channel publik tidak bisa dipakai sama sekali. Ini berlaku untuk seluruh project, jadi aplikasi lain di project yang sama juga harus memakai channel privat.

## 8. Uji cepat

1. Buka aplikasi → **Pengaturan → Sinkron antarperangkat → Masuk dengan Google**. Status Zee berubah menjadi tersinkron.
2. Di perangkat kedua: **Scan QR** dari perangkat pertama → data muncul.
3. **Pengaturan → Pemulihan PIN**: "Kode lewat Gmail" berstatus Siap.
4. **Pengaturan → Pengingat → Notifikasi**: aktifkan, lalu buat tagihan rutin yang jatuh tempo besok.
5. Kirim pesan di Obrolan dari satu HP, lalu cek notifikasinya di HP lain.

## 9. Keamanan akun

- Aktifkan **2FA** di akun GitHub (dipakai login Supabase) dan di Supabase.
- **Authentication → Rate Limits** (batas bawaan Supabase untuk login). Saran untuk Dompet Kita:
  - *Rate limit for sending emails*: `30` per jam (cukup untuk kode lupa PIN; jauh di bawah batas harian Gmail).
  - *Rate limit for anonymous users*: `10` per jam per IP (perangkat yang bergabung lewat scan QR).
  - Lainnya (token refresh, verifikasi OTP, sign-in) biarkan bawaan.
- **Advisors → Security Advisor**: jalankan sesekali; seharusnya tidak ada peringatan merah untuk tabel Dompet Kita.
- Project gratis di-pause setelah 1 minggu tanpa aktivitas; aktifkan lagi dari dashboard kalau terjadi.

## 10. Memperbarui project yang sudah berjalan ke 3.0.1

1. **SQL Editor → New query** → tempel seluruh isi [skema-9-keamanan.sql](skema-9-keamanan.sql) → **Run**. Berhasil kalau tidak ada error merah.
2. **Edge Functions → kirim-notif → Code** → ganti dengan [kirim-notif/index.ts](kirim-notif/index.ts) terbaru → **Deploy**.
3. Unggah ZIP 3.0.1 ke GitHub seperti biasa.
4. (Opsional) Setel **Authentication → Rate Limits** seperti di bagian 9.
5. Cek: kirim pesan di Obrolan dari HP satu ke HP lain. Tanda "sedang mengetik" dan "dibaca" tetap muncul.

Kalau setelah langkah 1 semua penyimpanan ke server tiba-tiba gagal (sangat kecil kemungkinannya), jalankan dua baris ini untuk mematikan pembatas laju, lalu laporkan:

```sql
alter role authenticator reset pgrst.db_pre_request;
notify pgrst, 'reload config';
```

