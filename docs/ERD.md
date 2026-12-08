# ERD · Struktur data Dompet Kita 3.0.1

Data ada di dua tempat: **perangkat** (sumber utama) dan **Supabase** (salinan terenkripsi untuk sinkron, plus fitur yang butuh server).

## 1. Supabase

```mermaid
erDiagram
    AUTH_USERS ||--o{ ANGGOTA : "masuk sebagai"
    RUMAH ||--o{ ANGGOTA : "punya"
    RUMAH ||--o{ BRANKAS : "menyimpan"
    RUMAH ||--o{ KODE_PASANG : "mengundang lewat"
    RUMAH ||--o{ PERANGKAT : "dipakai di"
    RUMAH ||--o{ OBROLAN : "berisi"
    OBROLAN ||--o{ OBROLAN_REAKSI : "diberi"
    RUMAH ||--o{ OBROLAN_BACA : "menandai"
    RUMAH ||--o{ OBROLAN_MEDIA : "menyimpan berkas"
    RUMAH ||--o{ RUMAH_PROFIL : "nama panggilan"
    RUMAH ||--o{ NOTIF_LANGGANAN : "berlangganan"
    NOTIF_LANGGANAN ||--o{ NOTIF_JADWAL : "dijadwalkan"
    RUMAH ||--o{ PIN_CADANGAN : "kunci cadangan"

    RUMAH {
        uuid id PK
        timestamptz dibuat
    }
    ANGGOTA {
        uuid rumah_id PK,FK
        uuid user_id PK,FK
        text label
        timestamptz dibuat
    }
    BRANKAS {
        uuid rumah_id PK,FK
        text kunci PK "meta, bersama, atau pribadi.idProfil"
        jsonb isi "terenkripsi kecuali meta"
        bigint versi
        timestamptz diubah
        uuid diubah_oleh
    }
    KODE_PASANG {
        text kode PK
        uuid rumah_id FK
        uuid dibuat_oleh
        timestamptz kedaluwarsa "5 menit"
        uuid dipakai_oleh
    }
    PERANGKAT {
        uuid rumah_id PK,FK
        text perangkat_id PK
        uuid user_id
        text label
        text akun "email akun"
        boolean lewat_qr
        text lokasi "kota, bukan koordinat"
        timestamptz terakhir
        boolean dicabut
    }
    OBROLAN {
        uuid id PK
        uuid rumah_id FK
        text dari "id profil"
        jsonb isi "terenkripsi"
        timestamptz dibuat
        timestamptz diubah
        boolean dihapus
    }
    OBROLAN_REAKSI {
        uuid pesan_id PK,FK
        text dari PK
        uuid rumah_id FK
        jsonb isi "emoji terenkripsi"
    }
    OBROLAN_BACA {
        uuid rumah_id PK,FK
        text profil PK
        timestamptz sampai
    }
    OBROLAN_MEDIA {
        uuid id PK
        uuid rumah_id FK
        text dari
        text jenis "foto | suara"
        int ukuran
        timestamptz kedaluwarsa
        jsonb galeri
        boolean dihapus
    }
    RUMAH_PROFIL {
        uuid rumah_id PK,FK
        text profil PK
        text nama "nama panggilan"
    }
    NOTIF_LANGGANAN {
        uuid id PK
        uuid rumah_id FK
        uuid user_id
        text perangkat_id
        text profil
        text endpoint
        text p256dh
        text auth
        text bahasa "id | en"
    }
    NOTIF_JADWAL {
        bigint id PK
        uuid langganan_id FK
        timestamptz kirim_pada
        text judul
        text isi "teks umum"
        text tag
        timestamptz terkirim
    }
    PIN_CADANGAN {
        uuid rumah_id PK,FK
        text profil PK
        text email
        text kunci "R, 32 byte"
    }
```

Tabel tanpa relasi:
- `notif_kunci` (satu baris): kunci VAPID dan rahasia cron. Tidak bisa dibaca aplikasi.

Storage:
- Bucket privat `obrolan`, jalur `<rumah_id>/<id_berkas>`, isi terenkripsi, maks. 3 MB per berkas, maks. 60 unggahan per 10 menit dan total 800 MB per rumah (3.0.1).

### Hak akses

| Tabel | Baca | Tulis |
|---|---|---|
| rumah, anggota, brankas, perangkat | Anggota rumah | Hanya lewat fungsi (`buat_rumah`, `simpan_brankas`, `lapor_perangkat`, dst.) |
| kode_pasang | Tidak ada | Hanya lewat `buat_kode_pasang` / `pakai_kode_pasang` |
| obrolan, obrolan_reaksi, obrolan_baca, obrolan_media, rumah_profil | Anggota rumah | Anggota rumah (RLS) |
| notif_langganan, notif_jadwal, notif_kunci | Tidak ada | Lewat fungsi `notif_*` |
| pin_cadangan | Tidak ada, termasuk pasangan | `pin_cadangan_simpan` / `_hapus`; diambil hanya lewat `pin_cadangan_ambil` setelah verifikasi email |

