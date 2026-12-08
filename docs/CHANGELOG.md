# CHANGELOG · Dompet Kita

Format versi: `besar.fitur.perbaikan`. Kolom **SQL** menandai rilis yang butuh SQL baru di Supabase.

## 3.0.1 · Pengamanan · SQL 9
- **Pembatas laju (rate limit)** di server untuk semua permintaan tulis: 600 per 5 menit per akun, dan lebih ketat untuk endpoint sensitif (buat Dompet Kita, kode QR, lupa PIN lewat Gmail, cabut perangkat, Obrolan). Kelebihan dijawab HTTP 429; aplikasi menampilkan pesan "coba lagi sebentar lagi".
- **Unggah media Obrolan** dibatasi 60 berkas per 10 menit dan total 800 MB per Dompet Kita (meteran ikut 800 MB).
- **Izin server lebih ketat:** brankas hanya menerima kunci yang dikenal (`meta`, `bersama`, `pribadi.<id>`) dengan ukuran wajar dan tidak bisa dihapus langsung lewat API; anggota tidak bisa mengeluarkan anggota lain lewat hapus langsung; reaksi hanya untuk pesan di Dompet Kita yang sama; fungsi media tertutup untuk yang belum masuk; kode QR aktif maks. 5; panjang teks dibatasi.
- **Realtime privat:** sinyal "sedang mengetik" dan "sudah dibaca" hanya bisa diterima dan dikirim anggota Dompet Kita yang sama.
- **Content-Security-Policy:** hanya skrip aplikasi ini yang boleh jalan, koneksi hanya ke Supabase project ini dan layanan cuaca.
- **Tahan XSS:** data dari pasangan, server, atau file backup dirapikan sebelum tampil (id, warna, avatar, negara, gambar mini); emoji reaksi dan siaran realtime diperiksa.
- **Edge Function `kirim-notif`:** menolak rahasia yang formatnya salah tanpa menyentuh database, batas 30 panggilan per menit, pesan error internal tidak dikirim balik.

## 3.0.0 · Tampilan baru (Desember 2026)
- **Beranda ringkas:** ringkasan; kartu info penting (tagihan jatuh tempo, Owi, Croc malam hari, Snaily, Garu, Kilas Balik, Lupi, Alpha); kartu info santai yang bergeser tiap 8 detik (cuaca 2 maskot, Kata Piggy, streak Jago, hari hemat Croc, Bersama Dompet Kita, kilas minggu ini); Transaksi terbaru | Pembagian per kategori; Hari jadi kita memanjang; Eli | Jamal; **Atur Beranda** untuk kartu tambahan.
- **Warna per fitur** dari maskot (8 keluarga warna), kartu ikut warna fiturnya. Pedoman di `DESIGN.md`.
- **Catat cepat** pindah ke atas form tombol +.
- **Tanpa celah kosong di laptop:** Bersama, Lencana (kartu ringkasan grup), Laporan (panel Owi di samping kalender), Geng maskot 5 per baris, avatar 11 per baris, grid kartu seimbang.
- **Laptop:** layar pendaftaran dua kolom, menu samping berkelompok.
- **Pengaturan** ditata ulang; kartu versi di bawah dekat Zona bahaya.
- Kartu Eli: "Kebiasaan baik 7 hari terakhir".
- Maskot yang dulu tidak punya tempat: Bee-bee (ekspor Excel/PDF, kop PDF), Slo (menemani saat memuat), Brownie (kartu Pemasukan).
- Dokumen pendukung di `docs/`.

## 2.3.0 · Satu perangkat untuk satu orang
- Pasangan tidak lagi masuk di perangkat yang sama; bergabung dari HP-nya sendiri lewat link atau QR.
- Pemilik perangkat: layar masuk hanya menampilkan pemilik saat tersambung sinkron; perangkat lama ditanya sekali "Perangkat ini milik siapa?".
- Langkah daftar ke-5 "Ajak pasangan" (boleh dilewati).
- Lupa PIN lewat Gmail aktif otomatis untuk pemilik yang tersambung lewat Google.
- Teks masa berlaku kode email menjadi 5 menit.

## 2.2.0 · Lupa PIN lewat Gmail · SQL 8
- Kode 6 angka ke email (Supabase Auth OTP, SMTP Gmail), lalu langsung membuat PIN baru.
- Tabel `pin_cadangan` dan fungsi `pin_cadangan_simpan / _hapus / _ambil`.

## 2.1.1 · Perbaikan gulir
- Halaman baru selalu dibuka dari atas.
- Layar masuk laptop: jam dan cuaca di samping logo.

## 2.1.0 · Revisi pengguna
- Kolom nominal dengan pemisah ribuan otomatis dan kalkulator (+ − × ÷).
- Jam pada transaksi, tombol Simpan menempel, pesan salah di bawah kolom.
- Langkah awal setelah daftar (kode pemulihan, saldo awal, pasangan).
- Bunyi kaching saat mencatat dan saat pesan masuk.
- Layar masuk HP muat satu layar; berbagai perbaikan lencana, cuaca, lokasi, grafik laporan.

## 2.0.0 · Bahasa Inggris · SQL 7
- Seluruh aplikasi bisa dipakai dalam bahasa Inggris.
- Reaksi pesan Obrolan (terenkripsi).
- Nama panggilan pengirim di notifikasi obrolan; bahasa notifikasi per perangkat.

## 1.x (ringkas)

Rincian versi 1.x tidak lagi tersedia lengkap. Yang tercatat:

| Versi | Perubahan utama | SQL |
|---|---|---|
| 1.8.0 | Foto dan voice note di Obrolan (terenkripsi, bucket privat) | SQL 6 |
| 1.6.x | Penyegaran layar masuk (jam & waktu), animasi riak air | – |
| 1.5.x | Obrolan dengan pasangan (Boo), notifikasi pesan baru; animasi maskot | SQL 5 |
| 1.4.3 | Notifikasi tagihan saat aplikasi tertutup (Web Push, Edge Function `kirim-notif`, pg_cron) | SQL 4 |
| 1.4.1 | Lokasi (kota) perangkat di daftar perangkat | SQL 3 |
| 1.4.x | Daftar perangkat dan cabut akses perangkat | SQL 2 |
| < 1.4 | Fondasi: pencatatan, dompet, anggaran, tabungan, laporan, PIN & enkripsi, sinkron terenkripsi lewat Supabase (rumah, anggota, brankas, kode QR) | SQL 1 |
