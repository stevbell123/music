package com.example.lagu;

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

import java.io.IOException;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.function.BooleanSupplier;

/**
 * Semua pekerjaan NewPipeExtractor dalam Java murni (tanpa Android), supaya
 * dipakai bersama oleh aplikasi HP ({@link YoutubeBridge}) dan mesin versi
 * PC (desktop_engine). Hasilnya Map/List sederhana yang bisa dikirim ke
 * Flutter lewat MethodChannel maupun JSON.
 */
final class NewPipeCore {
    static final String EXTRACTOR_VERSION = "v0.27.1";

    /** YouTube kadang menolak link (403); link baru biasanya diterima. */
    private static final int MAX_LINK_ATTEMPTS = 4;
    private static final int PROBE_TIMEOUT_MS = 5_000;

    private static volatile boolean initialized = false;

    private NewPipeCore() {
    }

    static synchronized void init() {
        if (initialized) return;
        NewPipe.init(new SimpleDownloader(), new Localization("id", "ID"),
                new ContentCountry("ID"));
        initialized = true;
    }

    static List<String> suggest(String query) throws Exception {
        return ServiceList.YouTube.getSuggestionExtractor().suggestionList(query);
    }

    static List<Map<String, Object>> album(String url) throws Exception {
        return songs(PlaylistInfo.getInfo(ServiceList.YouTube, url).getRelatedItems());
    }

    /** Lagu yang mirip ("RDAMVM" = radio YouTube Music untuk satu lagu). */
    static List<Map<String, Object>> mix(String videoId) throws Exception {
        return songs(PlaylistInfo.getInfo(ServiceList.YouTube,
                "https://www.youtube.com/watch?v=" + videoId
                        + "&list=RDAMVM" + videoId).getRelatedItems());
    }

    static List<Map<String, Object>> search(String query) throws Exception {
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

    private static List<Map<String, Object>> searchWithFilter(String query, String filter)
            throws Exception {
        return songs(searchItems(query, filter));
    }

    static List<Map<String, Object>> songs(List<? extends InfoItem> items)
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

    static List<Map<String, Object>> searchArtists(String query) throws Exception {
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

    static List<Map<String, Object>> searchAlbums(String query) throws Exception {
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
    static Map<String, Object> releases(String name, String url)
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

    private static List<InfoItem> searchItems(String query, String filter) throws Exception {
        final SearchExtractor extractor = ServiceList.YouTube.getSearchExtractor(
                query, Collections.singletonList(filter), "");
        extractor.fetchPage();
        return extractor.getInitialPage().getItems();
    }

    static Map<String, Object> stream(String videoId, String quality,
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
    private static long probeLength(String url, String userAgent) throws IOException {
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

    private static Map<String, Object> extractStream(String videoId, String quality) throws Exception {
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

    private static String bestImage(List<Image> images) {
        if (images == null || images.isEmpty()) return null;
        Image best = images.get(0);
        for (Image img : images) {
            if (img.getHeight() > best.getHeight()) best = img;
        }
        return best.getUrl();
    }

    private static String cleanArtist(String uploader) {
        if (uploader == null) return "Unknown";
        return uploader.replace(" - Topic", "").trim();
    }
}
