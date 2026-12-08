# SPEC · Spesifikasi teknis Dompet Kita 3.0.1

## 1. Arsitektur

```
Perangkat (browser)                                   Supabase (opsional)
┌─────────────────────────────────────────┐          ┌──────────────────────────────┐
│ index.html (UI + logika + maskot)       │  HTTPS   │ Auth (Google, anonim/QR, OTP)│
│  ├ localStorage  : meta, brankas, setel │ ───────► │ Postgres: brankas, obrolan,  │
│  ├ IndexedDB     : foto struk, media    │          │   perangkat, notif, ...      │
│  ├ Web Crypto    : AES-GCM, PBKDF2      │ ◄─────── │ Realtime (WebSocket obrolan) │
│  └ sw.js         : cache offline, push  │          │ Storage: bucket "obrolan"    │
└─────────────────────────────────────────┘          │ Edge Function: kirim-notif   │
                                                      │ pg_cron: tiap 5 menit        │
                                                      └──────────────────────────────┘
```

- **Satu file:** semua HTML, CSS, dan JavaScript ada di `index.html`, tanpa framework dan tanpa pustaka luar. Gambar maskot (SVG) dan kamus bahasa Inggris disisipkan saat build.
- **Offline dulu:** semua fitur keuangan jalan tanpa internet. Supabase hanya untuk sinkron, obrolan, notifikasi saat aplikasi tertutup, dan lupa PIN lewat Gmail.
- **Layanan pihak ketiga (opsional, setelah diizinkan):** Open-Meteo (cuaca dan pencarian kota), BigDataCloud (nama kota dari lokasi). Yang dikirim hanya koordinat atau nama kota, bukan data keuangan.

## 2. Penyimpanan lokal

Awalan semua kunci: `dompetKita.`

| Kunci | Isi | Terenkripsi |
|---|---|---|
| `meta` | Daftar profil di perangkat: nama, avatar, salt, kunci terbungkus, data pemulihan | Sebagian (kunci terbungkus) |
| `brankas.<idProfil>` | Data pribadi satu orang | Ya (DEK orang itu) |
| `brankas.bersama` | Data bersama | Ya (kunci Bersama) |
| `awan`, `awan.dasar`, `awan.niat` | Sesi Supabase, id rumah, versi terakhir sinkron | Tidak |
| `pemilik` | Id profil pemilik perangkat (tidak ikut sinkron) | Tidak |
| `blokir.<id>` | Hitungan salah PIN | Tidak |
| `bio.<id>` | Pembungkus kunci untuk sidik jari / wajah | Ya (kunci dari WebAuthn) |
| `tema`, `bahasa`, `animasi`, `bunyi`, `sembunyi`, `cuaca*`, `lokasi*`, `notif`, `push.<id>` | Setelan perangkat | Tidak |
| `ingat.<id>`, `ingatInv.<id>`, `jadwal.<id>` | Salinan jadwal pengingat untuk notifikasi | Tidak (hanya waktu dan teks umum) |

IndexedDB:
- `dompetKita` → store `foto`: foto struk terenkripsi (AES-GCM, DEK).
- `dompetKitaMedia`: cache media Obrolan yang sudah diunduh.

Struktur lengkap ada di [ERD.md](ERD.md).

## 3. Enkripsi

Semua memakai Web Crypto bawaan browser.

| Bagian | Algoritma |
|---|---|
| Kunci dari PIN (KEK) | PBKDF2-SHA-256, 600.000 iterasi, salt 16 byte acak per profil |
| Kunci data pribadi (DEK) | AES-GCM 256 bit, acak per profil |
| Kunci Bersama | AES-GCM 256 bit, satu per rumah, dimiliki kedua orang |
| Enkripsi data | AES-GCM, IV 12 byte acak setiap simpan |

Alur:
1. Saat daftar: buat DEK acak; kunci Bersama dibuat pengguna pertama (pasangan menerimanya lewat undangan).
2. PIN → PBKDF2 → KEK. KEK membungkus DEK dan kunci Bersama, hasilnya disimpan di `meta.pengguna[i].dek` dan `.bersama`.
3. Saat masuk: PIN → KEK → buka DEK dan kunci Bersama (gagal membuka = PIN salah). Kunci hanya hidup di memori selama sesi.
4. Salah PIN 5 kali → blokir sementara 30 detik, berlipat dua tiap salah berikutnya, paling lama 15 menit.
5. Kunci otomatis setelah tidak aktif (bawaan 5 menit, bisa 1–30 menit).

### Pemulihan PIN

Setiap cara membungkus **DEK dan kunci Bersama** dengan kunci lain:

