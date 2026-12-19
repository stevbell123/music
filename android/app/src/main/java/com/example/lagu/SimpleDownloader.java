package com.example.lagu;

import org.schabi.newpipe.extractor.downloader.Downloader;
import org.schabi.newpipe.extractor.downloader.Request;
import org.schabi.newpipe.extractor.downloader.Response;
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.GZIPInputStream;

/**
 * Downloader HTTP minimal untuk NewPipeExtractor, memakai HttpURLConnection
 * bawaan Java sehingga tidak perlu library tambahan. Tanpa kode Android,
 * jadi dipakai juga oleh mesin versi PC (desktop_engine).
 */
final class SimpleDownloader extends Downloader {
    private static final String USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0";
    private static final int TIMEOUT_MS = 20_000;

    /**
     * Data "video terkait" (±350 KB) yang selalu diminta NewPipeExtractor
     * padahal tidak dipakai aplikasi ini. Dijawab kosong supaya lagu mulai
     * 3-4x lebih cepat dan hemat kuota. Pengecualian: radio (mix) memakai
     * endpoint yang sama, dikenali dari "playlistId" di isi permintaan.
     */
    private static final String RELATED_ENDPOINT = "/youtubei/v1/next";
    private static final String RELATED_STUB =
            "{\"contents\":{},\"note\":\"dilewati, data video terkait tidak dipakai\"}";

    /**
     * Kenyaringan lagu ("loudnessDb") ada di respons player YouTube, tapi
     * tidak diteruskan NewPipeExtractor. Diambil di sini supaya volume bisa
     * diratakan tanpa permintaan tambahan. Kunci: videoId.
     */
    private static final String PLAYER_ENDPOINT = "/youtubei/v1/player";
    private static final Pattern LOUDNESS =
            Pattern.compile("\"loudnessDb\"\\s*:\\s*(-?[0-9]+(?:\\.[0-9]+)?)");
    private static final Pattern VIDEO_ID =
            Pattern.compile("\"videoId\"\\s*:\\s*\"([A-Za-z0-9_-]{6,})\"");
    private static final Map<String, Double> LOUDNESS_DB = Collections.synchronizedMap(
            new LinkedHashMap<String, Double>(64, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<String, Double> eldest) {
                    return size() > 200;
                }
            });

    /** Null kalau YouTube tidak memberi angka kenyaringan untuk lagu ini. */
    static Double loudness(String videoId) {
        return LOUDNESS_DB.get(videoId);
    }

    private static void rememberLoudness(byte[] request, String body) {
        if (request == null || body == null) return;
        final Matcher id = VIDEO_ID.matcher(new String(request, StandardCharsets.UTF_8));
        final Matcher db = LOUDNESS.matcher(body);
        if (!id.find() || !db.find()) return;
        try {
            LOUDNESS_DB.put(id.group(1), Double.parseDouble(db.group(1)));
        } catch (NumberFormatException ignored) {
        }
    }

    @Override
    public Response execute(Request request) throws IOException, ReCaptchaException {
        final String url = request.url();
        if (url.contains(RELATED_ENDPOINT) && !isMixRequest(request.dataToSend())) {
            return new Response(200, "OK",
                    Collections.singletonMap("Content-Type",
                            Collections.singletonList("application/json; charset=UTF-8")),
                    RELATED_STUB, url);
        }
        final HttpURLConnection conn = (HttpURLConnection) new URL(url).openConnection();
        try {
            conn.setRequestMethod(request.httpMethod());
            conn.setConnectTimeout(TIMEOUT_MS);
            conn.setReadTimeout(TIMEOUT_MS);
            conn.setInstanceFollowRedirects(true);

            boolean hasUserAgent = false;
            for (Map.Entry<String, List<String>> header : request.headers().entrySet()) {
                if ("User-Agent".equalsIgnoreCase(header.getKey())) hasUserAgent = true;
                conn.setRequestProperty(header.getKey(), join(header.getValue()));
            }
            if (!hasUserAgent) conn.setRequestProperty("User-Agent", USER_AGENT);

            final byte[] data = request.dataToSend();
            if (data != null) {
                conn.setDoOutput(true);
                try (OutputStream out = conn.getOutputStream()) {
                    out.write(data);
                }
            }

            final int code = conn.getResponseCode();
            if (code == 429) {
                throw new ReCaptchaException("Terlalu banyak request (429)", url);
            }

            InputStream in = code >= 400 ? conn.getErrorStream() : conn.getInputStream();
            String body = "";
            if (in != null) {
                if ("gzip".equalsIgnoreCase(conn.getContentEncoding())) {
                    in = new GZIPInputStream(in);
                }
                body = readAll(in);
            }
            if (url.contains(PLAYER_ENDPOINT) && code < 400) rememberLoudness(data, body);

            final Map<String, List<String>> headers = new HashMap<>();
            for (Map.Entry<String, List<String>> e : conn.getHeaderFields().entrySet()) {
                if (e.getKey() != null) headers.put(e.getKey(), e.getValue());
            }

            return new Response(code, conn.getResponseMessage(), headers, body,
                    conn.getURL().toString());
        } finally {
            conn.disconnect();
        }
    }

    private static boolean isMixRequest(byte[] data) {
        return data != null && new String(data, StandardCharsets.UTF_8).contains("\"playlistId\"");
    }

    private static String join(List<String> values) {
        final StringBuilder sb = new StringBuilder();
        for (String v : values) {
            if (sb.length() > 0) sb.append(", ");
            sb.append(v);
        }
        return sb.toString();
    }

    private static String readAll(InputStream in) throws IOException {
        try (InputStream input = in; ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            final byte[] buffer = new byte[16 * 1024];
            int n;
            while ((n = input.read(buffer)) != -1) out.write(buffer, 0, n);
            return out.toString(StandardCharsets.UTF_8.name());
        }
    }
}
