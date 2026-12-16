package com.example.lagu;

import androidx.annotation.NonNull;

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

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        if (bridge == null) bridge = new YoutubeBridge(getApplicationContext());
        final MethodChannel channel = new MethodChannel(
                flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL);
        channel.setMethodCallHandler(bridge);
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
    }
}
