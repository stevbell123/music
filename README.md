# 🎵 ArchiveMusic 

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=for-the-badge&logo=fastapi&logoColor=white)
![Open Source](https://img.shields.io/badge/Open_Source-100%25-brightgreen?style=for-the-badge)

**ArchiveMusic** adalah aplikasi *streaming* musik *open-source* modern yang dirancang dengan antarmuka futuristik. Nikmati jutaan lagu secara gratis, tanpa pelacakan (*tracking*), dan **100% bebas iklan**. 

Dibangun dengan **Flutter** untuk sisi *Client* (Mobile) dan **Python (FastAPI)** di sisi *Server* (Hugging Face) sebagai jembatan audio berkecepatan tinggi.

---

## ✨ Fitur Utama

* 🚫 **Bebas Iklan & Bebas Pelacakan:** Dengarkan musik tanpa gangguan iklan audio. Privasi pengguna adalah prioritas utama.
* 🎧 **Kualitas Audio Terbaik:** Menyedot audio mentah (direct stream) beresolusi tinggi langsung dari pangkalan data publik (SoundCloud/YouTube).
* 📝 **Lirik Cerdas Otomatis:** Integrasi mesin pencari lirik global (LRCLIB) yang menyesuaikan dengan kata kunci pencarian aslimu (Bebas *loading* tiada akhir!).
* 💽 **Import Playlist Spotify (Lazy Loading):** Masukkan *link playlist* Spotify kamu, dan aplikasi akan menampilkan daftarnya. Mesin pencari baru akan bekerja menyedot audio hanya saat lagu ditekan (Teknik *Lazy Loading* untuk mencegah blokir server).
* 🎨 **Desain Cyber-Neon:** Antarmuka pengguna (UI) yang memanjakan mata dengan dominasi warna *Neon Cyan* (`#00E5FF`) dan fitur *Glow Mini Player*.
* 🌉 **Sistem Audio Proxy:** Menghindari blokir pembatasan wilayah (IP Geo-blocking) dengan menjadikan server backend sebagai jembatan *streaming* langsung ke HP kamu.

---

## 📸 Tangkapan Layar (Screenshots)

| Beranda (Home) | Layar Pemutar & Lirik | Koleksi (Library) |
| :---: | :---: | :---: |
| <img src="link_gambar_beranda_kamu_di_sini.png" width="250"/> | <img src="link_gambar_player_kamu_di_sini.png" width="250"/> | <img src="link_gambar_koleksi_kamu_di_sini.png" width="250"/> |

*(Catatan: Ganti link di atas dengan gambar screenshot aplikasimu yang sebenarnya).*

---

## 🛠️ Teknologi yang Digunakan

**Frontend (Mobile App):**
* [Flutter](https://flutter.dev/) & Dart
* `just_audio` & `just_audio_background` (Manajemen pemutar musik di latar belakang)
* `palette_generator` (Ekstraksi warna dinamis dari sampul album)

**Backend (REST API):**
* [Python](https://www.python.org/) & [FastAPI](https://fastapi.tiangolo.com/)
* `yt-dlp` (Mesin ekstraksi audio)
* `spotipy` (Integrasi metadata Spotify)
* Host: Hugging Face Spaces

---

## 🚀 Cara Menjalankan Aplikasi (Getting Started)

### 1. Persiapan Server (Backend)
1. Buat *Space* baru di [Hugging Face](https://huggingface.co/).
2. Gunakan *environment* Python dan *upload* file `main.py` serta `requirements.txt` (berisi `fastapi`, `uvicorn`, `yt-dlp`, `spotipy`).
3. Pasang rate limit per IP (misalnya `slowapi`) dan batasi CORS supaya server tidak disalahgunakan.
4. Dapatkan **Client ID** dan **Client Secret** dari [Spotify for Developers](https://developer.spotify.com/) dan masukkan ke dalam variabel server.

### 2. Persiapan Aplikasi (Frontend)
Pastikan kamu sudah menginstal Flutter SDK (minimal 3.27).
```bash
git clone https://github.com/stevbell123/music.git
cd music
flutter pub get

# URL server diisi saat build, tidak disimpan di kode
flutter run --dart-define=SERVER_URL=https://nama-space-kamu.hf.space
```

Tidak ada API key di repo ini. Perlindungan server dilakukan di sisi backend (rate limit per IP dan CORS).

---

## 📁 Struktur Kode

```
lib/
├── main.dart                 # entry point
├── config/app_config.dart    # SERVER_URL via --dart-define
├── core/theme/               # tema & warna aksen
├── models/song.dart          # model lagu
├── services/                 # API backend, cover & lirik, penyimpanan lokal
├── player/player_controller.dart  # state pemutar + favorit
├── screens/                  # Beranda, Cari, Koleksi, Lagu Disukai, Player
└── widgets/mini_player.dart
```

---

## ⚠️ Disclaimer

Proyek ini dibuat untuk tujuan **edukasi dan portofolio**, tidak dikomersialkan, dan tidak dirilis di toko aplikasi. Aplikasi ini tidak menyimpan atau mendistribusikan konten berhak cipta. Seluruh hak cipta lagu, lirik, dan sampul album milik pemiliknya masing-masing.
