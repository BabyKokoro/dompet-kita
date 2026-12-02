# KEAMANAN · Dompet Kita 3.0.0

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

- Semua tabel memakai Row Level Security. Pengecekan keanggotaan lewat `anggota_dari(rumah)`.
- Tabel inti (`brankas`, `kode_pasang`, `perangkat`, `notif_*`, `pin_cadangan`) hanya bisa ditulis lewat fungsi `security definer` yang memeriksa keanggotaan dan memvalidasi isi.
- `simpan_brankas` memakai cek versi agar perangkat tidak saling menimpa.
- Kode QR sekali pakai, berlaku 5 menit. Perangkat QR yang dicabut langsung kehilangan akses.
- Pembuatan rumah baru hanya untuk akun Google (bukan akun anonim QR).
- Media obrolan di bucket privat, dibatasi per rumah, maks. 3 MB, hanya `application/octet-stream` (terenkripsi).

## 7. Layanan pihak ketiga

| Layanan | Dikirim | Kapan |
|---|---|---|
| Open-Meteo | Koordinat kasar atau nama kota | Setelah fitur cuaca diizinkan |
| BigDataCloud | Koordinat untuk mendapat nama kota | Setelah lokasi diizinkan |
| Google (OAuth) | Proses login | Saat memilih Masuk dengan Google |
| Layanan push browser (Google/Apple/Mozilla) | Notifikasi terenkripsi Web Push | Saat notifikasi aktif |

Tidak ada iklan, analitik, atau pelacak.

## 8. Daftar periksa berkala

- [ ] 2FA aktif di GitHub dan Supabase.
- [ ] Tidak ada rahasia di repo (cari kata `service_role`, `secret`, `password`).
- [ ] Backup file dibuat setidaknya sebulan sekali dan disimpan di tempat aman.
- [ ] Daftar perangkat di Pengaturan → Sinkron dicek; cabut perangkat yang tidak dikenal.
