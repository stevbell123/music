package com.example.lagu;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.net.ConnectivityManager;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import org.schabi.newpipe.extractor.Image;
import org.schabi.newpipe.extractor.InfoItem;
import org.schabi.newpipe.extractor.NewPipe;
import org.schabi.newpipe.extractor.ServiceList;
import org.schabi.newpipe.extractor.channel.ChannelInfo;
import org.schabi.newpipe.extractor.channel.ChannelInfoItem;
import org.schabi.newpipe.extractor.channel.tabs.ChannelTabInfo;
import org.schabi.newpipe.extractor.channel.tabs.ChannelTabs;
import org.schabi.newpipe.extractor.linkhandler.ListLinkHandler;
import org.schabi.newpipe.extractor.localization.ContentCountry;
import org.schabi.newpipe.extractor.localization.Localization;
import org.schabi.newpipe.extractor.playlist.PlaylistInfo;
import org.schabi.newpipe.extractor.playlist.PlaylistInfoItem;
import org.schabi.newpipe.extractor.search.SearchExtractor;
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper;
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory;
import org.schabi.newpipe.extractor.stream.AudioStream;
import org.schabi.newpipe.extractor.stream.AudioTrackType;
import org.schabi.newpipe.extractor.stream.DeliveryMethod;
import org.schabi.newpipe.extractor.stream.StreamInfo;
import org.schabi.newpipe.extractor.stream.StreamInfoItem;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.BooleanSupplier;

import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Jembatan Flutter ke NewPipeExtractor.
 *
 * Method:
 *  - search {query}            -> List lagu dari YouTube Music
 *  - stream {videoId, quality, urgent} -> URL audio + header untuk pemutar.
 *    urgent = ketukan pengguna; permintaan urgent yang lebih lama dibatalkan
 *  - suggest {query}           -> saran kata kunci pencarian (List String)
 *  - searchArtists {query}     -> List artis {name, url, thumbnail}
 *  - releases {name, url}      -> {url, items}: album & single terbaru artis
 *  - searchAlbums {query}      -> List album {title, artist, url, thumbnail}
 *  - album {url}               -> List lagu dalam album
 *  - mix {videoId}             -> List lagu yang mirip (radio)
 *  - dirs                      -> folder penyimpanan aplikasi
 *  - equalizer {...}           -> lihat {@link AudioEffects}
 *  - widget {...}              -> perbarui {@link PlayerWidget}
 *  - saveBackup {name, text, keep} -> simpan cadangan ke Download/ArchiveMusic
 *  - takeShortcut              -> pintasan ikon yang membuka aplikasi (atau null)
 *  - version                   -> versi NewPipeExtractor (untuk layar tes)
 *  - isMetered                 -> true kalau pakai data seluler / hotspot berbayar
 */
final class YoutubeBridge implements MethodChannel.MethodCallHandler {
    static final String EXTRACTOR_VERSION = "v0.27.1";

    /** YouTube kadang menolak link (403); link baru biasanya diterima. */
    private static final int MAX_LINK_ATTEMPTS = 4;
    private static final int PROBE_TIMEOUT_MS = 5_000;

    private static volatile boolean initialized = false;

    private final Context context;
    private final ExecutorService executor = Executors.newFixedThreadPool(6);
    private final AudioEffects effects = new AudioEffects();
    private final AtomicInteger latestUrgent = new AtomicInteger();
    private final Handler main = new Handler(Looper.getMainLooper());

    YoutubeBridge(Context context) {
        this.context = context.getApplicationContext();
        ensureInit();
    }

