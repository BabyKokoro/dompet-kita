# KEAMANAN · Dompet Kita 3.0.1

## 1. Ringkasan

- Data keuangan dan isi obrolan **dienkripsi di perangkat** sebelum disimpan atau dikirim. Server menyimpan teks acak.
- Kunci pembuka berasal dari **PIN** (atau cara pemulihan) dan hanya ada di memori selama aplikasi terbuka.
- Repo ini **publik**. Tidak boleh ada rahasia di dalamnya.

## 2. Yang bisa dan tidak bisa dilihat server (Supabase)

| Data | Terlihat oleh server? |
|---|---|
| Transaksi, saldo, anggaran, tabungan, utang, catatan, foto struk | Tidak (terenkripsi) |
| Data bersama, isi obrolan, foto & voice note, reaksi | Tidak (terenkripsi kunci Bersama) |
| Nama panggilan dan avatar profil (`meta`) | **Ya** |
| Kunci terbungkus (DEK, kunci Bersama, pembungkus pemulihan) | Ya, tapi tidak bisa dibuka tanpa PIN / kode / jawaban |
| Email akun Google, label perangkat, kota perangkat, waktu terakhir aktif | **Ya** |
| Nama panggilan untuk notifikasi obrolan (`rumah_profil`) | **Ya** |
| Jadwal notifikasi (waktu + teks umum seperti "Ada 2 tagihan besok") | Ya, tanpa nama tagihan dan nominal |
| Kunci cadangan lupa PIN lewat Gmail (`pin_cadangan`) | **Ya** (lihat bagian 4) |

## 3. Perlindungan di perangkat

- PIN 6 angka → PBKDF2-SHA-256 600.000 iterasi, salt acak per profil.
- Salah PIN 5 kali → blokir sementara (30 detik, berlipat dua, maks. 15 menit).
- Kunci otomatis setelah tidak aktif (bawaan 5 menit).
- Sembunyikan nominal (Lingling) untuk dipakai di tempat umum.
- Satu perangkat untuk satu orang (2.3.0): perangkat yang tersambung sinkron hanya menampilkan profil pemiliknya.
- Backup tetap terenkripsi; tanpa PIN atau cara pemulihan, isinya tidak bisa dibaca.

## 4. Catatan penting: lupa PIN lewat Gmail

Cara ini menyimpan kunci cadangan R di server. Di sisi lain, salinan DEK dan kunci Bersama yang dibungkus R ikut tersimpan di `meta` (juga di server). Artinya, **siapa pun yang punya akses penuh ke database Supabase** (pemilik project lewat dashboard atau service_role key, atau pihak yang berhasil membobol database) secara teori bisa menggabungkan keduanya dan membuka data profil yang mengaktifkan cara ini.

Ini konsekuensi dari fitur "lupa PIN tanpa mengingat apa pun": server harus bisa membantu membuka kunci. Pengamannya:

- Aplikasi biasa (termasuk pasangan) **tidak bisa** membaca `pin_cadangan`. R hanya diserahkan ke sesi yang baru saja login dengan kode email ke alamat terdaftar (maks. 15 menit sebelumnya).
- **Wajib:** aktifkan verifikasi dua langkah (2FA) di akun **GitHub** (dipakai untuk login Supabase) dan di **Supabase**, supaya hanya kamu yang bisa membuka dashboard.
- Jangan pernah membagikan service_role key atau password database.
- Kalau ingin privasi maksimal, matikan "Kode lewat Gmail" di **Pengaturan → Pemulihan PIN** dan andalkan kode pemulihan, pertanyaan keamanan, atau sidik jari. Setelah dimatikan, aplikasi tidak menyalakannya lagi secara otomatis.

## 5. Aturan rahasia

### Boleh ada di repo / aplikasi
- Alamat project Supabase (`https://<ref>.supabase.co`).
- **Publishable key** (`sb_publishable_...`): memang untuk aplikasi publik; aksesnya dibatasi RLS dan fungsi.

### Tidak boleh ada di repo, chat, atau file apa pun
| Rahasia | Disimpan di |
|---|---|
| Password database | Hanya kamu (password manager) |
| Service_role / secret key | Dashboard Supabase saja |
| Google OAuth Client secret | Supabase → Authentication → Providers → Google |
| Sandi aplikasi Gmail (SMTP) | Supabase → Authentication → SMTP Settings |
| Kunci privat VAPID, rahasia cron | Dibuat otomatis di tabel `notif_kunci`, tidak pernah keluar dari Supabase |

Kalau salah satu rahasia ini sempat terunggah: ganti rahasianya segera (rotate key / buat sandi aplikasi baru), lalu hapus dari riwayat repo.

## 6. Perlindungan di server

### 6a. Izin dicek di server untuk setiap permintaan

Semua tabel memakai Row Level Security. Keanggotaan dicek dengan `anggota_dari(rumah)` (akun yang sedang masuk harus anggota rumah itu). Tidak ada satu pun endpoint yang bisa dipakai tanpa login, kecuali tiga fungsi untuk Edge Function yang dijaga rahasia cron.

