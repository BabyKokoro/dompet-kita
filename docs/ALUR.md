# ALUR · Diagram alir Dompet Kita 3.0.0

Diagram memakai Mermaid (tampil otomatis di GitHub).

## A. Diagram alir pengguna

### A1. Pertama kali memakai

```mermaid
flowchart TD
    A([Buka aplikasi]) --> B{Sudah ada profil<br/>di perangkat ini?}
    B -- Belum --> C[Layar sambutan]
    C --> C1{Pilih}
    C1 -- Mulai --> D[1. Nama panggilan & avatar]
    C1 -- Masuk dengan Google --> G1[Ambil Dompet Kita dari awan]
    C1 -- Scan QR / link undangan --> G2{Undangan dari pasangan?}
    C1 -- Pulihkan backup --> G3[Pilih file backup → masuk dengan PIN]
    D --> E[2. Buat PIN 6 angka<br/>ketik 2 kali]
    E --> F[3. Simpan kode pemulihan<br/>20 karakter, wajib]
    F --> H[4. Saldo awal dompet<br/>boleh dilewati]
    H --> I[5. Ajak pasangan<br/>boleh dilewati]
    I --> J([Beranda])
    G2 -- Ya --> D2[Pasangan daftar: nama, PIN,<br/>kode pemulihan, saldo awal]
    D2 --> J
    G2 -- Tidak, perangkatku sendiri --> K
    G1 --> G1b{Sudah ada data di awan?}
    G1b -- Ya --> K
    G1b -- Belum --> D
    B -- Sudah --> K[Layar masuk]
```

### A2. Masuk sehari-hari

```mermaid
flowchart TD
    A([Buka aplikasi]) --> B{Tersambung sinkron<br/>& pemilik tercatat?}
    B -- Ya --> C[Layar masuk menyapa pemilik]
    B -- Belum, 2 profil, sinkron aktif --> D[Tanya sekali:<br/>Perangkat ini milik siapa?]
    B -- Perangkat lama tanpa sinkron --> E[Pilih profil]
    C --> F[Ketik PIN / sidik jari]
    D --> F
    E --> F
    F --> G{PIN benar?}
    G -- Ya --> H([Beranda])
    G -- Salah --> I{Sudah 5 kali?}
    I -- Belum --> F
    I -- Ya --> J[Blokir sementara<br/>30 detik s.d. 15 menit]
    J --> F
    F -- Lupa PIN --> K[[Alur lupa PIN]]
```

### A3. Lupa PIN

```mermaid
flowchart TD
    A[Lupa PIN] --> B{Pilih cara}
    B -- Kode pemulihan --> C[Ketik kode 20 karakter]
    B -- Pertanyaan keamanan --> D[Jawab 3 pertanyaan]
    B -- Sidik jari / wajah --> E[Pindai di perangkat ini]
    B -- Kode lewat Gmail --> F[Kirim kode 6 angka ke email]
    F --> F1[Ketik kode, berlaku 5 menit]
    F1 --> F2[Server menyerahkan kunci cadangan]
    C --> G{Berhasil membuka kunci?}
    D --> G
    E --> G
    F2 --> G
    G -- Ya --> H[Buat PIN baru, ketik 2 kali]
    H --> I([Masuk])
    G -- Tidak --> B
```

### A4. Mencatat transaksi

```mermaid
flowchart TD
    A[Tombol + / Catat transaksi] --> B[Form Catat transaksi]
    B --> C{Ada di Catat cepat?}
    C -- Ya --> D[Ketuk chip Kilat]
    D --> E[Langsung tersimpan hari ini<br/>bunyi kaching]
    C -- Tidak --> F[Pilih jenis: keluar / masuk / pindah]
    F --> G[Nominal, boleh pakai + − × ÷]
    G --> H[Kategori, dompet, tanggal & jam, catatan, foto struk]
    H --> I[Simpan]
    I --> E
    E --> J[Beranda, laporan, anggaran,<br/>streak & lencana diperbarui]
    J --> K{Tersambung sinkron?}
    K -- Ya --> L[Disinkronkan otomatis]
    K -- Tidak --> M([Tersimpan di perangkat])
```