| Cara | Kunci pembungkus | Disimpan di |
|---|---|---|
| Kode pemulihan (wajib) | PBKDF2 dari kode 20 karakter (600.000 iterasi) | `meta.pengguna[i].pulih.kode` (ikut sinkron) |
| Pertanyaan keamanan | PBKDF2 dari gabungan 3 jawaban yang dinormalkan (huruf besar-kecil, spasi, tanda baca diabaikan) | `pulih.tanya`, beserta daftar pertanyaannya (ikut sinkron) |
| Sidik jari / wajah | WebAuthn PRF → HKDF-SHA-256 → AES-GCM | localStorage `bio.<id>` (hanya di perangkat itu, tidak ikut sinkron) |
| Kode lewat Gmail | Kunci acak 32 byte (R) yang disimpan di server, tabel `pin_cadangan` | `pulih.gmail` (ikut sinkron) |

Setelah pulih, pengguna membuat PIN baru (diketik dua kali) dan semua pembungkus diperbarui. Untuk cara Gmail, R diganti baru setelah dipakai.

Cara Gmail:
1. Aplikasi meminta kode 6 angka ke email terdaftar (Supabase Auth OTP, berlaku 5 menit).
2. Setelah kode benar, sesi baru memanggil `pin_cadangan_ambil`. Fungsi ini hanya menyerahkan R kalau email di token sama dan login OTP terjadi kurang dari 15 menit sebelumnya.
3. R membuka DEK dan kunci Bersama, lalu pengguna membuat PIN baru.

Aktif otomatis (sejak 2.3.0) untuk pemilik perangkat yang tersambung lewat Google. Perangkat yang bergabung lewat QR diminta mengisi email sekali. Lihat catatan keamanan di [KEAMANAN.md](KEAMANAN.md).

## 4. Sinkron antarperangkat

- **Rumah** = satu Dompet Kita. **Anggota** = akun login (Google atau perangkat QR anonim) yang boleh membuka rumah.
- Data disimpan di tabel `brankas` per kunci: `meta`, `bersama`, `pribadi.<idProfil>`. Isi `bersama` dan `pribadi.*` adalah teks terenkripsi; `meta` berisi kunci yang sudah terbungkus.
- **Tulis:** `simpan_brankas(rumah, kunci, isi, versi_lama)` dengan cek versi. Kalau versi server berbeda, aplikasi mengambil versi server lalu menggabungkan.
- **Gabung tiga arah:** dasar (terakhir sinkron) + lokal + server, per item dengan id. Untuk data terenkripsi, gabungan dilakukan setelah didekripsi di perangkat, jadi hanya bisa dilakukan saat profil terkait sedang terbuka.
- **Kapan:** setelah data berubah (ditunda singkat), setiap 30 detik saat aplikasi terlihat, dan saat aplikasi dibuka.
- **Bergabung:**
  - Google: masuk dengan Google, lalu `buat_rumah` (pertama kali) atau undangan.
  - QR / link undangan: `buat_kode_pasang` di perangkat lama (berlaku 5 menit) → perangkat baru masuk anonim → `pakai_kode_pasang`.
- **Perangkat:** setiap perangkat melapor ke `lapor_perangkat` (label, kota). Perangkat bisa dicabut; perangkat QR yang dicabut langsung kehilangan keanggotaan.
- **Pemilik perangkat (2.3.0):** layar masuk hanya menampilkan pemilik bila tersambung sinkron. Perangkat lama berisi dua profil tanpa sinkron tetap menampilkan pilihan profil.

## 5. Obrolan

- Pesan dienkripsi dengan kunci Bersama sebelum dikirim ke tabel `obrolan`. Reaksi juga terenkripsi (`obrolan_reaksi`).
- Foto dan voice note dienkripsi di perangkat lalu diunggah ke Storage `obrolan/<rumah>/<id>` (maks. 3 MB). Foto kedaluwarsa 3 bulan, atau 15 hari setelah disimpan ke galeri; voice note tidak kedaluwarsa.
- Pembaruan langsung lewat Supabase Realtime (WebSocket), dengan ambil ulang berkala sebagai cadangan.
- Notifikasi "pesan baru" dibuat trigger database, isinya umum (nama panggilan pengirim saja), paling sering satu per 2 menit.

## 6. Notifikasi saat aplikasi tertutup

- Web Push dengan kunci VAPID yang dibuat sendiri oleh Edge Function `kirim-notif` dan disimpan di tabel `notif_kunci`.
- Aplikasi mengirim jadwal (waktu, judul, teks umum seperti "Ada 2 tagihan besok") lewat `notif_simpan`. Nama tagihan dan nominal tidak dikirim.
- `pg_cron` memanggil `kirim-notif` setiap 5 menit dengan rahasia cron; fungsi mengambil jadwal yang jatuh tempo lewat `notif_ambil` dan mengirimnya. Langganan yang sudah tidak berlaku dihapus.

## 7. Tampilan

