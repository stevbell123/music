package com.example.lagu;

import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.ryanheise.audioservice.AudioServiceActivity;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/**
 * Activity utama. Turunan dari AudioServiceActivity supaya pemutaran
 * di background (audio_service) tetap jalan, lalu menambahkan
 * MethodChannel ke {@link YoutubeBridge}.
 *
 * Ditulis dalam Java (bukan Kotlin) dengan sengaja: NewPipeExtractor
 * membawa kotlin-stdlib versi baru yang tidak bisa dibaca compiler
 * Kotlin bawaan proyek Flutter ini.
 */
public class MainActivity extends AudioServiceActivity {
    private static final String CHANNEL = "archivemusic/youtube";

    /**
     * Satu bridge selama proses hidup. FlutterEngine dipakai ulang oleh
     * audio_service dan tetap berjalan setelah aplikasi digeser dari daftar
     * aplikasi, jadi bridge tidak boleh dimatikan bersama Activity.
     */
    private static YoutubeBridge bridge;

    /**
     * Pintasan ikon (res/xml/shortcuts.xml) yang belum dijalankan Flutter:
     * resume, favorites, atau offline. Diambil lewat "takeShortcut" saat
     * aplikasi baru dibuka, atau dikirim langsung kalau Flutter sudah jalan.
     */
    @Nullable
    private static String pendingShortcut;
    @Nullable
    private MethodChannel channel;

    static synchronized String takeShortcut() {
        final String action = pendingShortcut;
        pendingShortcut = null;
        return action;
    }

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        // Sebelum super.onCreate: configureFlutterEngine dipanggil di dalamnya.
        rememberShortcut(getIntent());
        super.onCreate(savedInstanceState);
    }

    @Override
    protected void onNewIntent(@NonNull Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        rememberShortcut(intent);
        deliverShortcut();
    }

    private static synchronized void rememberShortcut(@Nullable Intent intent) {
        final Uri data = intent == null ? null : intent.getData();
        if (data == null || !"archivemusic".equals(data.getScheme())) return;
        if ("shortcut".equals(data.getHost())) {
            pendingShortcut = data.getLastPathSegment();
        } else if ("pair".equals(data.getHost())) {
            // Tombol "Buka di ArchiveMusic" di halaman QR dari PC.
            pendingShortcut = "pair:" + data;
        } else {
            return;
        }
        // Jangan dijalankan lagi saat Activity dibuat ulang (mis. layar diputar).
        intent.setData(null);
    }

    /** Kalau Flutter sudah siap, jalankan sekarang; kalau belum, tunggu diambil. */
    private void deliverShortcut() {
        final MethodChannel target = channel;
        final String action;
        synchronized (MainActivity.class) {
            action = pendingShortcut;
        }
        if (target == null || action == null) return;
        target.invokeMethod("control", "shortcut:" + action, new MethodChannel.Result() {
            @Override
            public void success(@Nullable Object result) {
                synchronized (MainActivity.class) {
                    if (action.equals(pendingShortcut)) pendingShortcut = null;
                }
            }

            @Override
            public void error(@NonNull String code, @Nullable String message, @Nullable Object details) {
            }

            @Override
            public void notImplemented() {
                // Flutter belum siap: nanti diambil lewat takeShortcut.
            }
        });
    }

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        if (bridge == null) bridge = new YoutubeBridge(getApplicationContext());
        final MethodChannel channel = new MethodChannel(
                flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL);
        channel.setMethodCallHandler(bridge);
        this.channel = channel;
        PlayerWidget.channel = channel;
        flutterEngine.addEngineLifecycleListener(new FlutterEngine.EngineLifecycleListener() {
            @Override
            public void onPreEngineRestart() {
            }

            @Override
            public void onEngineWillDestroy() {
                // Tombol widget kembali membuka aplikasi.
                if (PlayerWidget.channel == channel) PlayerWidget.channel = null;
            }
        });
        // Engine yang masih hidup (aplikasi digeser lalu dibuka lewat pintasan).
        deliverShortcut();
    }
}