| Endpoint | Siapa yang boleh | Pengecekan tambahan |
|---|---|---|
| Baca `rumah`, `anggota`, `brankas`, `perangkat` | Anggota rumah | Tidak ada tulis langsung, tidak ada hapus langsung (3.0.1) |
| `buat_rumah` | Akun Google (bukan anonim) | Satu akun satu rumah |
| `simpan_brankas` | Anggota rumah | Kunci hanya `meta`/`bersama`/`pribadi.<id>`, isi objek JSON ≤ 8 MB, cek versi |
| `buat_kode_pasang` / `pakai_kode_pasang` | Anggota / akun yang masuk | Kode acak 64 huruf, sekali pakai, 5 menit, maks. 5 aktif |
| `lapor_perangkat`, `cabut_perangkat`, `hapus_catatan_perangkat` | Anggota rumah | Panjang teks dibatasi |
| `obrolan`, `obrolan_baca`, `rumah_profil` | Anggota rumah (RLS) | Waktu dari jam server, panjang teks dibatasi |
| `obrolan_reaksi` | Anggota rumah (RLS) | Pesan yang diberi reaksi harus di rumah yang sama |
| `obrolan_media`, Storage `obrolan` | Anggota rumah | Folder = id rumah, nama berkas rapi, 3 MB, terenkripsi, kuota |
| `media_*` | Anggota rumah | Tertutup untuk yang belum masuk |
| `notif_vapid`, `notif_simpan`, `notif_hapus` | Anggota rumah | Endpoint harus `https://`, jadwal ≤ 200, teks dipotong |
| `notif_ambil`, `notif_simpan_vapid`, `notif_hapus_langganan` | Edge Function | Rahasia cron 64 huruf |
| `pin_cadangan_simpan` / `_hapus` | Anggota rumah | Email valid |
| `pin_cadangan_ambil` | Sesi yang baru masuk dengan kode email (≤ 15 menit) | Email harus sama dengan yang terdaftar |
| Realtime `dompet-kita-<rumah>` | Anggota rumah (channel privat, 3.0.1) | Policy di `realtime.messages` |

### 6b. Pembatas laju (rate limit), sejak 3.0.1

- Semua permintaan tulis ke API data lewat `privat.cek_permintaan()` sebelum diproses. Batas umum 600 per 5 menit per akun; endpoint sensitif punya batas sendiri (daftar lengkap di [SPEC.md](SPEC.md) bagian 12). Kelebihan dijawab **HTTP 429**.
- Unggah media Obrolan: maks. 60 berkas per 10 menit dan 800 MB per Dompet Kita.
- Edge Function `kirim-notif`: maks. 30 panggilan per menit, rahasia yang formatnya salah langsung ditolak.
- Login, kode email, dan token diatur oleh **Supabase Auth Rate Limits** (dashboard).
- Batasan: permintaan baca (GET) tidak bisa dihitung di database. Pengamannya RLS (yang terbaca hanya data rumah sendiri) dan batas platform Supabase. Untuk yang belum masuk, hitungan memakai alamat IP dari header `x-forwarded-for` yang bisa dipalsukan; karena itu fungsi tanpa login juga punya batas total.

### 6c. Lain-lain

- `simpan_brankas` memakai cek versi agar perangkat tidak saling menimpa.
- Perangkat QR yang dicabut langsung kehilangan akses.
- Tidak ada SQL dinamis (`EXECUTE`) di fungsi mana pun; semua nilai masuk sebagai parameter, jadi **tidak bisa disisipi SQL**. Aplikasi memanggil API dengan JSON dan `encodeURIComponent` untuk filter.

### 6d. Perlindungan di browser (XSS)

- **Content-Security-Policy**: hanya skrip aplikasi ini (dikenali dari hash-nya) yang boleh jalan. Skrip sisipan, `onerror`, `javascript:`, `<object>`, dan `<iframe>` ditolak browser. Koneksi keluar hanya ke Supabase project ini, Open-Meteo, dan BigDataCloud.
- Semua teks bebas di-esc saat tampil. Isian struktur (id, warna, avatar, negara, gambar mini) dari sinkron, backup, atau pesan pasangan dirapikan dulu.
- Diuji otomatis (test39): seluruh data diisi muatan XSS lalu 18 halaman dan modal ubahnya dibuka; tidak ada HTML yang tersisip dan tidak ada skrip yang jalan.

## 7. Layanan pihak ketiga

| Layanan | Dikirim | Kapan |
|---|---|---|
| Open-Meteo | Koordinat kasar atau nama kota | Setelah fitur cuaca diizinkan |
| BigDataCloud | Koordinat untuk mendapat nama kota | Setelah lokasi diizinkan |
| Google (OAuth) | Proses login | Saat memilih Masuk dengan Google |
| Layanan push browser (Google/Apple/Mozilla) | Notifikasi terenkripsi Web Push | Saat notifikasi aktif |

Tidak ada iklan, analitik, atau pelacak.

## 8. Batasan yang diketahui

- **PIN 6 angka bisa ditebak secara offline oleh anggota rumah.** Pasangan (atau siapa pun yang memegang akses database) bisa membaca `meta` yang berisi kunci terbungkus PIN. Dengan perangkat keras yang kuat, 1 juta kemungkinan PIN bisa dicoba di luar aplikasi dalam hitungan menit sampai jam. Untuk data yang benar-benar pribadi dari pasangan, rencana perbaikan: PIN lebih panjang / kata sandi opsional, atau kunci pribadi tidak disimpan di server. Belum diubah di 3.0.1.
- Anggota rumah bisa menimpa brankas profil lain (tidak bisa membacanya). Server tidak tahu profil mana milik akun mana karena profil hanya ada di dalam data terenkripsi.

## 9. Daftar periksa berkala

- [ ] 2FA aktif di GitHub dan Supabase.
- [ ] Tidak ada rahasia di repo (cari kata `service_role`, `secret`, `password`).
- [ ] Backup file dibuat setidaknya sebulan sekali dan disimpan di tempat aman.
- [ ] Daftar perangkat di Pengaturan → Sinkron dicek; cabut perangkat yang tidak dikenal.
- [ ] Supabase **Advisors → Security Advisor** tidak menunjukkan peringatan merah.
- [ ] SQL terbaru (bagian 9) sudah dijalankan dan Edge Function `kirim-notif` memakai kode terbaru.
