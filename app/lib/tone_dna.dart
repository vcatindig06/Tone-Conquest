import 'dart:math' as math;

/// Tone DNA trait categories shown in the Tone DNA screen.
enum ToneDnaTrait {
  gain('Gain'),
  compression('Compression'),
  brightness('Brightness'),
  space('Space'),
  modulation('Modulation');

  const ToneDnaTrait(this.label);

  final String label;
}

/// A 0..100 trait score for one rig or preset.
class ToneDnaProfile {
  const ToneDnaProfile(this.scores);

  final Map<ToneDnaTrait, int> scores;

  int score(ToneDnaTrait trait) => scores[trait] ?? 0;

  /// One short sentence about the strongest traits.
  String get summary {
    final ranked = ToneDnaTrait.values.toList()
      ..sort((a, b) => score(b).compareTo(score(a)));
    final strong = [
      for (final trait in ranked)
        if (score(trait) >= 40) trait.label.toLowerCase(),
    ].take(2).toList();
    if (strong.isEmpty) {
      return 'Your saved tones are balanced across the board.';
    }
    return 'Your saved tones lean toward ${strong.join(' and ')}.';
  }
}

/// One suggested change to the current rig.
class ToneDnaVariation {
  const ToneDnaVariation({
    required this.title,
    required this.description,
    required this.changes,
  });

  final String title;
  final String description;

  /// Parameter id to new 0..100 value.
  final Map<int, double> changes;
}

/// Pure Tone DNA analysis: reads a rig, learns from saved presets, and
/// suggests small parameter changes.
abstract final class ToneDna {
  static const int _parameterCount = 401;

  static const Map<String, int> _gainParamByBlock = {
    'drive': 8,
    'drive_gold': 135,
    'drive_timmy': 140,
    'drive_rat': 145,
    'drive_vintage_fuzz': 149,
    'drive_sustain_fuzz': 154,
    'drive_clean_booster': 159,
    'amp': 11,
    'amp_edge': 11,
    'amp_overdrive': 11,
    'amp_lead': 11,
    'nam_amp': 394,
  };

  static const Set<String> _driveBlocks = {
    'drive',
    'drive_gold',
    'drive_timmy',
    'drive_rat',
    'drive_vintage_fuzz',
    'drive_sustain_fuzz',
    'drive_clean_booster',
  };

  static const Map<String, int> _compressorParamByBlock = {
    'compressor': 2,
    'compressor_vintage': 34,
    'compressor_studio': 40,
    'compressor_vca': 46,
    'compressor_tube': 52,
    'compressor_digital': 58,
  };

  static const Map<String, List<int>> _brightnessParamsByBlock = {
    'amp': [14, 15],
    'amp_edge': [14, 15],
    'amp_overdrive': [14, 15],
    'amp_lead': [14, 15],
    'cab_chime': [96],
    'cab_american': [109],
    'cab_british': [122],
    'nam_amp': [397],
    'drive': [9],
    'drive_gold': [136],
    'drive_timmy': [141],
    'drive_rat': [146],
    'drive_vintage_fuzz': [150],
    'drive_sustain_fuzz': [155],
    'drive_clean_booster': [161],
    'eq_tonestack': [215, 216],
  };

  static const Map<String, List<int>> _bassParamsByBlock = {
    'amp': [12],
    'amp_edge': [12],
    'amp_overdrive': [12],
    'amp_lead': [12],
    'nam_amp': [395],
  };

  static const Map<String, int> _spaceParamByBlock = {
    'delay': 273,
    'delay_warm': 284,
    'delay_tape': 296,
    'delay_dual': 307,
    'delay_slap': 320,
    'reverb_hall': 232,
    'reverb_plate': 240,
    'reverb_spring': 247,
    'reverb_shimmer': 255,
    'reverb_cloud': 263,
    'reverb_bloom': 272,
  };

  static const Map<String, int> _modulationParamByBlock = {
    'mod_chorus': 334,
    'mod_flanger': 341,
    'mod_phaser': 349,
    'mod_tremolo': 357,
    'mod_vibrato': 364,
  };

  static double _value(Map<int, double> parameters, int id) =>
      (parameters[id] ?? 50).clamp(0.0, 100.0).toDouble();

  static ToneDnaProfile analyze({
    required Map<int, double> parameters,
    required Map<String, bool> enabled,
    required List<String?> chain,
  }) {
    final active = _activeBlocks(chain, enabled);
    double value(int id) => _value(parameters, id);

    final gainValues = <double>[];
    var driveCount = 0;
    for (final entry in _gainParamByBlock.entries) {
      if (!active.contains(entry.key)) continue;
      gainValues.add(value(entry.value));
      if (_driveBlocks.contains(entry.key)) driveCount++;
    }
    final gain = gainValues.isEmpty
        ? 0
        : (gainValues.reduce(math.max) + driveCount * 8.0)
            .clamp(0.0, 100.0)
            .round();

    final compressorValues = [
      for (final entry in _compressorParamByBlock.entries)
        if (active.contains(entry.key)) value(entry.value),
    ];
    final compression = compressorValues.isEmpty
        ? 0
        : (compressorValues.reduce(math.max) * 0.75 + 20.0)
            .clamp(0.0, 100.0)
            .round();

    final toneValues = [
      for (final entry in _brightnessParamsByBlock.entries)
        if (active.contains(entry.key))
          for (final id in entry.value) value(id),
    ];
    final brightness = toneValues.isEmpty
        ? 50
        : (toneValues.reduce((a, b) => a + b) / toneValues.length)
            .clamp(0.0, 100.0)
            .round();

    final spaceValues = [
      for (final entry in _spaceParamByBlock.entries)
        if (active.contains(entry.key)) value(entry.value),
    ];
    final space = spaceValues.isEmpty
        ? 0
        : (spaceValues.reduce(math.max) * 1.8 + spaceValues.length * 8.0)
            .clamp(0.0, 100.0)
            .round();

    final modulationValues = [
      for (final entry in _modulationParamByBlock.entries)
        if (active.contains(entry.key)) value(entry.value),
    ];
    final modulation = modulationValues.isEmpty
        ? 0
        : (modulationValues.reduce(math.max) * 1.5 +
                20.0 +
                (modulationValues.length - 1) * 10.0)
            .clamp(0.0, 100.0)
            .round();

    return ToneDnaProfile({
      ToneDnaTrait.gain: gain,
      ToneDnaTrait.compression: compression,
      ToneDnaTrait.brightness: brightness,
      ToneDnaTrait.space: space,
      ToneDnaTrait.modulation: modulation,
    });
  }

