/// Pengaturan equalizer: penguatan tiap pita dalam desibel (-10..10).
class EqualizerSettings {
  const EqualizerSettings({
    this.enabled = false,
    this.gains = const [0, 0, 0, 0, 0],
    this.bass = 0,
  });

  final bool enabled;

  /// Untuk 60 Hz, 230 Hz, 910 Hz, 3,6 kHz, dan 14 kHz.
  final List<double> gains;

  /// Bass boost 0..1.
  final double bass;

  static const bandLabels = ['60', '230', '910', '3,6k', '14k'];

  static const presets = <String, List<double>>{
    'Datar': [0, 0, 0, 0, 0],
    'Bass': [6, 4, 0, 0, 1],
    'Vokal': [-2, 0, 4, 3, 0],
    'Pop': [-1, 2, 4, 2, -1],
    'Rock': [5, 2, -1, 3, 5],
    'Akustik': [3, 1, 1, 3, 2],
    'Jernih': [0, 0, 1, 4, 6],
  };

  /// Nama preset yang cocok, atau null kalau diatur sendiri.
  String? get presetName {
    for (final preset in presets.entries) {
      var same = true;
      for (var i = 0; i < gains.length; i++) {
        if ((preset.value[i] - gains[i]).abs() > 0.05) same = false;
      }
      if (same) return preset.key;
    }
    return null;
  }

  EqualizerSettings copyWith({bool? enabled, List<double>? gains, double? bass}) =>
      EqualizerSettings(
        enabled: enabled ?? this.enabled,
        gains: gains ?? this.gains,
        bass: bass ?? this.bass,
      );

  Map<String, dynamic> toJson() => {'enabled': enabled, 'gains': gains, 'bass': bass};

  factory EqualizerSettings.fromJson(Map<String, dynamic> j) {
    final gains =
        (j['gains'] as List? ?? const []).map((e) => (e as num).toDouble()).toList();
    return EqualizerSettings(
      enabled: j['enabled'] == true,
      gains: gains.length == bandLabels.length ? gains : const [0, 0, 0, 0, 0],
      bass: (j['bass'] as num?)?.toDouble() ?? 0,
    );
  }
}
