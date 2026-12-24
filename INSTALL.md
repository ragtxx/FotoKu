# Cara memasang FotoKu di iPhone (untuk pemula)

Panduan ini ditulis untuk Anda yang **belum pernah** memasang aplikasi di luar App Store. Ikuti urutannya, klik demi klik.

> **Tanggal pengecekan:** 22 Desember 2026. Syarat alat bantu (Sideloadly, AltStore, SideStore) sering berubah. Bila layar Anda berbeda dari panduan ini, ikuti petunjuk di situs resmi alat tersebut (tautannya ada di setiap bagian).

## Ringkasan 5 langkah

1. **Unduh** file `.ipa` FotoKu dari halaman *Releases* di GitHub.
2. **Pasang alat bantu di komputer Windows**: iTunes (dari situs Apple), lalu Sideloadly (dari sideloadly.io).
3. **Colok iPhone** dengan kabel USB, ketuk **Percayai**, lalu seret file `.ipa` ke Sideloadly, isi Apple ID, tekan **Start**.
4. **Di iPhone**: percayai akun developer (*Pengaturan > Umum > VPN & Pengelolaan Perangkat*) lalu nyalakan **Mode Pengembang** (*Pengaturan > Privasi & Keamanan*), restart.
5. **Buka FotoKu.** Ulangi langkah 3 **setiap 7 hari** supaya aplikasi tidak kedaluwarsa.

---

## Yang Anda butuhkan

- iPhone dengan iOS 16 atau lebih baru (FotoKu dibuat untuk iOS 16 ke atas; iOS 26 sudah cocok).
- Komputer Windows 10 atau 11 (Mac juga bisa; langkahnya mirip).
- Kabel USB yang bisa memindahkan data (kabel bawaan iPhone paling aman).
- Apple ID. **Sebaiknya buat Apple ID khusus** untuk ini (gratis), bukan Apple ID utama Anda. Akun gratis sudah cukup; **akun berbayar tidak wajib**.
- Sambungan internet.

## Bagian 1 — Mengunduh file FotoKu (.ipa)

**Cara A (paling mudah): dari halaman Releases**

1. Buka halaman repo FotoKu di GitHub: **https://github.com/ragtxx/FotoKu**, lalu klik **Releases** di sisi kanan halaman (atau langsung ke **https://github.com/ragtxx/FotoKu/releases**).
2. Klik rilis paling atas. Build otomatis terbaru bernama **"Build terbaru (nomor ...)"** dan bertanda *Pre-release*; rilis bernomor versi (mis. `v1.0.0`) muncul di sini bila sudah dibuat.
3. Di bagian **Assets**, klik file yang berakhiran **.ipa** (misalnya `FotoKu.ipa`). File terunduh ke folder *Downloads*. Tautan langsung ke build terbaru: **https://github.com/ragtxx/FotoKu/releases/download/latest/FotoKu.ipa**

**Cara B: dari tab Actions** (bila belum ada Release)