  /// Averages profiles from saved tones. Returns null when there are none.
  static ToneDnaProfile? average(Iterable<ToneDnaProfile> profiles) {
    final list = profiles.toList(growable: false);
    if (list.isEmpty) return null;
    return ToneDnaProfile({
      for (final trait in ToneDnaTrait.values)
        trait: list.map((profile) => profile.score(trait)).reduce((a, b) => a + b) ~/
            list.length,
    });
  }

  static List<ToneDnaVariation> suggest({
    required ToneDnaProfile current,
    required ToneDnaProfile favorite,
    required Map<int, double> parameters,
    required Map<String, bool> enabled,
    required List<String?> chain,
  }) {
    final active = _activeBlocks(chain, enabled);
    double value(int id) => _value(parameters, id);

    final gainIds = [
      for (final entry in _gainParamByBlock.entries)
        if (active.contains(entry.key)) entry.value,
    ];
    final compressorIds = [
      for (final entry in _compressorParamByBlock.entries)
        if (active.contains(entry.key)) entry.value,
    ];
    final brightnessIds = [
      for (final entry in _brightnessParamsByBlock.entries)
        if (active.contains(entry.key))
          for (final id in entry.value) id,
    ];
    final bassIds = [
      for (final entry in _bassParamsByBlock.entries)
        if (active.contains(entry.key))
          for (final id in entry.value) id,
    ];
    final spaceIds = [
      for (final entry in _spaceParamByBlock.entries)
        if (active.contains(entry.key)) entry.value,
    ];
    final modulationIds = [
      for (final entry in _modulationParamByBlock.entries)
        if (active.contains(entry.key)) entry.value,
    ];

    final variations = <ToneDnaVariation>[];

    void add(
      String title,
      String description,
      Iterable<int> ids,
      double delta,
    ) {
      final changes = <int, double>{};
      for (final id in ids) {
        if (id < 0 || id >= _parameterCount) continue;
        final next = (value(id) + delta).clamp(0.0, 100.0).toDouble();
        if ((next - value(id)).abs() >= 0.5) changes[id] = next;
      }
      if (changes.isEmpty) return;
      variations.add(
        ToneDnaVariation(
          title: title,
          description: description,
          changes: changes,
        ),
      );
    }

    // Suggestions that move the current rig closer to the user's saved tones.
    final matches = [
      (ToneDnaTrait.gain, 'Match your gain',
          'Moves the drive and amp gain toward your saved Tone DNA.', gainIds),
      (ToneDnaTrait.compression, 'Match your compression',
          'Adjusts the compressor toward your saved Tone DNA.', compressorIds),
      (ToneDnaTrait.brightness, 'Match your brightness',
          'Adjusts treble and presence toward your saved Tone DNA.', brightnessIds),
      (ToneDnaTrait.space, 'Match your space',
          'Adjusts delay and reverb mix toward your saved Tone DNA.', spaceIds),
      (ToneDnaTrait.modulation, 'Match your modulation',
          'Adjusts the modulation mix toward your saved Tone DNA.', modulationIds),
    ];
    for (final (trait, title, description, ids) in matches) {
      final gap = favorite.score(trait) - current.score(trait);
      if (gap.abs() < 8) continue;
      final step = gap > 0
          ? gap.clamp(6, 18).toDouble()
          : -(-gap).clamp(6, 18).toDouble();
      add(title, description, ids, step);
    }

    // Creative variations so there is always a new direction to try.
    add(
      'Brighter bite',
      'Adds pick attack and air for a clearer top end.',
      brightnessIds,
      10,
    );
    add(
      'Push the drive',
      'Adds saturation for lead lines and sustain.',
      gainIds,
      12,
    );
    add(
      'Tighter low end',
      'Trims low end for a tighter rhythm tone.',
      bassIds,
      -8,
    );
    add(
      'Wider space',
      'Adds a little more delay and reverb for a bigger sound.',
      spaceIds,
      10,
    );

    if (variations.isEmpty) {
      variations.add(
        ToneDnaVariation(
          title: 'Brighter bite',
          description: 'Adds pick attack and air for a clearer top end.',
          changes: {14: (value(14) + 10).clamp(0.0, 100.0).toDouble()},
        ),
      );
    }

    return variations.take(4).toList(growable: false);
  }

  static Set<String> _activeBlocks(
    List<String?> chain,
    Map<String, bool> enabled,
  ) {
    return {
      for (final id in chain)
        if (id != null && enabled[id] != false) id,
    };
  }
}
