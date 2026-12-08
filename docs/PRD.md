# PRD · Dompet Kita

Dokumen kebutuhan produk. Dipakai sebagai patokan saat menilai ide fitur baru.

## 1. Latar belakang

Pasangan sering mengatur uang dengan cara campuran: sebagian uang pribadi, sebagian uang bersama (belanja rumah, tabungan berdua, tagihan). Aplikasi keuangan umum biasanya hanya untuk satu orang, atau mengharuskan data diserahkan ke server dalam bentuk yang bisa dibaca.

Dompet Kita dibuat untuk:
1. Mencatat keuangan pribadi dengan cepat dan menyenangkan.
2. Mengelola uang bersama dengan pasangan tanpa saling melihat data pribadi.
3. Menjaga privasi: data dikunci PIN di perangkat, server hanya menyimpan data terenkripsi.
4. Gratis dan bisa dipasang seperti aplikasi tanpa toko aplikasi.

## 2. Pengguna

| Pengguna | Kebutuhan utama |
|---|---|
| Pengguna utama (pembuat Dompet Kita di perangkatnya) | Mencatat pengeluaran dan pemasukan harian, anggaran, tabungan, laporan |
| Pasangan | Data pribadi sendiri dengan PIN sendiri, tapi berbagi dompet, tabungan, tagihan, dan obrolan |
| Perangkat tambahan milik orang yang sama | Membuka data yang sama di HP dan laptop |

Prinsip: **satu perangkat untuk satu orang** (sejak 2.3.0). Pasangan bergabung dari perangkatnya sendiri lewat undangan link atau QR.

## 3. Tujuan dan ukuran keberhasilan

| Tujuan | Ukuran |
|---|---|
| Mencatat secepat mungkin | Transaksi rutin tercatat dalam 1 ketukan (Catat cepat) atau di bawah 10 detik lewat form |
| Rutin mencatat | Streak harian, pengingat Owi, hari hemat Croc |
| Privasi | Server tidak bisa membaca transaksi, saldo, maupun isi obrolan |
| Tidak kehilangan data | Backup file, sinkron antarperangkat, 4 cara pemulihan PIN |
| Nyaman dipakai | Tampilan HP satu tangan, laptop tanpa ruang kosong, mode gelap, bahasa Indonesia dan Inggris |

## 4. Ruang lingkup fitur (3.0.1)

### Utama
- **Beranda:** ringkasan bulan ini; info penting (tagihan jatuh tempo, pengingat); info santai yang bergantian (cuaca, Kata Piggy, streak, hari hemat, kilas minggu); transaksi terbaru; pembagian per kategori; Hari jadi; kutipan Eli dan doa Jamal; Atur Beranda.
- **Transaksi:** pemasukan, pengeluaran, pindah dompet; kategori dan subkategori; jam; catatan; foto struk; kalkulator di kolom nominal; Catat cepat (favorit sekali ketuk); pencarian dan filter.
- **Dompet:** beberapa dompet (tunai, bank, e-wallet), saldo awal, mutasi.

### Keuangan
- **Anggaran** per kategori per bulan, termasuk anggaran acara.
- **Tabungan & investasi:** tabungan impian, dana darurat, investasi (update nilai mingguan), BPJS.
- **Aset & kekayaan bersih**, termasuk cicilan aset.
- **Utang-piutang** dengan jatuh tempo.
- **Tagihan rutin** dengan pengingat dan notifikasi.
- **Kalkulator zakat.**
- **Laporan:** grafik, kalender pengeluaran, perbandingan, ekspor Excel, cetak PDF.

### Berdua
- **Bersama:** dompet bersama, tabungan impian berdua, bagi tagihan, ringkasan yang dibagikan, Hari jadi dan kado rahasia.
- **Obrolan:** pesan, foto, voice note, reaksi, terenkripsi; notifikasi pesan baru.

### Seru-seruan
- Tantangan menabung (Roo), Daftar keinginan dengan masa tunggu (Snaily), Lencana & level, Kilas Balik tahunan, Geng maskot (55 maskot dengan tugas masing-masing).

### Akun dan keamanan
- Profil per orang dengan PIN 6 angka, kunci otomatis, blokir sementara setelah salah PIN.
- Pemulihan PIN: kode pemulihan 20 karakter (wajib saat daftar), pertanyaan keamanan, sidik jari / wajah (perangkat yang mendukung), kode lewat Gmail (aktif otomatis saat tersambung lewat Google).
- Sinkron antarperangkat lewat Google atau scan QR, daftar perangkat dan cabut akses.
- Backup dan pulihkan dari file.
- Pengamanan server dan browser (3.0.1): rate limit di setiap endpoint, izin dicek di server untuk setiap permintaan, RLS di semua tabel, realtime privat, Content-Security-Policy, tahan SQL injection dan XSS. Rincian di [KEAMANAN.md](KEAMANAN.md).

### Kenyamanan
- Mode terang / gelap / ikuti perangkat, animasi bisa dimatikan, sembunyikan nominal.
- Bahasa Indonesia dan Inggris.
- Pengingat mencatat, ringkasan mingguan, bunyi kaching.
- Cuaca dan lokasi (kota) opsional, hanya setelah diizinkan.

## 5. Batasan

- Berjalan di browser modern (Chrome, Edge, Safari, Firefox) sebagai PWA. Notifikasi di iPhone hanya setelah dipasang ke layar utama.
- Gratis: hosting GitHub Pages dan Supabase paket gratis (project bisa ter-pause kalau tidak aktif 1 minggu).
- Satu Dompet Kita berisi paling banyak dua orang.
- Data utama tersimpan di perangkat. Tanpa sinkron dan tanpa backup, data hilang kalau perangkat hilang.

## 6. Yang sengaja tidak dibuat

- Koneksi otomatis ke rekening bank atau e-wallet (risiko keamanan dan biaya).
- Server yang bisa membaca data keuangan (bertentangan dengan prinsip privasi).
- Lebih dari dua orang dalam satu Dompet Kita.
- Iklan dan pelacakan.

## 7. Ide ke depan (belum dijadwalkan)

- Penyeragaman semua form di luar form transaksi.
- Fitur "Garasi" (catatan kendaraan) atau integrasi dengan aplikasi catatan kendaraan terpisah.
- Menyimpan sumber kerja dan uji otomatis di repo.
