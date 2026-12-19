# just_audio_media_kit (salinan untuk ArchiveMusic)

Salinan [just_audio_media_kit](https://github.com/Pato05/just_audio_media_kit)
2.1.0 (public domain / Unlicense, lihat `LICENSE`).

Satu-satunya perubahan: `JustAudioMediaKit.setAudioFilter(String)` memasang
properti mpv `af` ke semua pemutar (dipakai versi PC untuk equalizer dan
lewati hening). Paket aslinya menyimpan `Player` mpv sebagai variabel
private, jadi tidak bisa dari luar.

Kalau paket asli dinaikkan versinya: salin ulang `lib/`, lalu tambahkan lagi
bagian yang ditandai "Tambahan ArchiveMusic".
