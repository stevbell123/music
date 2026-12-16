package com.example.lagu;

import android.media.audiofx.BassBoost;
import android.media.audiofx.Equalizer;

import java.util.List;

import io.flutter.plugin.common.MethodCall;

/**
 * Equalizer & bass boost bawaan Android, ditempel ke sesi audio pemutar.
 * Efek hanya dibuat saat dinyalakan, jadi tanpa equalizer tidak ada beban.
 */
final class AudioEffects {
    /** Frekuensi acuan (Hz) untuk lima penggeser di aplikasi. */
    private static final double[] REFERENCE_HZ = {60, 230, 910, 3600, 14000};

    private int session = 0;
    private Equalizer equalizer;
    private BassBoost bassBoost;

    /**
     * Argumen: session, enabled, gains (5 angka dalam milibel), bass (0-1000).
     * False kalau HP tidak mendukung equalizer.
     */
    boolean apply(MethodCall call) {
        final Integer newSession = call.argument("session");
        final boolean enabled = Boolean.TRUE.equals(call.argument("enabled"));
        final List<Integer> gains = call.argument("gains");
        final Integer bass = call.argument("bass");
        try {
            if (!enabled || newSession == null || newSession == 0) {
                release();
                return true;
            }
            if (newSession != session || equalizer == null) {
                release();
                equalizer = new Equalizer(0, newSession);
                session = newSession;
            }
            final short[] range = equalizer.getBandLevelRange();
            for (short band = 0; band < equalizer.getNumberOfBands(); band++) {
                final double hz = equalizer.getCenterFreq(band) / 1000.0;
                final int level = (int) Math.round(gainAt(hz, gains));
                equalizer.setBandLevel(band,
                        (short) Math.max(range[0], Math.min(range[1], level)));
            }
            equalizer.setEnabled(true);
        } catch (RuntimeException e) {
            release();
            return false;
        }
        applyBass(bass == null ? 0 : bass);
        return true;
    }

    /** Bass boost tidak ada di semua HP; tanpa itu equalizer tetap jalan. */
    private void applyBass(int strength) {
        try {
            if (bassBoost == null) {
                if (strength <= 0) return;
                bassBoost = new BassBoost(0, session);
            }
            bassBoost.setStrength((short) Math.max(0, Math.min(1000, strength)));
            bassBoost.setEnabled(strength > 0);
        } catch (RuntimeException e) {
            bassBoost = null;
        }
    }

    /** Interpolasi (skala logaritmik) antara dua frekuensi acuan terdekat. */
    private static double gainAt(double hz, List<Integer> gains) {
        if (hz <= REFERENCE_HZ[0]) return gains.get(0);
        for (int i = 1; i < REFERENCE_HZ.length; i++) {
            if (hz <= REFERENCE_HZ[i]) {
                final double t = Math.log(hz / REFERENCE_HZ[i - 1])
                        / Math.log(REFERENCE_HZ[i] / REFERENCE_HZ[i - 1]);
                return gains.get(i - 1) + t * (gains.get(i) - gains.get(i - 1));
            }
        }
        return gains.get(REFERENCE_HZ.length - 1);
    }

    private void release() {
        if (equalizer != null) equalizer.release();
        if (bassBoost != null) bassBoost.release();
        equalizer = null;
        bassBoost = null;
        session = 0;
    }
}