### A5. Mengajak pasangan

```mermaid
flowchart TD
    A[Ajak pasangan] --> B{Perangkat sudah<br/>tersambung sinkron?}
    B -- Belum --> C[Masuk dengan Google]
    C --> D
    B -- Ya --> D[Buat undangan: link atau QR<br/>berlaku 5 menit]
    D --> E[Pasangan buka link / scan QR<br/>di HP-nya sendiri]
    E --> F[Pasangan daftar profil + PIN sendiri]
    F --> G([Tersambung: Bersama, Obrolan, bagi tagihan])
```

## B. Diagram alir sistem

### B1. Membuka data dengan PIN

```mermaid
flowchart LR
    PIN[PIN 6 angka] --> KDF[PBKDF2-SHA-256<br/>600.000 iterasi + salt]
    KDF --> KEK[KEK]
    KEK -->|buka| DEK[DEK pribadi]
    KEK -->|buka| KB[Kunci Bersama]
    DEK -->|AES-GCM| P[(brankas.&lt;id&gt;<br/>data pribadi)]
    KB -->|AES-GCM| B[(brankas.bersama)]
    KB -->|AES-GCM| O[(Obrolan & media)]
```

### B2. Sinkron antarperangkat

```mermaid
sequenceDiagram
    participant P as Perangkat
    participant S as Supabase
    P->>P: Data berubah → simpan lokal (terenkripsi)
    P->>S: simpan_brankas(kunci, isi, versi_lama)
    alt versi cocok
        S-->>P: versi baru
    else bentrok (perangkat lain lebih dulu)
        S-->>P: −versi terbaru
        P->>S: ambil isi terbaru
        P->>P: buka kunci, gabung tiga arah<br/>(dasar + lokal + server), kunci lagi
        P->>S: simpan_brankas lagi
    end
    loop tiap 30 detik saat aplikasi terlihat
        P->>S: cek versi terbaru
        S-->>P: baris yang berubah
        P->>P: terapkan / gabung, segarkan tampilan
    end
```

### B3. Notifikasi saat aplikasi tertutup

```mermaid
sequenceDiagram
    participant A as Aplikasi
    participant DB as Postgres
    participant C as pg_cron
    participant F as Edge Function kirim-notif
    participant W as Layanan push browser
    A->>DB: notif_simpan(jadwal: waktu + teks umum)
    loop setiap 5 menit
        C->>F: panggil dengan rahasia cron
        F->>DB: notif_ambil (jadwal yang jatuh tempo)
        F->>W: Web Push (VAPID, terenkripsi)
        W-->>A: Notifikasi muncul di HP
    end
    Note over DB: Pesan obrolan baru → trigger membuat jadwal<br/>"pesan baru" & langsung memanggil kirim-notif
```

### B4. Lupa PIN lewat Gmail

```mermaid
sequenceDiagram
    participant A as Aplikasi
    participant Auth as Supabase Auth
    participant DB as Postgres
    Note over A,DB: Saat aktif: R acak dibuat di perangkat,<br/>DEK & kunci Bersama dibungkus R (pulih.gmail),<br/>R disimpan lewat pin_cadangan_simpan
    A->>Auth: kirim OTP ke email terdaftar
    Auth-->>A: email berisi kode 6 angka
    A->>Auth: verifikasi kode → sesi baru
    A->>DB: pin_cadangan_ambil (token sesi baru)
    DB->>DB: cek email cocok & login OTP < 15 menit
    DB-->>A: R
    A->>A: buka DEK & kunci Bersama, buat PIN baru
    A->>DB: simpan R baru (rotasi)
```

### B5. Obrolan

```mermaid
flowchart LR
    T[Ketik pesan / foto / suara] --> E[Enkripsi dengan kunci Bersama]
    E --> I[(tabel obrolan /<br/>Storage obrolan)]
    I --> R[Realtime WebSocket]
    R --> H[HP pasangan: dekripsi & tampil]
    I --> TR[Trigger: jadwal notifikasi<br/>maks. 1 per 2 menit]
```
