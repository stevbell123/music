# 🎵 ArchiveMusic

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Android](https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)
![License](https://img.shields.io/badge/License-GPLv3-blue?style=for-the-badge)

**ArchiveMusic** adalah aplikasi musik Android *open-source* tanpa iklan dengan katalog YouTube Music. Semua proses berjalan di HP: **tanpa server, tanpa API key, tanpa akun.**

---

## ✨ Fitur

* 🔎 **Pencarian YouTube Music** dengan saran saat mengetik (ketik "shape", muncul "shape of you"), lagu dari koleksimu sendiri, riwayat pencarian, dan kategori (Pop Indonesia, Galau, K-Pop, Lo-fi, dll).
* ✨ **Rekomendasi pribadi** dari artis yang paling sering kamu dengar, plus "Baru diputar" dan "Sering kamu dengar" di Beranda. Semua dihitung di HP, tanpa akun.
* 🚫 **Bebas iklan & tanpa pelacakan.**
* 🎧 **Kualitas audio otomatis:** Wi-Fi pakai Tinggi (±130 kbps), data seluler pakai Seimbang (Opus ±70 kbps, ±30 MB/jam). Bisa juga dipilih manual, termasuk Hemat (±50 kbps).
* 🎬 **Splash & ikon sendiri:** logo equalizer yang bergerak saat aplikasi dibuka.
* 📻 **Radio**: antrean habis? Musik lanjut sendiri ke lagu yang mirip. Bisa dimatikan.
* 📥 **Unduhan offline & cache**: unduh lagu atau satu playlist sekaligus. Lagu yang selesai diputar juga disimpan otomatis (batas 300 MB, bisa diubah), jadi putar ulang tidak memakai kuota.
* ✨ **Unduh pintar**: favorit dan 50 lagu tersering diunduh otomatis lewat Wi-Fi, dengan batas ukuran 500 MB sampai 4 GB.
* 🔔 **Ikuti artis**: album & single terbaru dari artis yang kamu ikuti muncul di Beranda, yang baru diberi tanda.
* 👤 **Halaman artis & album**, plus pencarian per lagu, album, atau artis.
* ⏯️ **Lanjutkan sesi**: buka lagi aplikasinya, antrean dan posisi lagu terakhir masih ada.
* 📱 **Widget layar utama** dan notifikasi dengan tombol sebelumnya, berikutnya, dan suka.
* 🎚️ **Equalizer** 5 pita dengan preset dan bass boost, **ratakan volume** (angka kenyaringan dari YouTube), dan **lewati hening**.
* 🔂 **Ulangi A-B**: ulangi satu bagian lagu terus-menerus, cocok untuk latihan nyanyi atau gitar.
* 👆 **Usap mini player** ke kiri/kanan untuk pindah lagu, dan **pintasan ikon** (tahan ikon aplikasi: Lanjutkan, Disukai, Acak offline).
* 🧩 **Tebak Lagu**: kuis dari potongan lagu yang pernah kamu dengar.
* 💾 **Cadangkan & pulihkan** favorit, playlist, riwayat, dan artis yang diikuti lewat satu file. **Cadangan otomatis** tiap minggu ke folder Download/ArchiveMusic, jadi tetap ada walau aplikasi di-uninstall.
* ❤️ **Lagu yang Disukai & playlist sendiri** dengan cover kolase otomatis, urutan lagu bisa diseret, antrean yang bisa diatur ulang, "putar berikutnya", shuffle.
* 🪄 **Dibuat untukmu**: playlist otomatis dari riwayatmu, yaitu lagu yang biasa kamu putar di jam yang sama (pagi/siang/sore/malam), Baru ditemukan, Paling sering, dan Lama tak diputar.
* 🔁 **Impor playlist Spotify** lewat link publik atau file CSV (exportify.app), otomatis dicocokkan ke YouTube Music.
* 🕰️ **Kapsul Waktu**: "sebulan lalu kamu sering dengar ini".
* 📊 **Rekap Mingguan & Tahunan**: total menit, lagu & artis teratas, tipe pendengar (mis. 🦉 Burung Hantu), bisa dibagikan sebagai gambar.
* 🌗 **Mood Otomatis**: Beranda berubah sesuai jam (Semangat Pagi, Fokus Siang, Santai Sore, Malam Santai, Galau Tengah Malam).
* 🌙 **Sleep timer** dengan fade out pelan.
* 🎤 **Lirik karaoke** yang menyala mengikuti lagu (LRCLIB), ketuk baris untuk lompat. Potongan lirik bisa dibagikan sebagai **kartu lirik**.
* 🎨 **Warna dinamis** dari cover album dan mini player bergaya neon.
* 🔔 **Notifikasi update**: aplikasi mengecek GitHub Releases saat dibuka.
* 🧪 **Tes sumber audio** di menu Pengaturan untuk mengecek apakah ekstraksi berjalan di HP.

## 💻 Versi PC (Windows)

Unduh `ArchiveMusic-1.0.x-windows.zip` dari [Releases](../../releases), ekstrak, lalu jalankan `ArchiveMusic.exe`. Tidak perlu memasang Java: runtime Java mini sudah ada di folder `engine`.

* Kode, tampilan, dan file cadangan sama dengan versi HP. Cadangan dari HP bisa dipulihkan di PC.
* Sumber lagu memakai NewPipeExtractor yang sama, dijalankan sebagai mesin Java kecil (`desktop_engine/`). Mesin hanya hidup saat mencari atau mengambil link lagu (±70 MB), lalu mati sendiri setelah 3 menit tidak dipakai.
* Khas PC: tampilan layar lebar, ikon tray (tutup = tetap jalan), jendela mini dan lirik desktop yang selalu di atas, judul jendela ikut lagu, tampil di panel media Windows (notch/dock, tombol media keyboard), pintasan Spasi / Ctrl+←→ / Shift+←→, equalizer, dan seret file/folder MP3 milikmu ke jendela.
* **HP ↔ PC lewat Wi-Fi:** di PC buka Pengaturan → Hubungkan HP, pindai QR dengan kamera HP. Lagu disukai, playlist, dan riwayat jadi sama di keduanya (sinkron otomatis saat aplikasi HP dibuka), dan HP bisa jadi remote lagu di PC ("Remote PC", "Putar di PC"). Tanpa internet dan tanpa server luar.
* Update otomatis: tombol "Update sekarang" mengunduh versi baru, menutup aplikasi sebentar, menimpa folder, lalu membukanya lagi. Data tetap aman di %APPDATA%.
* Belum ada di PC: lewati hening, widget, dan pintasan ikon.

## 📶 Pemakaian kuota

| Kualitas | Bitrate | Per lagu (±3,5 menit) | Per jam |
|---|---|---|---|
| Tinggi | ±130 kbps (Opus/AAC) | ±3,5–4 MB | ±55–60 MB |
| Seimbang | ±70 kbps (Opus) | ±1,8 MB | ±30 MB |
| Hemat kuota | ±50 kbps | ±1,3 MB | ±22–25 MB |

---

## 🏗️ Arsitektur

```
HP:  Flutter ──MethodChannel──▶ YoutubeBridge (Java) ─┐
PC:  Flutter ──JSON stdin/stdout──▶ desktop_engine ───┼─▶ NewPipeCore ──▶ YouTube Music
                                                      ┘   (Java murni, dipakai bersama)
```

* **UI & pemutar:** Flutter, `just_audio`, `audio_service` (notifikasi & tombol headset; di Windows lewat `audio_service_win` ke sesi media Windows).
* **Pencarian & link audio:** [NewPipeExtractor](https://github.com/TeamNewPipe/NewPipeExtractor) (library yang sama dengan aplikasi NewPipe), dipanggil dari Java lewat `MethodChannel('archivemusic/youtube')`.
* **Lirik:** LRCLIB, cadangan lyrics.ovh.
* **Build & rilis:** GitHub Actions membangun APK setiap push. Push ke `main` membuat GitHub Release yang dipakai aplikasi untuk cek update.

```
lib/
├── main.dart
├── config/app_config.dart          # repo GitHub untuk cek update
├── core/theme/                     # tema & warna aksen
├── models/song.dart                # model lagu (videoId, judul, artis, cover, durasi)
├── services/
│   ├── youtube_source.dart         # jembatan ke NewPipeExtractor
│   ├── metadata_service.dart       # lirik
│   ├── library_storage.dart        # favorit, playlist, kualitas
│   └── update_service.dart         # cek GitHub Releases
├── player/player_controller.dart   # state pemutar + favorit
├── screens/                        # Beranda, Cari, Koleksi, Lagu Disukai, Player
└── widgets/                        # mini player, song tile, pengaturan, dialog update
android/app/src/main/java/com/example/lagu/
├── MainActivity.java               # daftar MethodChannel
├── YoutubeBridge.java              # search & stream via NewPipeExtractor
└── SimpleDownloader.java           # HTTP client untuk NewPipeExtractor
```

## 🔧 Kalau YouTube berubah dan lagu tidak bisa diputar

1. Cek versi terbaru di [rilis NewPipeExtractor](https://github.com/TeamNewPipe/NewPipeExtractor/releases).
2. Ganti versi di `android/app/build.gradle.kts` (baris `NewPipeExtractor:vX.Y.Z`) dan `EXTRACTOR_VERSION` di `YoutubeBridge.java`.
3. Push ke `main`. GitHub Actions membangun APK baru, lalu aplikasi di HP akan menawarkan update.

## 🚀 Menjalankan dari source

```bash
git clone https://github.com/stevbell123/music.git
cd music
flutter pub get
flutter run        # HP Android atau emulator
```

Atau unduh APK langsung dari halaman [Releases](https://github.com/stevbell123/music/releases).

---

## ⚠️ Disclaimer

Proyek ini dibuat untuk tujuan **edukasi dan portofolio**, tidak dikomersialkan, dan tidak dirilis di toko aplikasi. ArchiveMusic adalah klien pihak ketiga yang tidak berafiliasi dengan Google atau YouTube, dan tidak menyimpan atau mendistribusikan konten berhak cipta. Seluruh hak cipta lagu, lirik, dan sampul album milik pemiliknya masing-masing. Dukung musisi dengan membeli atau berlangganan lewat kanal resmi.

## 📄 Lisensi

[GPL-3.0](LICENSE), mengikuti lisensi NewPipeExtractor.