    private static synchronized void ensureInit() {
        if (initialized) return;
        NewPipe.init(new SimpleDownloader(), new Localization("id", "ID"),
                new ContentCountry("ID"));
        initialized = true;
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "search": {
                final String query = call.argument("query");
                run(result, () -> search(query == null ? "" : query));
                break;
            }
            case "stream": {
                final String videoId = call.argument("videoId");
                final String quality = call.argument("quality");
                final boolean urgent = Boolean.TRUE.equals(call.argument("urgent"));
                final int ticket = urgent ? latestUrgent.incrementAndGet() : 0;
                run(result, () -> stream(videoId, quality == null ? "high" : quality,
                        () -> urgent && ticket != latestUrgent.get()));
                break;
            }
            case "suggest": {
                final String query = call.argument("query");
                run(result, () -> ServiceList.YouTube.getSuggestionExtractor()
                        .suggestionList(query == null ? "" : query));
                break;
            }
            case "releases": {
                final String name = call.argument("name");
                final String url = call.argument("url");
                run(result, () -> releases(name, url));
                break;
            }
            case "saveBackup": {
                final String name = call.argument("name");
                final String text = call.argument("text");
                final Integer keep = call.argument("keep");
                run(result, () -> saveBackup(name, text, keep == null ? 3 : keep));
                break;
            }
            case "takeShortcut":
                result.success(MainActivity.takeShortcut());
                break;
            case "searchArtists": {
                final String query = call.argument("query");
                run(result, () -> searchArtists(query));
                break;
            }
            case "searchAlbums": {
                final String query = call.argument("query");
                run(result, () -> searchAlbums(query));
                break;
            }
            case "album": {
                final String url = call.argument("url");
                run(result, () -> songs(PlaylistInfo.getInfo(ServiceList.YouTube, url)
                        .getRelatedItems()));
                break;
            }
            case "mix": {
                final String videoId = call.argument("videoId");
                // "RDAMVM" = radio YouTube Music untuk satu lagu.
                run(result, () -> songs(PlaylistInfo.getInfo(ServiceList.YouTube,
                        "https://www.youtube.com/watch?v=" + videoId
                                + "&list=RDAMVM" + videoId).getRelatedItems()));
                break;
            }
            case "dirs": {
                final Map<String, String> dirs = new HashMap<>();
                dirs.put("files", context.getFilesDir().getPath());
                // Lagu unduhan besar: jangan ikut backup otomatis Google.
                dirs.put("noBackup", context.getNoBackupFilesDir().getPath());
                dirs.put("cache", context.getCacheDir().getPath());
                result.success(dirs);
                break;
            }
            case "equalizer":
                result.success(effects.apply(call));
                break;
            case "widget":
                PlayerWidget.update(context, executor, call);
                result.success(null);
                break;
            case "isMetered": {
                final ConnectivityManager cm =
                        (ConnectivityManager) context.getSystemService(Context.CONNECTIVITY_SERVICE);
                // Kalau tidak bisa dicek, anggap berbayar supaya hemat.
                result.success(cm == null || cm.isActiveNetworkMetered());
                break;
            }
            case "version":
                result.success(EXTRACTOR_VERSION);
                break;
            default:
                result.notImplemented();
        }
    }

    private interface Job {
        Object run() throws Exception;
    }

    /** Jalankan di thread background, kirim hasil kembali di main thread. */
    private void run(MethodChannel.Result result, Job job) {
        executor.execute(() -> {
            try {
                final Object value = job.run();
                main.post(() -> result.success(value));
            } catch (Throwable t) {
                final String message = t.getClass().getSimpleName()
                        + (t.getMessage() != null ? ": " + t.getMessage() : "");
                main.post(() -> result.error("EXTRACT_FAILED", message, null));
            }
        });
    }

    private List<Map<String, Object>> search(String query) throws Exception {
        List<Map<String, Object>> songs;
        try {
            songs = searchWithFilter(query, YoutubeSearchQueryHandlerFactory.MUSIC_SONGS);
        } catch (Exception e) {
            songs = Collections.emptyList();
        }
        // Cadangan: pencarian YouTube biasa kalau YouTube Music kosong/gagal.
        if (songs.isEmpty()) {
            songs = searchWithFilter(query, YoutubeSearchQueryHandlerFactory.VIDEOS);
        }
        return songs;
    }

    private List<Map<String, Object>> searchWithFilter(String query, String filter)
            throws Exception {
        return songs(searchItems(query, filter));
    }

    private static List<Map<String, Object>> songs(List<? extends InfoItem> items)
            throws Exception {
        final List<Map<String, Object>> out = new ArrayList<>();
        for (InfoItem item : items) {
            if (!(item instanceof StreamInfoItem)) continue;
            final StreamInfoItem s = (StreamInfoItem) item;
            final Map<String, Object> map = new HashMap<>();
            map.put("videoId", ServiceList.YouTube.getStreamLHFactory().getId(s.getUrl()));
            map.put("title", s.getName());
            map.put("artist", cleanArtist(s.getUploaderName()));
            map.put("durationSec", s.getDuration());
            map.put("thumbnail", bestImage(s.getThumbnails()));
            out.add(map);
        }
        return out;
    }

    private List<Map<String, Object>> searchArtists(String query) throws Exception {
        final List<Map<String, Object>> out = new ArrayList<>();
        for (InfoItem item : searchItems(query, YoutubeSearchQueryHandlerFactory.MUSIC_ARTISTS)) {
            if (!(item instanceof ChannelInfoItem)) continue;
            final Map<String, Object> map = new HashMap<>();
            map.put("name", item.getName());
            map.put("url", item.getUrl());
            map.put("thumbnail", bestImage(item.getThumbnails()));
            out.add(map);
        }
        return out;
    }

    private List<Map<String, Object>> searchAlbums(String query) throws Exception {
        final List<Map<String, Object>> out = new ArrayList<>();
        for (InfoItem item : searchItems(query, YoutubeSearchQueryHandlerFactory.MUSIC_ALBUMS)) {
            if (!(item instanceof PlaylistInfoItem)) continue;
            final Map<String, Object> map = new HashMap<>();
            map.put("title", item.getName());
            map.put("artist", cleanArtist(((PlaylistInfoItem) item).getUploaderName()));
            map.put("url", item.getUrl());
            map.put("thumbnail", bestImage(item.getThumbnails()));
            out.add(map);
        }
        return out;
    }

    /**
     * Rilisan terbaru artis dari tab "Rilisan" channel resminya (terbaru
     * dulu). Hasil pencarian artis YouTube Music menunjuk ke channel
     * "- Topic" yang tidak punya tab, jadi channel resmi dicari lewat nama:
     * channel bercentang dengan nama yang sama persis.
     * Mengembalikan {url: link channel yang dipakai, items: [...]}.
     */
    private Map<String, Object> releases(@Nullable String name, @Nullable String url)
            throws Exception {
        ChannelInfo channel = null;
        if (url != null) {
            final ChannelInfo saved = ChannelInfo.getInfo(ServiceList.YouTube, url);
            if (releaseTab(saved) != null) channel = saved;
        }
        if (channel == null && name != null) {
            final String found = findArtistChannel(name);
            if (found != null) channel = ChannelInfo.getInfo(ServiceList.YouTube, found);
        }
        final Map<String, Object> result = new HashMap<>();
        final List<Map<String, Object>> out = new ArrayList<>();
        result.put("items", out);
        final ListLinkHandler tab = channel == null ? null : releaseTab(channel);
        if (tab == null) return result;
        result.put("url", channel.getUrl());
        for (InfoItem item : ChannelTabInfo.getInfo(ServiceList.YouTube, tab).getRelatedItems()) {
            final Map<String, Object> map = new HashMap<>();
            map.put("title", item.getName());
            map.put("artist", cleanArtist(channel.getName()));
            map.put("url", item.getUrl());
            map.put("thumbnail", bestImage(item.getThumbnails()));
            if (item instanceof PlaylistInfoItem) {
                map.put("kind", "album");
            } else if (item instanceof StreamInfoItem) {
                map.put("kind", "song");
                map.put("videoId", ServiceList.YouTube.getStreamLHFactory().getId(item.getUrl()));
                map.put("durationSec", ((StreamInfoItem) item).getDuration());
            } else {
                continue;
            }
            out.add(map);
            if (out.size() >= 12) break;
        }
        return result;
    }

    /** Tab rilisan (album & single), atau tab video kalau tidak ada. */
    @Nullable
    private static ListLinkHandler releaseTab(ChannelInfo channel) {
        ListLinkHandler videos = null;
        for (ListLinkHandler tab : channel.getTabs()) {
            final List<String> filters = tab.getContentFilters();
            if (filters.contains(ChannelTabs.ALBUMS)) return tab;
            if (filters.contains(ChannelTabs.VIDEOS)) videos = tab;
        }
        return videos;
    }

    /** Channel resmi artis: bercentang dan namanya sama persis. */
    @Nullable
    private static String findArtistChannel(String name) throws Exception {
        final String wanted = name.trim();
        String fallback = null;
        for (InfoItem item : searchItems(wanted, YoutubeSearchQueryHandlerFactory.CHANNELS)) {
            if (!(item instanceof ChannelInfoItem)) continue;
            final ChannelInfoItem c = (ChannelInfoItem) item;
            if (!wanted.equalsIgnoreCase(c.getName().trim())) continue;
            if (c.isVerified()) return c.getUrl();
            if (fallback == null) fallback = c.getUrl();
        }
        return fallback;
    }

    private static final String BACKUP_PREFIX = "ArchiveMusic-cadangan-";

    /**
     * Simpan cadangan ke folder Download/ArchiveMusic supaya tetap ada walau
     * aplikasi di-uninstall. Hanya [keep] file terbaru milik aplikasi ini
     * yang disimpan. Android 9 ke bawah: folder aplikasi di memori HP.
     * Mengembalikan lokasi file untuk ditampilkan.
     */
    private String saveBackup(String name, String text, int keep) throws IOException {
        final byte[] data = text.getBytes(StandardCharsets.UTF_8);
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            final File dir = new File(context.getExternalFilesDir(null), "cadangan");
            if (!dir.isDirectory() && !dir.mkdirs()) throw new IOException("Folder tidak bisa dibuat");
            try (OutputStream out = new FileOutputStream(new File(dir, name))) {
                out.write(data);
            }
            final File[] files = dir.listFiles((d, n) -> n.startsWith(BACKUP_PREFIX));
            if (files != null) {
                Arrays.sort(files, (a, b) -> b.getName().compareTo(a.getName()));
                for (int i = keep; i < files.length; i++) {
                    //noinspection ResultOfMethodCallIgnored
                    files[i].delete();
                }
            }
            return new File(dir, name).getPath();
        }

        final ContentResolver resolver = context.getContentResolver();
        final Uri collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY);
        final String folder = Environment.DIRECTORY_DOWNLOADS + "/ArchiveMusic/";
        // Hanya file buatan aplikasi ini yang terlihat (tanpa izin tambahan).
        final List<String> names = new ArrayList<>();
        final List<Long> ids = new ArrayList<>();
        try (Cursor c = resolver.query(collection,
                new String[]{MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME},
                MediaStore.MediaColumns.RELATIVE_PATH + "=?", new String[]{folder},
                MediaStore.MediaColumns.DISPLAY_NAME + " DESC")) {
            while (c != null && c.moveToNext()) {
                ids.add(c.getLong(0));
                names.add(c.getString(1));
            }
        }
        Uri target = null;
        final int existing = names.indexOf(name);
        if (existing >= 0) {
            target = Uri.withAppendedPath(collection, String.valueOf(ids.get(existing)));
        } else {
            final ContentValues values = new ContentValues();
            values.put(MediaStore.MediaColumns.DISPLAY_NAME, name);
            values.put(MediaStore.MediaColumns.MIME_TYPE, "application/json");
            values.put(MediaStore.MediaColumns.RELATIVE_PATH, folder);
            target = resolver.insert(collection, values);
            if (target == null) throw new IOException("File cadangan tidak bisa dibuat");
            names.add(0, name);
            ids.add(0, -1L);
        }
        try (OutputStream out = resolver.openOutputStream(target, "wt")) {
            if (out == null) throw new IOException("File cadangan tidak bisa ditulis");
            out.write(data);
        }
        // Urut nama = urut tanggal (nama berisi tanggal).
        final List<Integer> order = new ArrayList<>();
        for (int i = 0; i < names.size(); i++) {
            if (names.get(i) != null && names.get(i).startsWith(BACKUP_PREFIX)) order.add(i);
        }
        order.sort((a, b) -> names.get(b).compareTo(names.get(a)));
        for (int i = keep; i < order.size(); i++) {
            final long id = ids.get(order.get(i));
            if (id >= 0) {
                resolver.delete(Uri.withAppendedPath(collection, String.valueOf(id)), null, null);
            }
        }
        return folder + name;
    }

    private static List<InfoItem> searchItems(String query, String filter) throws Exception {
        final SearchExtractor extractor = ServiceList.YouTube.getSearchExtractor(
                query, Collections.singletonList(filter), "");
        extractor.fetchPage();
        return extractor.getInitialPage().getItems();
    }

    private Map<String, Object> stream(String videoId, String quality,
                                       BooleanSupplier cancelled) throws Exception {
        if (videoId == null || videoId.isEmpty()) {
            throw new IllegalArgumentException("videoId kosong");
        }
        String problem = "";
        for (int attempt = 0; attempt < MAX_LINK_ATTEMPTS; attempt++) {
            if (cancelled.getAsBoolean()) throw new IOException("dibatalkan");
            final Map<String, Object> map = extractStream(videoId, quality);
            final Double loudness = SimpleDownloader.loudness(videoId);
            if (loudness != null) map.put("loudnessDb", loudness);
            try {
                final long length = probeLength(
                        (String) map.get("url"), (String) map.get("userAgent"));
                map.put("contentLength", length);
                return map;
            } catch (IOException e) {
                problem = e.getMessage() != null ? e.getMessage() : e.getClass().getSimpleName();
            }
        }
        throw new IOException("Server audio YouTube menolak (" + problem + ")");
    }

    /**
     * Uji link dengan meminta 2 byte pertama. Mengembalikan ukuran seluruh
     * file, atau melempar IOException kalau link ditolak.
     */
    private static long probeLength(String url, @Nullable String userAgent) throws IOException {
        final HttpURLConnection conn = (HttpURLConnection) new URL(url).openConnection();
        try {
            conn.setConnectTimeout(PROBE_TIMEOUT_MS);
            conn.setReadTimeout(PROBE_TIMEOUT_MS);
            conn.setRequestProperty("Accept-Encoding", "identity");
            conn.setRequestProperty("Range", "bytes=0-1");
            if (userAgent != null) conn.setRequestProperty("User-Agent", userAgent);
            final int code = conn.getResponseCode();
            // Contoh: "bytes 0-1/3347570"
            final String range = conn.getHeaderField("Content-Range");
            if (code != HttpURLConnection.HTTP_PARTIAL || range == null) {
                throw new IOException("HTTP " + code);
            }
            try {
                return Long.parseLong(range.substring(range.lastIndexOf('/') + 1).trim());
            } catch (NumberFormatException e) {
                throw new IOException("ukuran file tidak diketahui", e);
            }
        } finally {
            conn.disconnect();
        }
    }

    private Map<String, Object> extractStream(String videoId, String quality) throws Exception {
        final StreamInfo info = StreamInfo.getInfo(ServiceList.YouTube,
                "https://www.youtube.com/watch?v=" + videoId);

        // Kandidat: progressive HTTP, audio asli (bukan dubbing).
        final List<AudioStream> candidates = new ArrayList<>();
        for (AudioStream a : info.getAudioStreams()) {
            if (a.getDeliveryMethod() != DeliveryMethod.PROGRESSIVE_HTTP || !a.isUrl()) continue;
            final AudioTrackType type = a.getAudioTrackType();
            if (type != null && type != AudioTrackType.ORIGINAL) continue;
            candidates.add(a);
        }
        if (candidates.isEmpty()) {
            throw new IllegalStateException("Tidak ada stream audio yang bisa diputar");
        }

        AudioStream chosen = candidates.get(0);
        for (AudioStream a : candidates) {
            switch (quality) {
                case "saver":
                    if (a.getAverageBitrate() < chosen.getAverageBitrate()) chosen = a;
                    break;
                case "compat":
                    // M4A (AAC) dulu, bitrate tertinggi; paling aman untuk ExoPlayer.
                    if (compatScore(a) > compatScore(chosen)) chosen = a;
                    break;
                case "balanced":
                    // Target ±70 kbps; Opus lebih diutamakan karena paling efisien.
                    if (balancedScore(a) < balancedScore(chosen)) chosen = a;
                    break;
                default: // high
                    if (a.getAverageBitrate() > chosen.getAverageBitrate()) chosen = a;
            }
        }

        final String url = chosen.getContent();
        final Map<String, Object> map = new HashMap<>();
        map.put("url", url);
        map.put("bitrateKbps", chosen.getAverageBitrate() > 0 ? chosen.getAverageBitrate() : 0);
        map.put("format", chosen.getFormat() != null ? chosen.getFormat().getName() : "?");
        map.put("mimeType", chosen.getFormat() != null
                ? chosen.getFormat().getMimeType() : "audio/mp4");
        map.put("itag", chosen.getItag());
        map.put("title", info.getName());
        map.put("artist", cleanArtist(info.getUploaderName()));
        map.put("durationSec", info.getDuration());
        map.put("thumbnail", bestImage(info.getThumbnails()));
        // Server audio YouTube mengecek User-Agent harus sama dengan client
        // yang meminta link-nya (saat ini client VISIONOS).
        if (YoutubeParsingHelper.isVisionOsStreamingUrl(url)) {
            map.put("userAgent",
                    YoutubeParsingHelper.getVisionOsUserAgent(NewPipe.getPreferredLocalization()));
        }
        return map;
    }

    private static int compatScore(AudioStream a) {
        final boolean m4a = a.getFormat() != null
                && a.getFormat().getName() != null
                && a.getFormat().getName().toLowerCase(Locale.ROOT).contains("m4a");
        return (m4a ? 100000 : 0) + Math.max(a.getAverageBitrate(), 0);
    }

    /** Makin kecil makin cocok untuk mode Seimbang. */
    private static int balancedScore(AudioStream a) {
        final int bitrate = a.getAverageBitrate() > 0 ? a.getAverageBitrate() : 128;
        final boolean opus = a.getFormat() != null
                && a.getFormat().getName() != null
                && a.getFormat().getName()
                .toLowerCase(Locale.ROOT).contains("opus");
        return Math.abs(bitrate - 70) + (opus ? 0 : 25);
    }

    @Nullable
    private static String bestImage(@Nullable List<Image> images) {
        if (images == null || images.isEmpty()) return null;
        Image best = images.get(0);
        for (Image img : images) {
            if (img.getHeight() > best.getHeight()) best = img;
        }
        return best.getUrl();
    }

    private static String cleanArtist(@Nullable String uploader) {
        if (uploader == null) return "Unknown";
        return uploader.replace(" - Topic", "").trim();
    }
}
