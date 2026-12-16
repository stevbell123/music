package com.example.lagu;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Handler;
import android.os.Looper;
import android.widget.RemoteViews;

import androidx.annotation.Nullable;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.URL;
import java.net.URLConnection;
import java.util.Objects;
import java.util.concurrent.Executor;

import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Widget layar utama: cover, judul, artis, dan tombol sebelumnya / putar /
 * berikutnya. Tidak punya timer; hanya digambar ulang saat lagu atau status
 * putar berubah, jadi tidak memakan baterai.
 */
public class PlayerWidget extends AppWidgetProvider {
    private static final String ACTION = "com.example.lagu.WIDGET_CONTROL";
    private static final String EXTRA_COMMAND = "command";
    private static final int ART_PX = 240;

    /** Jalur ke Flutter. Null = aplikasi tidak berjalan. */
    static MethodChannel channel;

    // Keadaan terakhir (hanya disentuh dari main thread).
    private static String title;
    private static String artist;
    private static boolean playing;
    private static String artUrl;
    private static Bitmap art;

    @Override
    public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        render(context);
        // Widget baru dipasang saat lagu jalan: minta Flutter kirim cover.
        if (channel != null) channel.invokeMethod("control", "refreshWidget");
    }

    @Override
    public void onReceive(Context context, Intent intent) {
        super.onReceive(context, intent);
        if (!ACTION.equals(intent.getAction())) return;
        if (channel != null) {
            channel.invokeMethod("control", intent.getStringExtra(EXTRA_COMMAND));
        } else {
            // Proses sudah dimatikan sistem: pasang ulang tombol supaya
            // ketukan berikutnya membuka aplikasi.
            render(context);
        }
    }

    static void update(Context context, Executor executor, MethodCall call) {
        title = call.argument("title");
        artist = call.argument("artist");
        playing = Boolean.TRUE.equals(call.argument("playing"));
        final String url = call.argument("art");
        if (!Objects.equals(url, artUrl)) {
            artUrl = url;
            art = null;
        }
        if (widgetIds(context).length == 0) return;
        render(context);
        if (art != null || url == null) return;
        executor.execute(() -> {
            final Bitmap bitmap = loadArt(url);
            new Handler(Looper.getMainLooper()).post(() -> {
                if (bitmap == null || !Objects.equals(url, artUrl)) return;
                art = bitmap;
                render(context);
            });
        });
    }

    private static int[] widgetIds(Context context) {
        return AppWidgetManager.getInstance(context)
                .getAppWidgetIds(new ComponentName(context, PlayerWidget.class));
    }

    private static void render(Context context) {
        final RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.player_widget);
        views.setTextViewText(R.id.widget_title, title == null ? "ArchiveMusic" : title);
        views.setTextViewText(R.id.widget_artist,
                title == null || artist == null ? "Dengar tanpa jeda." : artist);
        views.setImageViewResource(R.id.widget_play,
                playing && channel != null ? R.drawable.ic_widget_pause : R.drawable.ic_widget_play);
        views.setContentDescription(R.id.widget_play, playing ? "Jeda" : "Putar");
        if (art != null) {
            views.setImageViewBitmap(R.id.widget_art, art);
        } else {
            views.setImageViewResource(R.id.widget_art, R.drawable.ic_logo_bars);
        }
        views.setOnClickPendingIntent(R.id.widget_root, openApp(context));
        views.setOnClickPendingIntent(R.id.widget_previous, command(context, 1, "previous"));
        views.setOnClickPendingIntent(R.id.widget_play, command(context, 2, "toggle"));
        views.setOnClickPendingIntent(R.id.widget_next, command(context, 3, "next"));
        AppWidgetManager.getInstance(context)
                .updateAppWidget(new ComponentName(context, PlayerWidget.class), views);
    }

    private static PendingIntent openApp(Context context) {
        return PendingIntent.getActivity(context, 0,
                new Intent(context, MainActivity.class)
                        .setAction(Intent.ACTION_MAIN)
                        .addCategory(Intent.CATEGORY_LAUNCHER)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static PendingIntent command(Context context, int id, String command) {
        if (channel == null) return openApp(context);
        return PendingIntent.getBroadcast(context, id,
                new Intent(context, PlayerWidget.class)
                        .setAction(ACTION)
                        .putExtra(EXTRA_COMMAND, command),
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    /** Unduh (atau baca dari file://) lalu kecilkan supaya muat di RemoteViews. */
    @Nullable
    private static Bitmap loadArt(String url) {
        try {
            final URLConnection conn =
                    new URL(url.replaceAll("=w\\d+-h\\d+", "=w" + ART_PX + "-h" + ART_PX))
                            .openConnection();
            conn.setConnectTimeout(8_000);
            conn.setReadTimeout(8_000);
            final ByteArrayOutputStream out = new ByteArrayOutputStream();
            try (InputStream in = conn.getInputStream()) {
                final byte[] buffer = new byte[16 * 1024];
                int n;
                while ((n = in.read(buffer)) != -1) out.write(buffer, 0, n);
            }
            final Bitmap full = BitmapFactory.decodeByteArray(out.toByteArray(), 0, out.size());
            if (full == null) return null;
            final int side = Math.min(full.getWidth(), full.getHeight());
            final Bitmap square = Bitmap.createBitmap(full,
                    (full.getWidth() - side) / 2, (full.getHeight() - side) / 2, side, side);
            return Bitmap.createScaledBitmap(square, ART_PX, ART_PX, true);
        } catch (Exception e) {
            return null;
        }
    }
}
