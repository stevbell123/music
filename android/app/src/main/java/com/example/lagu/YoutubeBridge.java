package com.example.lagu;

import android.content.Context;
import android.net.ConnectivityManager;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import org.schabi.newpipe.extractor.Image;
import org.schabi.newpipe.extractor.InfoItem;
import org.schabi.newpipe.extractor.NewPipe;
import org.schabi.newpipe.extractor.ServiceList;
import org.schabi.newpipe.extractor.localization.ContentCountry;
import org.schabi.newpipe.extractor.localization.Localization;
import org.schabi.newpipe.extractor.search.SearchExtractor;
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper;
import org.schabi.newpipe.extractor.services.youtube.linkHandler.YoutubeSearchQueryHandlerFactory;
import org.schabi.newpipe.extractor.stream.AudioStream;
import org.schabi.newpipe.extractor.stream.AudioTrackType;
import org.schabi.newpipe.extractor.stream.DeliveryMethod;
import org.schabi.newpipe.extractor.stream.StreamInfo;
import org.schabi.newpipe.extractor.stream.StreamInfoItem;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Jembatan Flutter ke NewPipeExtractor.
 *
 * Method:
 *  - search {query}            -> List lagu dari YouTube Music
 *  - stream {videoId, quality} -> URL audio + header yang dibutuhkan pemutar
 *  - version                   -> versi NewPipeExtractor (untuk layar tes)
 *  - isMetered                 -> true kalau pakai data seluler / hotspot berbayar
 */
final class YoutubeBridge implements MethodChannel.MethodCallHandler {
    static final String EXTRACTOR_VERSION = "v0.27.1";

    private static volatile boolean initialized = false;

    private final Context context;
    private final ExecutorService executor = Executors.newFixedThreadPool(3);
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

    void shutdown() {
        executor.shutdownNow();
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
                run(result, () -> stream(videoId, quality == null ? "high" : quality));
                break;
            }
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
        final SearchExtractor extractor = ServiceList.YouTube.getSearchExtractor(
                query, Collections.singletonList(filter), "");
        extractor.fetchPage();

        final List<Map<String, Object>> out = new ArrayList<>();
        for (InfoItem item : extractor.getInitialPage().getItems()) {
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

    private Map<String, Object> stream(String videoId, String quality) throws Exception {
        if (videoId == null || videoId.isEmpty()) {
            throw new IllegalArgumentException("videoId kosong");
        }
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
