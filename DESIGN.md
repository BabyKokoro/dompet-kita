# DESIGN.md · Dompet Kita 3.0.0

Pedoman tampilan Dompet Kita. Semua perubahan tampilan mengikuti aturan di sini supaya setiap layar terasa satu keluarga.

## 1. Prinsip

1. **Hangat dan tenang.** Dasar warna cokelat susu, sudut membulat, maskot sebagai teman, bukan hiasan.
2. **Warna punya arti.** Setiap fitur memakai satu keluarga warna dari maskotnya. Hijau dan merah hanya untuk uang masuk dan keluar.
3. **Tanpa celah kosong.** Di laptop tidak boleh ada lubang di samping atau di bawah kartu (lihat bagian 5).
4. **Yang penting tidak boleh terlewat.** Pengumuman yang butuh tindakan tidak ikut bergantian otomatis.
5. **Setiap maskot punya tempat tetap.** Tidak ada maskot yang hanya muncul di toast atau kartu yang bisa disembunyikan.

## 2. Warna

### Dasar

| Token | Terang | Gelap | Dipakai untuk |
|---|---|---|---|
| `--bg` | #F7EFE6 | #1F1612 | Latar halaman |
| `--surface` | #FFFBF6 | #2B201A | Kartu |
| `--primary` | #8B5E43 | #D9A77C | Tombol utama, menu aktif |
| `--green` | #3F6B3A | #94C98C | Uang masuk (khusus) |
| `--red` | #A6452F | #EE937E | Uang keluar (khusus) |

### Keluarga warna fitur

Teks di atas warna aksen: putih di mode terang, cokelat tua `#24170F` di mode gelap (`--on-aksen`). Warna mode terang sengaja lebih gelap supaya kontras teks putih tetap terbaca.

| Keluarga | Token | Terang | Gelap | Fitur |
|---|---|---|---|---|
| Cokelat susu | `--f-cokelat` | #8B5E43 | #D9A77C | Beranda, Pengaturan, Geng maskot |
| Karamel | `--f-karamel` | #A8652B | #E8A86E | Transaksi, Catat cepat, Dompet |
| Madu | `--f-madu` | #9C7400 | #F2C14E | Anggaran, Tabungan, Tantangan Roo, Lencana, Kilas Balik |
| Langit | `--f-langit` | #2F74AA | #8EC1E6 | Dana darurat, Cuaca, Aset & kekayaan |
| Daun | `--f-daun` | #22795F | #7FCBAE | Utang-piutang, Hari hemat, Daftar keinginan, Zakat & doa |
| Jeruk | `--f-jeruk` | #C8481F | #FF8A65 | Tagihan rutin, Laporan & cetak, Pemulihan PIN |
| Mawar | `--f-mawar` | #C0466F | #F29BB7 | Bersama, Obrolan, Bagi tagihan, Hari jadi |
| Lavender | `--f-lavender` | #6A64A8 | #B7B2E8 | Kutipan Eli, Kode lewat Gmail |

Karamel dan Jeruk sengaja dibuat berjauhan: Karamel cokelat keemasan, Jeruk oranye-koral.

### Cara memakai

- Halaman: `<main data-fitur="...">` diisi otomatis dari `FITUR_HAL`. Judul halaman mendapat garis aksen, kartu "Kata ..." ikut berwarna.
- Kartu: tambahkan `data-fitur="..."` dan salah satu gaya:
  - `k-penuh`: seluruh kartu berwarna lembut (gradasi aksen 22% → 7%). Untuk kartu penting atau berkarakter (info penting, Hari jadi, Eli, Jamal).
  - `k-aksen`: kartu biasa, aksen di lingkar maskot, garis di bawah judul, tombol utama, dan tautan.
- Kartu mengikuti warna **fiturnya**, bukan warna bebas per kartu.

## 3. Huruf, jarak, sudut

- Judul: `--font-head`. Isi: `--font-body`. Ukuran isi 14–16 px, keterangan 12–13 px.
- Jarak antarkartu 16 px (HP 12–16 px). Padding kartu 18–24 px.
- Sudut: `--r-lg` kartu, `--r-md` kotak dalam kartu, `--r-sm` menu.
- Angka besar (saldo, hitung mundur) memakai font judul.

## 4. Komponen