1. Di halaman repo (**https://github.com/ragtxx/FotoKu**), klik tab **Actions**.
2. Klik proses (*run*) paling atas yang bertanda **centang hijau**.
3. Gulir ke bawah sampai bagian **Artifacts**, lalu klik nama artifact IPA. Yang terunduh berupa **ZIP**.
4. Klik kanan file ZIP itu > **Extract All...** > **Extract**. Di dalamnya ada file `.ipa`.

> Jangan ganti nama atau ubah isi file `.ipa`.

## Bagian 2 — Jalur utama: Sideloadly (Windows, kabel USB)

Sideloadly adalah program gratis yang "menandatangani" aplikasi dengan Apple ID Anda lalu memasangnya ke iPhone. Situs resmi: **https://sideloadly.io**

### 2.1 Pasang iTunes dan iCloud versi situs Apple (khusus Windows)

Sideloadly di Windows memerlukan iTunes dan iCloud **versi web dari situs Apple**, **bukan** versi Microsoft Store.

1. Bila di komputer sudah ada iTunes atau iCloud dari **Microsoft Store**, hapus dulu: *Start > Settings > Apps > Installed apps*, cari iTunes dan iCloud, klik **Uninstall**.
2. Unduh iTunes 64-bit dari Apple: **https://www.apple.com/itunes/download/win64**, lalu pasang (Next terus sampai selesai).
3. Unduh iCloud versi web lewat tautan yang tertera di halaman **https://sideloadly.io** (bagian Windows), lalu pasang.
4. Restart komputer bila diminta.

### 2.2 Pasang Sideloadly

1. Buka **https://sideloadly.io**.
2. Klik tombol unduh untuk **Windows 64-bit** (`SideloadlySetup64.exe`).
3. Jalankan file itu dan ikuti pemasangannya.

### 2.3 Hubungkan iPhone

1. Colok iPhone ke komputer dengan kabel USB. Buka kunci layar iPhone.
2. Di iPhone muncul pertanyaan **"Percayai Komputer Ini?"** → ketuk **Percayai**, lalu masukkan kode sandi iPhone.
3. Buka **iTunes** sekali; pastikan ikon iPhone kecil muncul di kiri atas. Lalu Anda boleh menutup iTunes.

### 2.4 Pasang FotoKu

1. Buka **Sideloadly**. Di kolom perangkat, pastikan nama iPhone Anda muncul.
2. **Seret** file `.ipa` FotoKu ke jendela Sideloadly (atau klik tombol IPA lalu pilih filenya).
3. Di kolom **Apple ID**, ketik alamat email Apple ID Anda.
4. Klik **Start**. Bila diminta, ketik kata sandi Apple ID dan kode verifikasi dua langkah **langsung di jendela Sideloadly**.
5. Tunggu sampai muncul tulisan **Done**. Ikon FotoKu sekarang ada di layar utama iPhone.

> **Keamanan:** Kata sandi Apple ID hanya diketik di program Sideloadly di komputer Anda. **Jangan pernah** mengetiknya di situs web, di chat, atau memberikannya kepada siapa pun, termasuk kepada saya (Claude).

### 2.5 Di iPhone: percayai developer dan nyalakan Mode Pengembang

**Percayai akun developer**

1. Buka **Pengaturan > Umum > VPN & Pengelolaan Perangkat**. (Di iOS yang lebih lama namanya *Profil & Pengelolaan Perangkat*.)
2. Di bawah **Aplikasi Developer**, ketuk alamat Apple ID Anda.
3. Ketuk **Percayai "…"**, lalu ketuk **Percayai** sekali lagi.

**Nyalakan Mode Pengembang** (wajib di iOS 16 ke atas)

1. Buka **Pengaturan > Privasi & Keamanan**.
2. Gulir ke **paling bawah**, ketuk **Mode Pengembang**.
3. Nyalakan saklarnya. Akan muncul peringatan → ketuk **Mulai Ulang**.
4. Setelah iPhone menyala lagi, muncul kotak **"Nyalakan Mode Pengembang?"** → ketuk **Nyalakan** dan masukkan kode sandi.

> Menu **Mode Pengembang** baru muncul **setelah** ada aplikasi yang dipasang lewat Sideloadly. Bila belum terlihat: buka FotoKu sekali (akan muncul peringatan), lalu cek lagi; atau restart iPhone, lalu cek lagi.

### 2.6 Buka FotoKu

Ketuk ikon FotoKu di layar utama. Selesai.

## Bagian 3 — Masa berlaku: kedaluwarsa tiap 7 hari

Dengan Apple ID **gratis**:

- Aplikasi **berhenti bisa dibuka setelah 7 hari**. Tanda-tandanya: aplikasi langsung tertutup, atau muncul pesan bahwa aplikasi tidak tersedia.
- Apple membatasi jumlah aplikasi sideload yang aktif (sekitar **3 aplikasi** sekaligus) dan membuat ID aplikasi baru (**10 ID per 7 hari**).
- **Cara memperpanjang:** colok iPhone, buka Sideloadly, lalu pasang **file `.ipa` yang sama dengan Apple ID yang sama** (Start lagi). Sideloadly menimpa pemasangan lama.

> ⚠️ **Jangan hapus aplikasi sebelum memasang ulang.** Proyek di "Proyek Saya" disimpan di dalam aplikasi. Bila aplikasinya dihapus, proyeknya ikut hilang. Sebelum melakukan hal berisiko, simpan hasil edit Anda lewat **Ekspor > Simpan ke Foto**.

Dengan akun **Apple Developer berbayar** (sekitar USD 99 per tahun) masa berlaku menjadi **1 tahun**. Akun berbayar juga membuka **TestFlight**, tetapi TestFlight membutuhkan aplikasi yang diunggah dan ditandatangani lewat Xcode di Mac, jadi untuk Anda yang memakai Windows ini hanya sekadar informasi.

## Bagian 4 — Alternatif

### AltStore Classic (Windows atau Mac; bisa memperpanjang otomatis lewat Wi-Fi)

Situs resmi dan panduan: **https://faq.altstore.io** (bagian *AltStore Classic > How to Install (Windows)*). Ringkasannya (dicek 22 Des 2026):

1. Pasang **iTunes** (panduan resmi saat ini menyebut versi **Microsoft Store**; iCloud tidak lagi diperlukan). **Perhatian:** ini berbeda dari syarat Sideloadly. Bila Anda memakai dua alat sekaligus, ikuti syarat masing-masing dan baca panduan pemecahan masalah AltStore.
2. Unduh **AltServer untuk Windows** (`altinstaller.zip`) dari situs resmi AltStore, ekstrak, lalu jalankan `Setup.exe`.
3. Buka AltServer **sebagai administrator**. Colok iPhone, ketuk **Percayai**, masuk ke iTunes dengan Apple ID, nyalakan **Wi-Fi sync**.
4. Klik ikon AltServer di pojok kanan bawah taskbar > **Install AltStore** > pilih iPhone > ketik Apple ID di jendela AltServer.
5. Di iPhone: percayai developer dan nyalakan **Mode Pengembang** seperti di Bagian 2.5.
6. Buka **AltStore** di iPhone > tab **My Apps** > ketuk **+** > pilih file `FotoKu.ipa`.
7. Selama komputer menyala dan satu jaringan Wi-Fi dengan iPhone, AltStore bisa memperpanjang aplikasi secara otomatis.

### SideStore (iPhone saja setelah pemasangan awal; lebih rumit)

Situs resmi: **https://sidestore.io**, panduan: **https://docs.sidestore.io/docs/intro**. Menurut panduan resminya (dicek 22 Des 2026) Anda tetap butuh komputer **untuk pemasangan awal**, plus aplikasi **LocalDevVPN** di iPhone dan program **iloader** di komputer. Syaratnya sering berubah dan sering butuh pemecahan masalah, jadi baca situs resminya langsung dan **jangan memakai tautan dari sumber lain**.

### Bila Anda punya Mac

Buka proyek FotoKu di **Xcode**, pilih **Team** dengan Apple ID Anda (*Signing & Capabilities*), colok iPhone dengan kabel, lalu tekan **Run**. Aplikasi akan terpasang dengan masa berlaku yang sama (7 hari untuk Apple ID gratis).

## Bagian 5 — Keamanan

- Unduh alat bantu **hanya dari situs resminya**: sideloadly.io, faq.altstore.io / altstore.io, sidestore.io, dan apple.com.
- **Jangan** memakai situs atau aplikasi "penanda tangan IPA" (*IPA signer*), sertifikat *enterprise* yang tidak jelas asal-usulnya, atau situs yang meminta Apple ID Anda **di browser**.
- **Jangan** memakai situs atau aplikasi "pengubah APK ke IPA". Itu tidak bisa bekerja dan sering berisi virus.
- Gunakan Apple ID khusus, aktifkan verifikasi dua langkah, dan **jangan bagikan kata sandi** kepada siapa pun.
- FotoKu bekerja **sepenuhnya offline**: tanpa iklan, tanpa pelacak, tanpa akses internet.

## Bagian 6 — Pemecahan masalah

| Gejala | Penyebab umum | Yang perlu dilakukan |
|---|---|---|
| Sideloadly tidak mendeteksi iPhone ("Device not detected") | Kabel hanya untuk mengisi daya, iPhone terkunci, iTunes/iCloud belum terpasang atau versi Microsoft Store | Pakai kabel data, buka kunci iPhone, ketuk **Percayai**, pasang iTunes dan iCloud **versi situs Apple**, buka iTunes sekali |
| Gagal terpasang / muncul kode galat saat Start | Kata sandi atau kode verifikasi salah, batas Apple tercapai, koneksi buruk | Coba lagi dengan Apple ID khusus. Pesan "maximum App ID limit" berarti Anda sudah memakai 10 ID dalam 7 hari: tunggu beberapa hari atau hapus aplikasi sideload lain yang tidak dipakai |
| Pesan "Pengembang tidak tepercaya" saat membuka aplikasi | Developer belum dipercayai | Lakukan langkah **Percayai akun developer** di Bagian 2.5 |
| Mode Pengembang tidak muncul di Pengaturan | Belum ada aplikasi sideload yang terpasang, atau iPhone belum di-restart | Pasang aplikasi lewat Sideloadly dulu, buka aplikasinya sekali, restart iPhone, lalu cek *Privasi & Keamanan* lagi (gulir sampai paling bawah) |
| Aplikasi langsung tertutup saat dibuka | Mode Pengembang belum menyala, developer belum dipercayai, atau aplikasi sudah kedaluwarsa | Periksa kedua pengaturan di Bagian 2.5, lalu pasang ulang lewat Sideloadly |
| Aplikasi tiba-tiba tidak bisa dibuka setelah beberapa hari | Sudah lewat 7 hari (Apple ID gratis) | Pasang ulang file `.ipa` yang sama dengan Apple ID yang sama (Bagian 3). **Jangan hapus aplikasi dulu**, supaya proyek tidak hilang |
| Batas 3 aplikasi sideload tercapai | Aturan Apple untuk akun gratis | Hapus satu aplikasi sideload lain, atau gunakan akun berbayar |
| Windows memunculkan galat saat memasang Sideloadly/iTunes | Sisa iTunes/iCloud versi Microsoft Store | Copot versi Microsoft Store, restart, lalu pasang versi dari situs Apple |

Bila masih macet, salin pesan galatnya dan tanyakan kepada saya. **Jangan sertakan kata sandi atau kode verifikasi.**

## Sumber

- Sideloadly (situs resmi): https://sideloadly.io dan https://sideloadly.io/faq
- AltStore (panduan resmi): https://faq.altstore.io
- SideStore (panduan resmi): https://docs.sidestore.io/docs/intro
- Apple, *Enabling Developer Mode on a device*: https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device
