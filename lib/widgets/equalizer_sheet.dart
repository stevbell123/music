import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/equalizer_settings.dart';
import '../player/player_controller.dart';

Future<void> showEqualizerSheet(BuildContext context, PlayerController c) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _EqualizerSheet(controller: c),
    );

class _EqualizerSheet extends StatefulWidget {
  final PlayerController controller;
  const _EqualizerSheet({required this.controller});

  @override
  State<_EqualizerSheet> createState() => _EqualizerSheetState();
}

class _EqualizerSheetState extends State<_EqualizerSheet> {
  late EqualizerSettings _settings = widget.controller.equalizer;
  Timer? _debounce;
  bool _unsupported = false;

  void _change(EqualizerSettings settings) {
    setState(() => _settings = settings);
    // Jangan menulis pengaturan di setiap piksel gerakan jari.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), _apply);
  }

  Future<void> _apply() async {
    _debounce = null;
    final ok = await widget.controller.setEqualizer(_settings);
    if (mounted) setState(() => _unsupported = !ok);
  }

  @override
  void dispose() {
    final pending = _debounce;
    if (pending != null) {
      pending.cancel();
      final controller = widget.controller;
      final settings = _settings;
      scheduleMicrotask(() => controller.setEqualizer(settings));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Equalizer',
                  style: TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              value: s.enabled,
              onChanged: (v) => _change(s.copyWith(enabled: v)),
            ),
            if (_unsupported)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('HP ini tidak mendukung equalizer bawaan Android.',
                    style: TextStyle(color: Colors.redAccent, fontSize: 13)),
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final preset in EqualizerSettings.presets.entries)
                  ChoiceChip(
                    label: Text(preset.key),
                    selected: s.enabled && s.presetName == preset.key,
                    showCheckmark: false,
                    selectedColor: context.accent,
                    backgroundColor: Colors.white10,
                    side: BorderSide.none,
                    labelStyle: TextStyle(
                        color: s.enabled && s.presetName == preset.key
                            ? Colors.black
                            : Colors.white),
                    onSelected: (_) =>
                        _change(s.copyWith(enabled: true, gains: preset.value)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              child: Row(
                children: [
                  for (final (i, label) in EqualizerSettings.bandLabels.indexed)
                    Expanded(
                      child: Column(
                        children: [
                          Text('${s.gains[i] > 0 ? '+' : ''}${s.gains[i].round()}',
                              style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          Expanded(
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: Slider(
                                min: -10,
                                max: 10,
                                value: s.gains[i].clamp(-10.0, 10.0),
                                semanticFormatterCallback: (v) =>
                                    '$label hertz ${v.round()} desibel',
                                onChanged: !s.enabled
                                    ? null
                                    : (v) => _change(
                                        s.copyWith(gains: List.of(s.gains)..[i] = v)),
                              ),
                            ),
                          ),
                          Text(label,
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Bass boost', style: TextStyle(color: Colors.white)),
                Expanded(
                  child: Slider(
                    value: s.bass.clamp(0.0, 1.0),
                    onChanged: !s.enabled ? null : (v) => _change(s.copyWith(bass: v)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