| Komponen | Kelas | Catatan |
|---|---|---|
| Kartu info penting | `.korsel.info-penting.k-penuh` | Tidak bergeser sendiri. Titik di bawah kalau lebih dari satu. |
| Kartu info santai | `.korsel.info-santai.k-aksen` | Bergeser tiap 8 detik, berhenti 12 detik setelah disentuh, saat ada pertanyaan, atau saat animasi dimatikan (Pengaturan atau sistem). Bisa digeser dengan jari. |
| Baris dua kartu | `.b-baris` | Dua kolom sama tinggi di laptop, satu kolom di HP. |
| Susunan rapat | `.rapat` | Kartu pilihan Beranda masuk ke kolom yang lebih pendek. |
| Kartu memanjang | `.hj-panjang` | Tiga bagian di laptop (kiri, tengah, kanan), bertumpuk di HP. |
| Layar pendaftaran | `.setup2` | Laptop: kiri penjelasan + langkah, kanan isian. HP: satu kolom. |
| Kartu kosong | `kosongKartu(maskot, judul, isi, tombol)` | Selalu dengan maskot dan satu tombol tindakan. |

## 5. Aturan tanpa celah (laptop)

1. Dua kartu sejajar memakai `.b-baris` supaya sama tinggi. Isi yang lebih pendek ditata mengisi ruang (kutipan di tengah, tombol di bawah).
2. Kartu yang jumlahnya bebas memakai `.rapat` (dua kolom, masuk ke kolom terpendek).
3. Grid kartu sejenis harus seimbang:
   - `.ang-grid`: 2 kolom. Kartu ganjil terakhir selebar penuh; kalau punya riwayat, isinya jadi dua kolom.
   - `.dompet-grid`: 3 kolom. Empat kartu jadi 2 + 2, sisa dua kartu meregang.
   - `.lencana-grid`: 3 kolom. Petak sisa diisi kartu ringkasan grup dari Ducky.
   - `.geng-grid`: 5 kolom (55 maskot = 5 × 11). Avatar di Pengaturan 11 kolom (55 = 11 × 5).
4. Halaman yang memang berakhir lebih awal karena datanya sedikit tidak dihitung sebagai celah.

## 6. Susunan Beranda

1. Ringkasan: pemasukan (Brownie), pengeluaran, sisa uang.
2. Info penting (bila ada): tagihan jatuh tempo (Pipo, Kuku, Duri, Mang Kelo), Owi, Croc malam hari, Snaily, Garu, Kilas Balik (King), Lupi, Alpha.
3. Info santai: cuaca (2 maskot), Kata Piggy, streak (Jago), hari hemat (Croc), Bersama Dompet Kita (Gori), kilas minggu ini (Rubi).
4. Transaksi terbaru (kiri) | Pembagian per kategori (kanan).
5. Hari jadi kita (memanjang, kalau sudah tersambung dengan pasangan).
6. Kartu pilihan dari **Atur Beranda** (bawaan: Acara berjalan, Tantangan Roo, Kekayaan bersih; hanya tampil kalau ada isinya).
7. Semangat dari Eli | Doa dari Jamal.
8. Atur Beranda.

## 7. Maskot dan keluarga warnanya

Tempat tetap yang ditambahkan di 3.0.0:
- **Kilat**: chip Catat cepat di atas form tombol +.
- **Bee-bee**: di samping tombol Excel dan Cetak/PDF, kop PDF ("Disusun oleh Bee-bee"), judul file Excel.
- **Slo**: menemani saat memuat (membuka brankas, membuat profil) kalau lebih dari 0,35 detik.
- **Brownie**: kartu Pemasukan di Beranda.
- Maskot cuaca dan suhu (Mika, Doma, Embun, Hipo, Volt, Wallz, Yaya, Quoki, Iggy, Xeri) tampil bergantian sesuai cuaca.

