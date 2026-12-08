# Dompet Kita

Aplikasi pencatat keuangan pribadi dan berdua (pasangan), berbentuk PWA satu file. Data dikunci dengan PIN di perangkat, dan bisa disinkronkan antarperangkat lewat Supabase dalam keadaan terenkripsi.

- Alamat: https://babykokoro.github.io/dompet-kita/
- Versi: 3.0.1
- Bahasa tampilan: Indonesia dan Inggris

## Isi repo

| Berkas / folder | Isi |
|---|---|
| `index.html` | Seluruh aplikasi (HTML, CSS, JavaScript) dalam satu file, termasuk gambar maskot dan kamus terjemahan |
| `manifest.webmanifest` | Identitas PWA: nama, ikon, warna, pintasan, berbagi gambar ke aplikasi |
| `sw.js` | Service worker: menyimpan aplikasi untuk dipakai tanpa internet |
| `icons/` | Ikon aplikasi |
| `suara/` | Bunyi "kaching" saat mencatat |
| `DESIGN.md` | Pedoman tampilan (warna per fitur, komponen, aturan tanpa celah) |
| `docs/` | Dokumen pendukung (lihat di bawah) |

## Dokumen pendukung (`docs/`)

| Dokumen | Isi |
|---|---|
| [PRD.md](docs/PRD.md) | Tujuan produk, pengguna, daftar fitur, batasan |
| [SPEC.md](docs/SPEC.md) | Spesifikasi teknis: arsitektur, penyimpanan, enkripsi, sinkron, notifikasi, terjemahan |
| [ERD.md](docs/ERD.md) | Struktur data lokal dan tabel Supabase beserta relasinya |
| [ALUR.md](docs/ALUR.md) | Diagram alir sistem dan diagram alir pengguna |
| [KEAMANAN.md](docs/KEAMANAN.md) | Apa yang dienkripsi, apa yang terlihat server, aturan rahasia |
| [CHANGELOG.md](docs/CHANGELOG.md) | Riwayat versi |
| [PANDUAN-SUPABASE.md](docs/PANDUAN-SUPABASE.md) | Langkah menyiapkan Supabase dari nol |
| [skema-lengkap.sql](docs/skema-lengkap.sql) | Seluruh SQL Supabase dalam satu file (bagian 1–9) |
| [skema-9-keamanan.sql](docs/skema-9-keamanan.sql) | Tambahan 3.0.1 saja: rate limit, izin lebih ketat, realtime privat |
| [kirim-notif/index.ts](docs/kirim-notif/index.ts) | Kode Edge Function notifikasi (tanpa rahasia) |

## Cara memasang (GitHub Pages)

1. Unduh ZIP rilis, lalu ekstrak.
2. Di repo GitHub `dompet-kita`: **Add file → Upload files**, seret semua isi ZIP (termasuk folder `icons`, `suara`, dan `docs`), lalu **Commit changes**.
3. Pertama kali saja: **Settings → Pages → Source: Deploy from a branch → Branch: main / (root) → Save**.
4. Tunggu 1–2 menit, lalu buka alamat aplikasi. Perangkat yang sudah memasang aplikasi akan memperbarui sendiri (service worker memakai nomor versi berbasis isi file).

## Supabase

Sinkron antarperangkat, obrolan, notifikasi tagihan, dan lupa PIN lewat Gmail memakai Supabase. Aplikasi tetap bisa dipakai penuh tanpa Supabase di satu perangkat.

- Menyiapkan dari nol: ikuti [PANDUAN-SUPABASE.md](docs/PANDUAN-SUPABASE.md), lalu jalankan [skema-lengkap.sql](docs/skema-lengkap.sql).
- Yang tertanam di aplikasi hanya alamat project dan **publishable key** (aman untuk publik). Rahasia lain tidak pernah masuk repo (lihat [KEAMANAN.md](docs/KEAMANAN.md)).

## Cara mengembangkan

- `index.html` di repo adalah hasil rakitan. Sumber kerjanya (`src.html`), skrip build (menyisipkan gambar maskot, kamus bahasa Inggris, logo, bunyi, dan `DESIGN.md`), serta uji otomatis saat ini disimpan di ruang kerja pengembangan, belum di repo.
- Setiap rilis diuji dengan uji otomatis berbasis Playwright: alur daftar, masuk, transaksi, sinkron dengan Supabase tiruan, obrolan, lupa PIN, tampilan HP dan laptop, bahasa Inggris, dan pemeriksaan celah kosong di laptop.
- Kalau sumber kerja hilang, `index.html` tetap bisa diubah langsung karena berisi seluruh aplikasi.
- Ikuti [DESIGN.md](DESIGN.md) untuk setiap perubahan tampilan.
