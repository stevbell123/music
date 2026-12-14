# ArchiveMusic — konteks proyek untuk Claude Code

Aplikasi streaming musik Flutter mirip Spotify tanpa iklan. Tujuan: **proyek portofolio** (tidak dirilis ke Play Store, tidak dikomersialkan). Komunikasi dengan pemilik repo: Bahasa Indonesia santai.

## Stack
- Frontend: Flutter (`lib/main.dart`), `just_audio` + `just_audio_background`, `http`, `shared_preferences`, `palette_generator`.
- Backend: Python FastAPI + yt-dlp di Hugging Face Spaces (`https://superstev-music.hf.space`). **Kode backend (`main.py`) belum ada di repo ini.**
  - Endpoint yang dipakai app: `GET /search_and_play?query=` → `{status, title, artist, stream_url, headers}`; `GET /lyrics?query=` → `{status, lyrics}`.
- Cover album: iTunes Search API. Lirik cadangan: LRCLIB, lyrics.ovh.

## Keputusan yang sudah disepakati
- **Tidak ada API key di repo.** Hapus `apiKey` dari kode; `SERVER_URL` diambil via `--dart-define`. Proteksi dipindah ke server: rate limit per IP (mis. `slowapi`) + CORS. Key lama `stevendavid123` sudah publik di riwayat Git, jadi harus diganti/dimatikan di server.
- Untuk portofolio: tambah disclaimer di README, demo lewat video/GIF, dan desain sumber audio **modular** supaya bisa ditambah sumber legal (Jamendo, Free Music Archive, Internet Archive).

## Status
Langkah 1 sudah dikerjakan di branch `refactor/struktur-dan-bugfix` (struktur `lib/` baru, API key dihapus, bug di bawah sudah diperbaiki kecuali yang ditandai "belum"). Belum diverifikasi dengan `flutter analyze` / `flutter run`, jadi jalankan itu dulu.

Struktur: `lib/config` (AppConfig, SERVER_URL & API_KEY opsional via --dart-define), `lib/models/song.dart`, `lib/services` (MusicApi, MetadataService, LibraryStorage), `lib/player/player_controller.dart` (ChangeNotifier: pemutar + favorit), `lib/screens`, `lib/widgets`. Favorit disimpan sebagai JSON Song di key `favorite_songs_v2`, dengan migrasi otomatis dari key lama `liked_songs`.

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
2. Model `Song` lengkap (id, judul, artis, cover, sumber). Endpoint backend baru `/search` yang mengembalikan banyak hasil + endpoint stream terpisah; halaman hasil pencarian.
3. Playlist penuh (tambah/hapus/buka lagu), antrean (queue) yang bisa dilihat, "putar berikutnya", shuffle.
4. Beranda dinamis, riwayat "baru diputar", lirik sinkron (`syncedLyrics` dari LRCLIB), import playlist Spotify, download offline.
5. Rate limit + CORS di backend; README dengan disclaimer & demo.
