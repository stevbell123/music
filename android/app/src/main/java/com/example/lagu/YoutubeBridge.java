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

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.net.URL;
import java.util.ArrayList;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;

import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Jembatan Flutter ke NewPipeExtractor ({@link NewPipeCore}) dan fitur khusus
 * Android (folder, equalizer, widget, cadangan, pintasan).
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
    private final Context context;
    private final ExecutorService executor = Executors.newFixedThreadPool(6);
    private final AudioEffects effects = new AudioEffects();
    private final AtomicInteger latestUrgent = new AtomicInteger();
    private final Handler main = new Handler(Looper.getMainLooper());

    YoutubeBridge(Context context) {
        this.context = context.getApplicationContext();
        NewPipeCore.init();
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "search": {
                final String query = call.argument("query");
                run(result, () -> NewPipeCore.search(query == null ? "" : query));
                break;
            }
            case "stream": {
                final String videoId = call.argument("videoId");
                final String quality = call.argument("quality");
                final boolean urgent = Boolean.TRUE.equals(call.argument("urgent"));
                final int ticket = urgent ? latestUrgent.incrementAndGet() : 0;
                run(result, () -> NewPipeCore.stream(videoId, quality == null ? "high" : quality,
                        () -> urgent && ticket != latestUrgent.get()));
                break;
            }
            case "suggest": {
                final String query = call.argument("query");
                run(result, () -> NewPipeCore.suggest(query == null ? "" : query));
                break;
            }
            case "releases": {
                final String name = call.argument("name");
                final String url = call.argument("url");
                run(result, () -> NewPipeCore.releases(name, url));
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
                run(result, () -> NewPipeCore.searchArtists(query));
                break;
            }
            case "searchAlbums": {
                final String query = call.argument("query");
                run(result, () -> NewPipeCore.searchAlbums(query));
                break;
            }
            case "album": {
                final String url = call.argument("url");
                run(result, () -> NewPipeCore.album(url));
                break;
            }
            case "mix": {
                final String videoId = call.argument("videoId");
                run(result, () -> NewPipeCore.mix(videoId));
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
                result.success(NewPipeCore.EXTRACTOR_VERSION);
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

}
