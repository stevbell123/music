# ArchiveMusic — konteks proyek untuk Claude Code

Aplikasi streaming musik Flutter mirip Spotify tanpa iklan. Tujuan: **proyek portofolio** (tidak dirilis ke Play Store, tidak dikomersialkan). Komunikasi dengan pemilik repo: Bahasa Indonesia santai.

## Stack
- Flutter (UI + pemutar `just_audio` + `audio_service`) di `lib/`.
- Sumber lagu: **NewPipeExtractor** (JitPack, versi di `android/app/build.gradle.kts`) dipanggil dari Java (`android/app/src/main/java/com/example/lagu/`: MainActivity, YoutubeBridge, SimpleDownloader) lewat `MethodChannel('archivemusic/youtube')` dengan method `search`, `stream`, `version`, dll. (daftar lengkap di komentar `YoutubeBridge`). Pencarian memakai filter YouTube Music `music_songs`.
- Kode Android sengaja **Java**, bukan Kotlin: NewPipeExtractor membawa kotlin-stdlib 2.5 yang tidak bisa dibaca Kotlin compiler proyek ini.
- Stream URL dari client VISIONOS butuh header `User-Agent` yang sama (dikirim dari bridge).
- Lirik: LRCLIB, cadangan lyrics.ovh. Tidak ada backend/server lagi.
- CI: `.github/workflows/build-apk.yml` build APK tiap push; push ke `main` membuat Release `v1.0.<run_number>`. Aplikasi cek update ke GitHub Releases (`lib/services/update_service.dart`). Keystore release dari secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
- Lisensi repo GPL-3.0 (mengikuti NewPipeExtractor).