- Pedoman lengkap: [DESIGN.md](../DESIGN.md).
- Satu halaman, dirender ulang dari state (`render()`), aksi lewat atribut `data-aksi`.
- HP: navigasi bawah + menu "Lainnya". Laptop (≥ 900 px): menu samping berkelompok, kartu dua kolom tanpa celah.
- Warna per fitur lewat atribut `data-fitur` dan variabel CSS `--aksen`.
- Mode gelap, animasi bisa dimatikan, gerak dikurangi mengikuti sistem.

## 8. Bahasa

- Teks ditulis dalam bahasa Indonesia di kode. Bahasa Inggris diterapkan saat tampil oleh penerjemah DOM: kamus kalimat utuh, pola untuk teks dinamis (angka, nama), dan potongan kata. `MutationObserver` menerjemahkan elemen baru.
- Teks milik pengguna diberi `translate="no"`.
- Format angka, tanggal, dan mata uang mengikuti `id-ID` atau `en-GB`.

## 9. PWA

- `manifest.webmanifest`: ikon, warna, pintasan (catat transaksi, dll.), dan share target untuk menerima gambar struk dari aplikasi lain (Android).
- `sw.js`: cache inti aplikasi (versi berdasarkan isi file), halaman diambil dari jaringan dulu lalu cadangan dari cache; menerima Web Push dan membuka aplikasi saat notifikasi diketuk.

## 10. Backup

- File JSON `DompetKita-backup-<tanggal>.json`: `meta`, `bersama`, semua `brankas`, dan (opsional) foto, semuanya **tetap terenkripsi** seperti di perangkat.
- Memulihkan backup butuh PIN (atau cara pemulihan) profil yang ada di dalamnya.

## 11. Ekspor laporan

- Excel (.xlsx) dibuat langsung di browser tanpa pustaka luar.
- PDF lewat jendela cetak browser dengan tata letak khusus cetak (kop "Disusun oleh Bee-bee").

## 12. Pengamanan (3.0.1)

**Di browser**
- **Content-Security-Policy** (meta tag, dibuat saat build): `script-src` hanya hash SHA-256 skrip aplikasi, tanpa `unsafe-inline`; `connect-src` hanya Supabase project ini, Open-Meteo, dan BigDataCloud; `object-src`, `frame-src`, `base-uri` dikunci. Skrip sisipan atau atribut `onerror` dari data mana pun tidak dijalankan browser.
- **Teks bebas** (nama, catatan, judul, dll.) selalu lewat `esc()` saat masuk HTML.
- **`rapikanAman()`**: data yang masuk dari luar perangkat (sinkron, backup, isi pesan dari pasangan, `meta` di server) dirapikan dulu: `id`/`…Id`/`…Oleh` hanya `[A-Za-z0-9_.:-]`, `warna` harus warna CSS sederhana, `avatar` harus maskot yang dikenal, `negara` dua huruf, `thumb` hanya `data:image/…;base64` atau `blob:`.
- Emoji reaksi dipotong 16 karakter dan di-esc; siaran realtime dengan isi tidak wajar diabaikan.
- Respons HTTP 429 dari Supabase ditampilkan sebagai pesan ramah; sinkron mencoba lagi pada putaran berikutnya.

**Di server (SQL 9)**
- `privat.cek_permintaan()` dijalankan PostgREST sebelum setiap permintaan (`pgrst.db_pre_request`). Permintaan tulis (POST/PATCH/PUT/DELETE) dihitung per akun (`sub` di JWT) atau per IP untuk yang belum masuk:

| Endpoint | Batas |
|---|---|
| Semua permintaan tulis (semua aplikasi di project) | 600 / 5 menit |
| `rpc/buat_rumah` | 10 / jam |
| `rpc/buat_kode_pasang` | 20 / 10 menit (dan maks. 5 kode aktif) |
| `rpc/pakai_kode_pasang` | 10 / 10 menit |
| `rpc/pin_cadangan_ambil` | 10 / 15 menit |
| `rpc/pin_cadangan_simpan`, `rpc/pin_cadangan_hapus` | 20 / jam |
| `rpc/cabut_perangkat`, `rpc/hapus_catatan_perangkat` | 30 / 10 menit |
| `rpc/notif_simpan`, `rpc/media_simpan_galeri` | 120 / 10 menit |
| tabel `obrolan`, `obrolan_reaksi` | 120 / menit |
| tabel `obrolan_media` | 60 / 10 menit |
| `rpc/notif_ambil`, `notif_simpan_vapid`, `notif_hapus_langganan` | 60 / menit per IP, 300 / menit total |
| Unggah ke Storage `obrolan` | 60 berkas / 10 menit, total 800 MB per rumah (lewat policy) |
| Edge Function `kirim-notif` | 30 / menit per instance |
| Supabase Auth (email, OTP, token, anonim) | Bawaan Supabase, diatur di dashboard (lihat PANDUAN) |

- Permintaan baca (GET) tidak bisa dihitung di database karena transaksinya read-only; dibatasi RLS (hanya data rumah sendiri) dan batas platform Supabase.

