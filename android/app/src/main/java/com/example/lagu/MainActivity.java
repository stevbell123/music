package com.example.lagu;

import androidx.annotation.NonNull;

import com.ryanheise.audioservice.AudioServiceActivity;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/**
 * Activity utama. Turunan dari AudioServiceActivity supaya pemutaran
 * di background (just_audio_background) tetap jalan, lalu menambahkan
 * MethodChannel ke {@link YoutubeBridge}.
 *
 * Ditulis dalam Java (bukan Kotlin) dengan sengaja: NewPipeExtractor
 * membawa kotlin-stdlib versi baru yang tidak bisa dibaca compiler
 * Kotlin bawaan proyek Flutter ini.
 */
public class MainActivity extends AudioServiceActivity {
    private static final String CHANNEL = "archivemusic/youtube";
    private YoutubeBridge bridge;

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        bridge = new YoutubeBridge(this);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler(bridge);
    }

    @Override
    protected void onDestroy() {
        if (bridge != null) bridge.shutdown();
        super.onDestroy();
    }
}