## Keputusan yang sudah disepakati
- Proyek portofolio, Android + Windows (PC, satu kode), tidak dirilis ke Play Store. Tanpa server dan tanpa API key.
- Kalau YouTube berubah: naikkan versi NewPipeExtractor, push ke main, APK baru otomatis.
- Kualitas audio: Otomatis (default; Wi-Fi = Tinggi, jaringan berbayar = Seimbang, dicek lewat `isMetered` di bridge), Tinggi (bitrate tertinggi), Seimbang (paling dekat 70 kbps, utamakan Opus), Hemat (terendah). Disimpan di SharedPreferences.
- Identitas visual: logo 5 batang equalizer (tengah putih, lainnya cyan #00E5FF) di atas garis "rak arsip", latar #0A0A0A. Vektor di `res/drawable/ic_logo_bars.xml`, dipakai untuk adaptive icon, splash native (Android 12+ di values-v31), dan intro animasi Flutter (`lib/screens/splash_screen.dart`). Tagline: "Dengar tanpa jeda."

## Versi PC (branch `feat/versi-pc`)
- Satu kode Flutter untuk HP & Windows. `YoutubeSource.isWindows` memilih jalur: HP lewat MethodChannel ke `YoutubeBridge`, PC lewat `DesktopEngine` (`lib/services/desktop_engine.dart`) yang menjalankan `desktop_engine/` (Java, `Engine.java`, JSON satu baris per perintah lewat stdin/stdout, berhenti saat stdin ditutup).
- Logika NewPipe ada di `NewPipeCore.java` (Java murni, di folder Android) dan dipakai bersama; `SimpleDownloader` juga tanpa kode Android. `desktop_engine/build.gradle.kts` mengambil kedua file itu dari folder Android. Naikkan versi NewPipeExtractor di **dua** tempat: `android/app/build.gradle.kts` dan `desktop_engine/build.gradle.kts`.
- RAM: mesin dijalankan saat perlu (dipanaskan saat aplikasi dibuka), dimatikan setelah 3 menit tidak dipakai; setelan JVM ketat di `DesktopEngine.jvmFlags` (diukur ±70 MB). Jangan pakai youtube_explode_dart (sudah tidak bisa).
- Pemutar PC: `just_audio_media_kit` + `media_kit_libs_windows_audio` (buffer 4 MB). `audio_service` + `audio_service_win` (sesi media Windows/SMTC: notch, dock, panel volume, tombol media keyboard; gagal init tidak menghentikan aplikasi). Pintasan keyboard PC di `DesktopKeys`: Spasi, Ctrl+←/→, Shift+←/→ (±10 dtk), mati saat mengetik. `DesktopWindow` (window_manager 0.5 + tray_manager 0.5; versi lebih baru butuh Flutter 3.50): judul jendela & tooltip tray ikut lagu, tutup = sembunyi ke tray (setelan `pc_close_to_tray_v1`, hanya kalau tray berhasil dibuat), menu tray, jendela mini 400x104 tanpa bingkai & selalu di atas (MaterialApp `builder`, aplikasi utama tetap hidup lewat Offstage). Layar lebar (≥900 px, hanya Windows) di `MainShell._buildWide`: `DesktopSidebar` + `DesktopPlayerBar` (`lib/widgets/desktop_layout.dart`), IndexedStack memakai GlobalKey supaya tab tidak hilang saat ganti ukuran. Satu aplikasi saja: mutex di `windows/runner/main.cpp`, jendela lama dimunculkan lewat pesan `ArchiveMusic.ShowWindow`. MSVC baru menolak header coroutine lama di audio_service_win: dibungkam di `windows/CMakeLists.txt`. Di PC tidak ada lewati hening (libmpv versi audio tidak punya filter `silenceremove`), widget, pintasan ikon, `isMetered` (selalu false). Folder: %APPDATA%\ArchiveMusic, %LOCALAPPDATA%\ArchiveMusic; cadangan ke Dokumen\ArchiveMusic.
- Branch `feat/pc-lanjutan` (di atas `feat/versi-pc`):
  - Update otomatis PC (`desktop_updater.dart`): unduh ZIP rilis ke %LOCALAPPDATA%\ArchiveMusic\update, skrip PowerShell (`installScript`) menunggu aplikasi tutup, `Expand-Archive`, `robocopy` ke folder exe (diulang karena mesin Java butuh sedetik untuk berhenti), lalu membuka aplikasi lagi; log di `update.log`. PowerShell dijalankan lewat `cmd /c start "" /b` + `-EncodedCommand` (mode detached Dart membuat PowerShell tidak jalan; encoded supaya folder berisi spasi/&/' aman). Folder exe tidak bisa ditulis = buka browser seperti dulu.
  - Equalizer PC: `just_audio_media_kit` disalin ke `third_party/` (public domain) dengan tambahan `JustAudioMediaKit.setAudioFilter` (properti mpv `af`). libmpv versi audio hanya punya filter FFmpeg `equalizer` (tanpa bass/aresample/silenceremove), jadi filter = `format=format=floatp,lavfi=[equalizer=...]` (`desktop_audio_filter.dart`); tanpa `format=floatp` graf gagal dibuat. Bass boost = pita equalizer 80 Hz. Uji libmpv asli: `test/desktop_audio_filter_live_test.dart` dengan `ARCHIVEMUSIC_LIVE_MPV`=path libmpv-2.dll.
  - Seret file/folder lagu ke jendela: runner C++ (`DragAcceptFiles` + `WM_DROPFILES`) mengirim path lewat `MethodChannel('archivemusic/desktop')` method `drop` (bukan paket desktop_drop: membawa Kotlin ke APK). `local_files.dart`: folder rekursif, maks 1000, judul/artis dari tag ID3v2.3/2.4 atau nama file "Artis - Judul". Lagu lokal = `videoId` `file:<path>` (`Song.isLocal`): tidak dicatat di riwayat, tanpa prefetch/radio/unduh/bagikan, tidak ikut sinkron.
  - Lirik desktop: `CompactMode.lyrics` di `DesktopWindow.setCompact` (760x100, opacity 0.9, selalu di atas), `DesktopLyricsBar` memakai `Lyrics.indexAt` (dipakai juga `LyricsView`).
  - HP <-> PC lewat Wi-Fi (`pc_link.dart`, `pc_link_manager.dart`, `pc_link_sheet.dart`, `remote_screen.dart`): PC menjalankan `PcLinkServer` (HttpServer port 47300, cadangan port acak) hanya kalau dinyalakan (`pc_link_enabled_v1`), kode 8 huruf `pc_link_code_v1` (header `x-archivemusic-key` atau `?k=`), >20 kode salah/menit = 429. QR berisi `http://IP:port/hubungkan?k=KODE`; halaman itu menautkan `archivemusic://pair?h&p&k&n` → `MainActivity` (intent-filter host `pair`, `flutter_deeplinking_enabled=false`) → pintasan `pair:<uri>` → `PcLinkManager.pairFromLink`. Bisa juga ketik alamat + kode. Sinkron: HP POST `/api/sync` (koleksi tanpa lagu lokal) → PC `importBackup` → balas gabungan → HP `importBackup`; otomatis saat HP dibuka/kembali (maks tiap 15 menit). Remote: `/api/state` (dipoll tiap 1 dtk selama layar Remote terbuka) dan `/api/cmd` (toggle/next/previous/seek/favorite/play); menu lagu di HP punya "Putar di PC". Server menunggu `controller.ready` supaya sinkron tidak menimpa koleksi yang belum dimuat. Penghapusan tidak ikut tersinkron (gabungan = union).
- CI: job `windows` (windows-latest) membuat mesin (`gradle installDist`), runtime Java mini (`jdeps` + `jlink`), tes ping & ukur RAM mesin, `flutter build windows`, lalu ZIP `ArchiveMusic-1.0.N-windows.zip` (folder `engine` di sebelah exe). Job `release` mengumpulkan APK + ZIP; tetap jalan walau Windows gagal. `UpdateService` memilih `.apk` atau `-windows.zip`.
- Tidak ada Visual Studio di PC pemilik (penyimpanan terbatas): build Windows hanya lewat GitHub Actions. Tes mesin lokal: `test/desktop_engine_live_test.dart` dengan `ARCHIVEMUSIC_LIVE_JAVA` & `ARCHIVEMUSIC_LIVE_CP`.

## Status
- Langkah 1 (refactor) dan langkah 2 (sumber NewPipe + halaman hasil pencarian) sudah dikerjakan di branch `refactor/struktur-dan-bugfix` (PR #1).
- Beranda dinamis (branch `feat/beranda-rekomendasi`): riwayat putar (`play_history_v1`, maks 300), rekomendasi dari 3 artis teratas (skor = jumlah putar x bobot kebaruan) lewat pencarian YouTube Music, cache harian (`reco_cache_v1`), grid "baru diputar", "Sering kamu dengar", kartu genre, riwayat pencarian. Gambar memakai `CoverImage` (cacheWidth) supaya ringan.
- Fitur unik (branch `feat/fitur-unik`):
  - Playlist berisi objek Song (`playlists_v2`, migrasi dari `custom_playlists`), layar `SongListScreen` untuk favorit & playlist, menu ⋮ lagu (`song_actions.dart`).
  - Antrean konteks di PlayerController (`playList`, `playNext`, `addToQueue`, auto-lanjut saat lagu selesai lewat `processingStateStream`).
  - Impor Spotify (`spotify_import.dart`): link publik via halaman embed (`__NEXT_DATA__` → props.pageProps.state.data.entity.trackList) atau CSV exportify.app; dicocokkan ke YouTube Music, 3 pencarian paralel.
  - Log putar `play_log_v1` (maks 4000, {k,t,d}) → `ListeningStats`: Kapsul Waktu (±3 hari sekitar 30 hari lalu, cadangan 7 hari lalu) dan Rekap Mingguan (menit, top lagu/artis, jam puncak → persona). Rekap dibagikan sebagai PNG via share_plus.
  - Mood Otomatis (`mood.dart`): 5 mood per jam, lagu dari pencarian, cache harian `mood_cache_v1`.
  - Sleep timer + fade out 30 detik (`sleep_timer.dart`), opsi "akhir lagu".
  - Lirik karaoke: `syncedLyrics` LRCLIB diparse (`Lyrics.parseLrc`), `LyricsView` menyorot & menggulir baris aktif, ketuk baris = seek.
- Pemutaran tahan banting: setiap `_load` punya token (ketukan terbaru menang, tidak ada lagi ketukan yang diabaikan), batas waktu resolve 25 dtk & mulai 15 dtk, coba ulang otomatis dengan kualitas `compat` (M4A/AAC) kalau stream pertama macet, pulih sekali per menit kalau error di tengah lagu, prefetch link lagu berikutnya. Tiap lagu dimuat dengan `setAudioSource` (jangan `ConcatenatingAudioSource` + seek: setelah error ExoPlayer hanya hidup lagi lewat load). Next/prev memakai antrean konteks, bukan antrean ExoPlayer.
- Audio YouTube wajib diunduh dengan `Range` terbatas (`ChunkedAudioSource`, 512 KB per potongan): permintaan tanpa batas akhir diperlambat sampai 1-5 KB/dtk sehingga macet di buffering. Link juga kadang ditolak 403 secara acak (NewPipe issue #13824); bridge menguji link dan mengambil ulang maks 4x, dan link diperbarui kalau ditolak di tengah lagu.
- Mulai & pindah lagu cepat: `SimpleDownloader` menjawab kosong endpoint `/youtubei/v1/next` (video terkait 350 KB, tidak dipakai), kecuali permintaan radio yang berisi `"playlistId"`. Ketukan langsung menjeda lagu lama dan menampilkan lagu baru + spinner; `stream` dengan `urgent` membatalkan permintaan lama. `androidStopForegroundOnPause: false` wajib supaya auto-lanjut aman saat layar mati.
- Tema B "ikut warna lagu": `AppColors.fromCover` (aksen dari warna vibrant cover, latar ambient dari warna dominan yang digelapkan) di `PlayerController.themeColors`; MaterialApp & `AmbientBackground` mendengarkannya. Di UI pakai `context.accent`; `archiveAccentColor` (cyan) hanya untuk merek: logo, splash, kartu rekap.
- Notifikasi: `ArchiveAudioHandler` (`lib/player/audio_handler.dart`), bukan `just_audio_background` (plugin itu hanya kenal antrean ExoPlayer, jadi next/prev hilang). Pemutar `idle` dilaporkan `buffering`, karena `idle` membuat Android mematikan service.
- `YoutubeBridge` statis dan tidak dimatikan di `onDestroy`: FlutterEngine tetap hidup setelah aplikasi digeser dari daftar aplikasi.
- Radio: mix `RDAMVM<videoId>` ditambahkan kalau sisa antrean <= 1 (`_extendRadio`), dirapikan `tidyVideoSong` & disaring `pickRadioSongs` (`song_text.dart`).
- Offline (`offline_store.dart`): unduhan di `noBackupFilesDir/lagu`, cache di `cacheDir/lagu` (LRU, bawaan 300 MB), indeks `offline.json`. `CacheWriter` menyimpan sambil memutar dan selesai kalau semua byte sudah diterima. Unduhan terputus dilanjutkan saat dibuka, tapi menunggu kalau jaringan berbayar.
- File kecil memakai `JsonFile` (tulis aman): `tahunan.json` (ringkasan Rekap Tahunan, `YearStats`, maks 600 lagu) dan `sesi.json` (antrean & posisi terakhir).
- Cadangan (`backup.dart`): JSON, memulihkan = menggabungkan, tidak menghapus dan aman diulang.
- Equalizer: `AudioEffects.java` ditempel ke `androidAudioSessionId`, hanya dibuat saat dinyalakan. Widget: `PlayerWidget.java`, tanpa timer.
- Tebak Lagu (`quiz.dart`, `quiz_screen.dart`) memakai `AudioPlayer` sendiri, kualitas hemat, potongan 128 KB.
- Branch `feat/playlist-pencarian-unduh-pintar`:
  - Saran pencarian: bridge `suggest` (SuggestionExtractor NewPipe), jeda 250 ms; panel juga menampilkan riwayat yang cocok dan `searchLibrary` (koleksi sendiri).
  - Playlist: tombol besar "Buat playlist" di Koleksi, tombol tambah ke playlist di pemutar, `PlaylistCover` (kolase 4 cover), urutan diseret (`movePlaylistSong`), ketuk judul = ganti nama.
  - Playlist otomatis (`auto_playlists.dart`, minimal 4 lagu): bagian hari sekarang (dari `play_log_v1`), Baru ditemukan (pertama diputar ≤14 hari dan hitungan riwayat ≤ jumlah di log), Paling sering (50), Lama tak diputar (≥3x, >30 hari). Di-cache di controller per (panjang log, riwayat, slot jam, tanggal).
  - Unduh pintar: `OfflineStore` menyimpan `smart`, `smartSkip`, `smartLimit` di `offline.json`. `pickSmartDownloads` = favorit lalu `topSongs(50)` sampai batas. Hanya lewat Wi-Fi (dicek juga per lagu di `_run`). Dihapus pengguna = masuk `smartSkip`; unduhan biasa menjadikan lagu milik pengguna. Sinkron ditunda 30 dtk setelah putar/favorit berubah.
  - Ratakan volume: `SimpleDownloader` mengambil `loudnessDb` dari respons `/youtubei/v1/player` (NewPipe tidak meneruskannya), dikirim lewat `stream` dan disimpan di `OfflineEntry`. Gain = 10^(-dB/20) hanya untuk dB > 0 (seperti YouTube). `SleepTimer` memakai `baseVolume` dari controller.
  - Lewati hening = `setSkipSilenceEnabled`. Ulangi A-B di controller (`markAB`, dihapus saat lagu ganti). Antrean: `moveInQueue`, `removeFromQueueAt`. Usap mini player memakai `previousTrack` (tanpa aturan 3 detik).
  - Pintasan ikon: `res/xml/shortcuts.xml` → `archivemusic://shortcut/<resume|favorites|offline>`; `MainActivity` menyimpan `pendingShortcut`, dikirim lewat `control` "shortcut:x" kalau Flutter siap, atau diambil `takeShortcut` di akhir `init`.
  - Ikuti artis (`artist_follow.dart`, `followed_artists_v1`): bridge `releases` (tab ALBUMS channel, cadangan tab VIDEOS), cek tiap 12 jam saat aplikasi dibuka, 2 sekaligus. Rilisan yang sudah ada saat mulai diikuti tidak ditandai baru; tanda "BARU" 14 hari. Ikut dicadangkan (`followed` di file cadangan, versi tetap 1).
  - Cadangan otomatis tiap 7 hari: bridge `saveBackup` menulis ke Download/ArchiveMusic lewat MediaStore (Android 10+), menyimpan 3 file terbaru; Android 9 ke bawah ke folder aplikasi.
- Rilis ditandatangani keystore debug PC pemilik lewat secrets (sejak v1.0.15). Jangan diganti: APK baru tidak akan bisa menimpa yang terpasang.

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
3. ~~Playlist penuh, antrean, putar berikutnya, shuffle~~ (selesai).
4. ~~Beranda dinamis, riwayat "baru diputar"~~ (selesai), ~~lirik sinkron, impor Spotify, download offline~~ (selesai).
5. README dengan demo (screenshot/GIF).
