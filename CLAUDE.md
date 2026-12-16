# ArchiveMusic — konteks proyek untuk Claude Code

Aplikasi streaming musik Flutter mirip Spotify tanpa iklan. Tujuan: **proyek portofolio** (tidak dirilis ke Play Store, tidak dikomersialkan). Komunikasi dengan pemilik repo: Bahasa Indonesia santai.

## Stack
- Flutter (UI + pemutar `just_audio`/`just_audio_background`) di `lib/`.
- Sumber lagu: **NewPipeExtractor** (JitPack, versi di `android/app/build.gradle.kts`) dipanggil dari Java (`android/app/src/main/java/com/example/lagu/`: MainActivity, YoutubeBridge, SimpleDownloader) lewat `MethodChannel('archivemusic/youtube')` dengan method `search`, `stream`, `version`. Pencarian memakai filter YouTube Music `music_songs`.
- Kode Android sengaja **Java**, bukan Kotlin: NewPipeExtractor membawa kotlin-stdlib 2.5 yang tidak bisa dibaca Kotlin compiler proyek ini.
- Stream URL dari client VISIONOS butuh header `User-Agent` yang sama (dikirim dari bridge).
- Lirik: LRCLIB, cadangan lyrics.ovh. Tidak ada backend/server lagi.
- CI: `.github/workflows/build-apk.yml` build APK tiap push; push ke `main` membuat Release `v1.0.<run_number>`. Aplikasi cek update ke GitHub Releases (`lib/services/update_service.dart`). Keystore release dari secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
- Lisensi repo GPL-3.0 (mengikuti NewPipeExtractor).

## Keputusan yang sudah disepakati
- Proyek portofolio, Android saja, tidak dirilis ke Play Store. Tanpa server dan tanpa API key.
- Kalau YouTube berubah: naikkan versi NewPipeExtractor, push ke main, APK baru otomatis.
- Kualitas audio: Otomatis (default; Wi-Fi = Tinggi, jaringan berbayar = Seimbang, dicek lewat `isMetered` di bridge), Tinggi (bitrate tertinggi), Seimbang (paling dekat 70 kbps, utamakan Opus), Hemat (terendah). Disimpan di SharedPreferences.
- Identitas visual: logo 5 batang equalizer (tengah putih, lainnya cyan #00E5FF) di atas garis "rak arsip", latar #0A0A0A. Vektor di `res/drawable/ic_logo_bars.xml`, dipakai untuk adaptive icon, splash native (Android 12+ di values-v31), dan intro animasi Flutter (`lib/screens/splash_screen.dart`). Tagline: "Dengar tanpa jeda."

## Status
- Langkah 1 (refactor) dan langkah 2 (sumber NewPipe + halaman hasil pencarian) sudah dikerjakan di branch `refactor/struktur-dan-bugfix` (PR #1).
- Beranda dinamis (branch `feat/beranda-rekomendasi`): riwayat putar (`play_history_v1`, maks 300), rekomendasi dari 3 artis teratas (skor = jumlah putar x bobot kebaruan) lewat pencarian YouTube Music, cache harian (`reco_cache_v1`), grid "baru diputar", "Sering kamu dengar", kartu genre, riwayat pencarian. Gambar memakai `CoverImage` (cacheWidth) supaya ringan.
- Belum: playlist penuh, queue yang bisa dilihat, lirik sinkron, download offline.

## Masalah di kode lama (sebelum langkah 1)
- Semua kode di satu file `lib/main.dart` (~930 baris). Folder `core/` ada di luar `lib/` sehingga tidak terpakai.
- Paket `youtube_explode_dart` di pubspec tidak dipakai.
- `FullPlayerScreen` menerima judul/cover sebagai snapshot, jadi tidak ikut berubah saat lagu ganti.
- Visibilitas mini player memakai `_audioPlayer.processingState` tanpa stream (tidak reaktif).
- `LikedSongsScreen` memakai `pushReplacement(... => this)` sehingga daftar basi setelah hapus.
- Tombol shuffle (di player & Lagu Disukai) hanya ikon, belum berfungsi.
- Favorit & playlist disimpan sebagai string judul saja; setiap putar harus search ulang ke server.
- Pencarian langsung memutar hasil pertama, tidak ada daftar hasil.
- Playlist buatan hanya bisa dibuat namanya, tidak bisa diisi/dibuka.
- Tab Album/Artis, sort, dan grid masih placeholder.
- README menyebut import playlist Spotify, tapi fiturnya belum ada di app.

## Rencana kerja (urut)
1. Refactor ke `lib/models`, `lib/services`, `lib/screens`, `lib/widgets`; pindahkan konfigurasi ke `--dart-define`; hapus API key; perbaiki bug di atas.
2. ~~Sumber NewPipe + halaman hasil pencarian~~ (selesai).
3. Playlist penuh (tambah/hapus/buka lagu), antrean (queue) yang bisa dilihat, "putar berikutnya", shuffle.
4. ~~Beranda dinamis, riwayat "baru diputar"~~ (selesai), lirik sinkron (`syncedLyrics` dari LRCLIB), import playlist Spotify, download offline.
5. README dengan demo (screenshot/GIF).