Pengecekan anggota memakai fungsi `anggota_dari(rumah)`. Sejak 3.0.1 brankas dan anggota tidak bisa dihapus langsung lewat API (tidak ada policy delete).

Skema `privat` (3.0.1, tidak terbuka lewat API):
- `privat.batas_laju` (kunci, jendela, jumlah): hitungan permintaan per akun/IP per jendela waktu untuk rate limit. Dibersihkan tiap jam oleh pg_cron.
- Fungsi `privat.cek_permintaan()` (dipasang sebagai `pgrst.db_pre_request`), `privat.cek_laju()`, `privat.media_boleh_unggah()`, `privat.rumah_dari_topik()`.

Realtime: policy di `realtime.messages` mengizinkan anggota rumah menerima dan mengirim siaran di topik `dompet-kita-<rumah_id>`.

## 2. Perangkat

```mermaid
erDiagram
    META ||--|{ PENGGUNA : "berisi (maks. 2)"
    PENGGUNA ||--|| DATA_PRIBADI : "membuka dengan DEK"
    META ||--|| DATA_BERSAMA : "dibuka kunci Bersama"
    DATA_PRIBADI ||--o{ DOMPET : ""
    DATA_PRIBADI ||--o{ KATEGORI : ""
    DATA_PRIBADI ||--o{ TRANSAKSI : ""
    TRANSAKSI }o--|| DOMPET : "dompetId / keDompetId"
    TRANSAKSI }o--|| KATEGORI : "kategoriId"
    DATA_PRIBADI ||--o{ ANGGARAN : ""
    ANGGARAN }o--|| KATEGORI : ""
    DATA_PRIBADI ||--o{ TABUNGAN : ""
    DATA_PRIBADI ||--o{ RUTIN : "tagihan rutin"
    DATA_PRIBADI ||--o{ UTANG : ""
    DATA_PRIBADI ||--o{ FAVORIT : "catat cepat"
    DATA_BERSAMA ||--o{ DOMPET_BERSAMA : ""
    DATA_BERSAMA ||--o{ TABUNGAN_BERDUA : ""
    DATA_BERSAMA ||--o{ BAGI_TAGIHAN : ""

    PENGGUNA {
        string id
        string nama
        string avatar "id maskot"
        string salt
        number iterasi "600000"
        object dek "DEK terbungkus KEK"
        object bersama "kunci Bersama terbungkus KEK"
        object pulih "kode | tanya | gmail"
        array onboard "langkah awal tersisa"
        string dibuat
    }
    TRANSAKSI {
        string id
        string jenis "masuk | keluar | pindah"
        number nominal
        string kategoriId
        string sub
        string dompetId
        string keDompetId
        string tanggal
        string jam
        string catatan
        string fotoId
    }
    DOMPET {
        string id
        string nama
        string jenis "tunai | bank | ewallet"
        number saldoAwal
    }
    KATEGORI {
        string id
        string nama
        string jenis
        string warna
    }
```

### Data pribadi (`brankas.<idProfil>`, terenkripsi DEK)

| Bagian | Isi |
|---|---|
| `pengaturan` | Kunci otomatis, pengingat catat (Owi), ringkasan mingguan, pengingat investasi (Garu), Croc (batas harian), privasi, kartu Beranda pilihan, dll. |
| `profil` | Gender, tanggal lahir, izin berbagi ulang tahun |
| `dompet[]`, `kategori[]`, `transaksi[]` | Inti pencatatan |
| `anggaran[]`, `acara[]` | Anggaran bulanan dan anggaran acara |
| `tabungan[]`, `danaDarurat`, `investasi[]`, `bpjs[]`, `aset[]`, `kekayaanLog` | Tabungan, investasi, aset, riwayat kekayaan bersih per bulan |
| `rutin[]`, `utang[]` | Tagihan rutin dan utang-piutang |
| `favorit[]` | Catat cepat (Kilat) |
| `tantangan[]`, `keinginan[]`, `alokasi` | Tantangan Roo, daftar keinginan Snaily, saran alokasi gaji |
| `jejak`, `lencana`, `statistik`, `xpTertinggi`, `levelTertinggi` | Streak, lencana, statistik pemakaian, level |
| `kado` | Tabungan kado rahasia untuk pasangan (hanya pemiliknya yang tahu) |

### Data bersama (`brankas.bersama`, terenkripsi kunci Bersama)

| Bagian | Isi |
|---|---|
| `dompet[]` | Dompet bersama |
| `tabungan[]` | Tabungan impian berdua |
| `bagiTagihan[]` | Bagi tagihan dan siapa yang sudah membayar |
| `mutasi[]` | Setoran, belanja, dan ambil dari dompet/tabungan bersama |
| `hariJadi` | Tanggal jadian dan menikah |
| `ringkasan`, `aktif`, `terakhir`, `lencana` | Ringkasan yang dibagikan ke pasangan, status aktif, lencana bersama |
| `acara[]` | Acara bersama |