| Maskot | Hewan | Tugas | Keluarga warna |
|---|---|---|---|
| Piggy | Celengan babi | Maskot utama dan saldo | Cokelat |
| Kenzo | Kucing oranye | Penjaga anggaran | Madu |
| Cici | Kelinci putih susu | Dompet dan tabungan bersama | Mawar |
| Niko | Panda | PIN dan kunci otomatis | Cokelat |
| Brownie | Beruang madu | Pemasukan | Karamel |
| Snowy | Beruang kutub | Dana darurat | Langit |
| Pipo | Penguin | Tagihan rutin dan pengingat | Jeruk |
| Piyik | Anak ayam | Tabungan impian | Madu |
| Rubi | Rubah | Grafik dan ringkasan bulanan | Jeruk |
| Tupi | Tupai | Transaksi harian | Karamel |
| Octo | Gurita | Dompet dan pindah saldo | Karamel |
| Kuku | Kura-kura | Utang-piutang | Daun |
| Owi | Burung hantu | Kalender pengeluaran dan jam | Cokelat |
| Mochi | Anak anjing | Pencarian dan filter | Cokelat |
| Froggy | Katak | Foto struk | Langit |
| Lala | Koala | Backup dan pulihkan | Cokelat |
| Bee-bee | Lebah | Ekspor Excel dan PDF | Jeruk |
| Raku | Rakun | Kalkulator nominal | Cokelat |
| Anty | Semut | Atur kategori | Cokelat |
| Otto | Berang-berang | Bagi tagihan | Mawar |
| Alpha | Alpaka | Pemandu dan tips | Cokelat |
| Slo | Kungkang | Layar memuat dan halaman kosong | Langit |
| Ducky | Bebek | Lencana pencapaian dan level | Madu |
| Jamal | Onta | Doa agar rezeki dan tabungan berkah | Daun |
| Eli | Gajah | Kata-kata penyemangat | Lavender |
| Zee | Zebra | Scan QR dan sinkron antarperangkat | Cokelat |
| Dova | Merpati pos | Alokasi gaji 50/30/20 | Lavender |
| Roo | Kanguru | Tantangan menabung | Madu |
| Snaily | Siput | Daftar keinginan dan tunda beli | Daun |
| Garu | Garuda | Investasi | Langit |
| Duri | Landak | BPJS dan jaminan sosial | Daun |
| Mang Kelo | Kelomang | Aset dan kekayaan bersih | Langit |
| Lingling | Trenggiling | Privasi dan sembunyikan saldo | Cokelat |
| Lumia | Kunang-kunang | Mode gelap | Cokelat |
| Lupi | Ikan mas koki | Lupa PIN dan pemulihan | Jeruk |
| Tarsi | Tarsius | Sidik jari dan Face ID | Cokelat |
| Boo | Burung beo | Obrolan dengan pasangan | Mawar |
| Gori | Gorila | Lama akun dan hari bersama Dompet Kita | Cokelat |
| Jago | Ayam jago | Streak login dan perisai streak | Madu |
| King | Singa | Pembawa acara Kilas Balik tahunan | Madu |
| Doli | Lumba-lumba | Catat transaksi lewat suara | Karamel |
| Croc | Buaya | Hari hemat dan batas belanja harian | Daun |
| Kilat | Cheetah | Catat cepat sekali ketuk | Karamel |
| Cantik | Kucing putih, pasangan Kenzo | Hari jadi pasangan dan tabungan kado rahasia | Mawar |
| Wallz | Walrus | Suhu dingin (19°C ke bawah) | Langit |
| Yaya | Yak | Suhu sejuk (20–24°C) | Langit |
| Quoki | Quokka | Suhu nyaman (25–29°C) | Langit |
| Iggy | Iguana | Suhu panas (30–33°C) | Langit |
| Xeri | Xerus (tupai tanah) | Suhu sangat panas (34°C ke atas) | Langit |
| Mika | Meerkat | Cuaca cerah | Langit |
| Doma | Domba | Cuaca berawan | Langit |
| Embun | Rusa | Cuaca berkabut | Langit |
| Hipo | Kuda nil | Cuaca hujan dan gerimis | Langit |
| Volt | Belut listrik | Cuaca badai petir | Langit |
| Utan | Orangutan | Pemandu bahasa (Indonesia / English) | Cokelat |

## 8. Aksesibilitas

- Kontras teks minimal 4,5 : 1. Kontras teks putih di atas aksen mode terang sekitar 4 : 1 atau lebih.
- Semua tombol bisa dijangkau keyboard; titik korsel punya label "Info n dari m".
- Animasi dan pergeseran otomatis berhenti kalau animasi dimatikan di Pengaturan atau sistem meminta gerak dikurangi (`prefers-reduced-motion`).
- Teks milik pengguna (nama, catatan) diberi `translate="no"` agar tidak ikut diterjemahkan.
