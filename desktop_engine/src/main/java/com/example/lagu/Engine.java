package com.example.lagu;

import com.grack.nanojson.JsonObject;
import com.grack.nanojson.JsonParser;
import com.grack.nanojson.JsonWriter;

import java.io.BufferedReader;
import java.io.FileDescriptor;
import java.io.FileOutputStream;
import java.io.InputStreamReader;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Mesin ArchiveMusic untuk versi PC. Aplikasi Flutter menjalankan program
 * ini lalu mengirim satu perintah JSON per baris lewat stdin:
 *
 *   {"id": 1, "method": "search", "args": {"query": "tulus"}}
 *
 * Balasannya satu baris JSON di stdout: {"id": 1, "result": ...} atau
 * {"id": 1, "error": "pesan"}. Method dan isinya sama dengan
 * {@link YoutubeBridge} di HP, karena keduanya memakai {@link NewPipeCore}.
 *
 * Program berhenti sendiri saat stdin tertutup (aplikasi ditutup), jadi
 * tidak ada Java yang tertinggal di latar belakang.
 */
public final class Engine {
    private static final AtomicInteger latestUrgent = new AtomicInteger();

    private Engine() {
    }

    public static void main(String[] args) throws Exception {
        // stdout khusus balasan; tulisan lain (log library) dialihkan ke stderr.
        final PrintStream out = new PrintStream(
                new FileOutputStream(FileDescriptor.out), false, StandardCharsets.UTF_8);
        System.setOut(System.err);
        NewPipeCore.init();

        final ExecutorService pool = Executors.newFixedThreadPool(4, r -> {
            final Thread t = new Thread(r, "mesin");
            t.setDaemon(true);
            return t;
        });
        final BufferedReader in = new BufferedReader(
                new InputStreamReader(System.in, StandardCharsets.UTF_8));
        String line;
        while ((line = in.readLine()) != null) {
            if (line.isBlank()) continue;
            final JsonObject request;
            try {
                request = JsonParser.object().from(line);
            } catch (Exception e) {
                System.err.println("Perintah tidak valid: " + line);
                continue;
            }
            final long id = request.getLong("id");
            final String method = request.getString("method", "");
            final JsonObject a = request.getObject("args");
            // Ketukan terbaru membatalkan permintaan "urgent" sebelumnya.
            final int ticket = "stream".equals(method) && a.getBoolean("urgent", false)
                    ? latestUrgent.incrementAndGet() : 0;
            pool.execute(() -> {
                final Map<String, Object> reply = new LinkedHashMap<>();
                reply.put("id", id);
                try {
                    reply.put("result", call(method, a, ticket));
                } catch (Throwable t) {
                    reply.put("error", t.getClass().getSimpleName()
                            + (t.getMessage() != null ? ": " + t.getMessage() : ""));
                }
                final String json = JsonWriter.string(reply);
                synchronized (out) {
                    out.println(json);
                    out.flush();
                }
            });
        }
        System.exit(0);
    }

    private static Object call(String method, JsonObject a, int ticket) throws Exception {
        switch (method) {
            case "search":
                return NewPipeCore.search(a.getString("query", ""));
            case "suggest":
                return NewPipeCore.suggest(a.getString("query", ""));
            case "searchArtists":
                return NewPipeCore.searchArtists(a.getString("query", ""));
            case "searchAlbums":
                return NewPipeCore.searchAlbums(a.getString("query", ""));
            case "album":
                return NewPipeCore.album(a.getString("url"));
            case "mix":
                return NewPipeCore.mix(a.getString("videoId"));
            case "releases":
                return NewPipeCore.releases(a.getString("name"), a.getString("url"));
            case "stream":
                return NewPipeCore.stream(a.getString("videoId"), a.getString("quality", "high"),
                        () -> ticket != 0 && ticket != latestUrgent.get());
            case "version":
                return NewPipeCore.EXTRACTOR_VERSION;
            case "ping":
                return "pong";
            default:
                throw new IllegalArgumentException("Method tidak dikenal: " + method);
        }
    }
}
