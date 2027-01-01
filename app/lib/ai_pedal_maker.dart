import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'brand.dart';

/// Background motif painted on a generated pedal.
enum PedalArtStyle {
  stripes,
  bolts,
  waves,
  stars,
  dots,
  rings,
}

/// One control setting of a generated pedal.
class PedalControl {
  const PedalControl({
    required this.id,
    required this.label,
    required this.value,
  });

  final int id;
  final String label;
  final double value;
}

/// A pedal concept made from a user prompt. It names a real rig block so the
/// app can apply its settings, and adds custom art for the pedal preview.
class GeneratedPedal {
  const GeneratedPedal({
    required this.prompt,
    required this.name,
    required this.description,
    required this.family,
    required this.blockId,
    required this.hardwareName,
    required this.parameters,
    required this.controls,
    required this.bodyColor,
    required this.labelColor,
    required this.accentColor,
    required this.knobCount,
    required this.artStyle,
  });

  final String prompt;
  final String name;
  final String description;

  /// Rig family, such as Drive or Reverb.
  final String family;

  /// Existing rig block that plays this pedal in the audio chain.
  final String blockId;

  /// Name of the rig block model used for the sound.
  final String hardwareName;
  final Map<int, double> parameters;
  final List<PedalControl> controls;
  final Color bodyColor;
  final Color labelColor;
  final Color accentColor;
  final int knobCount;
  final PedalArtStyle artStyle;

  Map<String, Object?> toJson() {
    return {
      'prompt': prompt,
      'name': name,
      'description': description,
      'family': family,
      'blockId': blockId,
      'hardwareName': hardwareName,
      'parameters': {
        for (final entry in parameters.entries)
          entry.key.toString(): entry.value,
      },
      'controls': [
        for (final control in controls)
          {'id': control.id, 'label': control.label, 'value': control.value},
      ],
      'bodyColor': bodyColor.toARGB32(),
      'labelColor': labelColor.toARGB32(),
      'accentColor': accentColor.toARGB32(),
      'knobCount': knobCount,
      'artStyle': artStyle.name,
    };
  }

  /// Reads a saved AI pedal. Returns null when the saved data is not valid.
  static GeneratedPedal? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = (raw['name'] as String?)?.trim() ?? '';
    final blockId = (raw['blockId'] as String?)?.trim() ?? '';
    if (name.isEmpty || blockId.isEmpty) return null;
    final parameters = <int, double>{};
    final rawParameters = raw['parameters'];
    if (rawParameters is Map) {
      for (final entry in rawParameters.entries) {
        final id = int.tryParse(entry.key.toString());
        final value = entry.value;
        if (id == null || id < 0 || value is! num) continue;
        parameters[id] = value.toDouble().clamp(0, 100).toDouble();
      }
    }
    final controls = <PedalControl>[];
    final rawControls = raw['controls'];
    if (rawControls is List) {
      for (final item in rawControls) {
        if (item is! Map) continue;
        final id = item['id'];
        final label = item['label'];
        final value = item['value'];
        if (id is! num || label is! String || value is! num) continue;
        controls.add(
          PedalControl(
            id: id.toInt(),
            label: label,
            value: value.toDouble().clamp(0, 100).toDouble(),
          ),
        );
      }
    }
    if (controls.isEmpty) {
      for (final entry in parameters.entries) {
        controls.add(
          PedalControl(
            id: entry.key,
            label: 'Control ${controls.length + 1}',
            value: entry.value,
          ),
        );
      }
    }
    Color color(Object? value, Color fallback) {
      if (value is num) return Color(value.toInt());
      return fallback;
    }

    final styleName = raw['artStyle'];
    final artStyle = PedalArtStyle.values.firstWhere(
      (style) => style.name == styleName,
      orElse: () => PedalArtStyle.stripes,
    );
    final knobCount = raw['knobCount'];
    return GeneratedPedal(
      prompt: raw['prompt'] is String ? raw['prompt'] as String : '',
      name: name,
      description:
          raw['description'] is String ? raw['description'] as String : '',
      family: raw['family'] is String ? raw['family'] as String : 'Drive',
      blockId: blockId,
      hardwareName: raw['hardwareName'] is String
          ? raw['hardwareName'] as String
          : blockId,
      parameters: parameters,
      controls: controls,
      bodyColor: color(raw['bodyColor'], Colors.deepPurple),
      labelColor: color(raw['labelColor'], Colors.white),
      accentColor: color(raw['accentColor'], Colors.amber),
      knobCount: knobCount is num
          ? knobCount.toInt().clamp(1, 6)
          : controls.length.clamp(1, 6),
      artStyle: artStyle,
    );
  }
}

/// Turns a plain-language prompt into a pedal design and rig settings.
/// It runs fully on the device, so it works without a network or an API key.
abstract final class AiPedalMaker {
  static const List<String> promptIdeas = [
    'warm analog fuzz with long sustain',
    'tight high-gain metal distortion',
    'dreamy shimmer reverb for ambient chords',
    'vintage tape echo delay',
    'gentle chorus for clean strumming',
    'punchy studio compression',
    'thick octave drop for riffs',
  ];

  static const List<String> _adjectives = [
    'Velvet',
    'Molten',
    'Neon',
    'Dusty',
    'Lunar',
    'Crimson',
    'Golden',
    'Midnight',
    'Electric',
    'Frost',
    'Wild',
    'Hollow',
    'Ancient',
    'Solar',
    'Static',
    'Obsidian',
    'Scarlet',
    'Emerald',
    'Amber',
    'Cosmic',
  ];

  static const Map<String, Map<int, String>> _labels = {
    'drive': {8: 'Drive', 9: 'Tone', 10: 'Level', 134: 'Mid Push'},
    'drive_gold': {
      135: 'Gain',
      136: 'Treble',
      137: 'Output',
      138: 'Clean Blend',
      139: 'Headroom',
    },
    'drive_rat': {
      145: 'Distortion',
      146: 'Filter',
      147: 'Volume',
      148: 'Clipping',
    },
    'drive_vintage_fuzz': {
      149: 'Fuzz',
      150: 'Tone',
      151: 'Volume',
      152: 'Bias',
      153: 'Cleanup',
    },
    'drive_sustain_fuzz': {
      154: 'Sustain',
      155: 'Tone',
      156: 'Compression',
      157: 'Texture',
      158: 'Level',
    },
    'delay': {
      273: 'Mix',
      274: 'Feedback',
      275: 'High Pass',
      276: 'Low Pass',
      277: 'Sync',
      278: 'Sync Note',
      279: 'Delay Time',
      280: 'Mod Rate',
      281: 'Mod Depth',
      282: 'Drive',
      283: 'Trails',
    },
    'delay_warm': {
      284: 'Mix',
      285: 'Feedback',
      286: 'Delay Time',
      287: 'Sync',
      288: 'Sync Note',
      289: 'High Pass',
      290: 'Low Pass',
      291: 'Mod Rate',
      292: 'Mod Depth',
      293: 'Drive',
      294: 'Width',
      295: 'Trails',
    },
    'delay_tape': {
      296: 'Mix',
      297: 'Feedback',
      298: 'Delay Time',
      299: 'Sync',
      300: 'Sync Note',
      301: 'High Pass',
      302: 'Low Pass',
      303: 'Mod Rate',
      304: 'Mod Depth',
      305: 'Drive',
      306: 'Trails',
    },
    'delay_slap': {
      320: 'Mix',
      321: 'Delay Time',
      322: 'Feedback',
      323: 'High Pass',
      324: 'Low Pass',
      325: 'Drive',
      326: 'Width',
      327: 'Trails',
    },
    'reverb_hall': {
      226: 'Decay',
      227: 'Pre-Delay',
      228: 'Size',
      229: 'Damping',
      230: 'Diffusion',
      231: 'Stereo Width',
      232: 'Mix',
    },
    'reverb_plate': {
      233: 'Decay',
      234: 'Pre-Delay',
      235: 'Damping',
      236: 'Diffusion',
      237: 'Modulation',
      238: 'Metal',
      239: 'Stereo Width',
      240: 'Mix',
    },
    'reverb_spring': {
      241: 'Dwell',
      242: 'Decay',
      243: 'Drip',
      244: 'Tone',
      245: 'Spring Resonance',
      246: 'Stereo Width',
      247: 'Mix',
    },
    'reverb_shimmer': {
      248: 'Decay',
      249: 'Pre-Delay',
      250: 'Pitch Shift',
      251: 'Shimmer Level',
      252: 'Tone',
      253: 'Diffusion',
      254: 'Stereo Width',
      255: 'Mix',
    },
    'reverb_cloud': {
      256: 'Decay',
      257: 'Density',
      258: 'Diffusion',
      259: 'Modulation Depth',
      260: 'HPF',
      261: 'LPF',
      262: 'Freeze',
      263: 'Mix',
    },
    'mod_chorus': {
      328: 'Rate',
      329: 'Depth',
      330: 'Delay',
      331: 'Feedback',
      332: 'Width',
      333: 'Tone',
      334: 'Mix',
      335: 'Sync',
    },
    'mod_flanger': {
      336: 'Rate',
      337: 'Depth',
      338: 'Manual',
      339: 'Feedback',
      340: 'HPF',
      341: 'LPF',
      342: 'Mix',
      343: 'Sync',
    },
    'mod_phaser': {
      344: 'Rate',
      345: 'Depth',
      346: 'Stages',
      347: 'Feedback',
      348: 'Center Frequency',
      349: 'Stereo Width',
      350: 'Mix',
      351: 'Sync',
    },
    'mod_tremolo': {
      352: 'Rate',
      353: 'Depth',
      354: 'Waveform',
      355: 'Symmetry',
      356: 'Stereo Phase',
      357: 'Level',
      358: 'Sync',
    },
    'compressor': {
      2: 'Sensitivity',
      3: 'Recovery',
      4: 'Memory',
      5: 'HPF',
      6: 'Output Trim',
      7: 'Parallel',
    },
    'compressor_vintage': {
      34: 'Sustain',
      35: 'Pick Attack',
      36: 'Tone',
      37: 'Color',
      38: 'Level',
      39: 'Blend',
    },
    'pitch_octave': {
      366: 'Dry',
      367: 'Sub Octave',
      368: 'Octave Up',
      369: 'Octave -2',
      370: 'Tone',
    },
    'pitch_chromatic': {
      371: 'Pitch',
      372: 'Fine Tune',
      373: 'Mode',
      374: 'Mix',
      375: 'Level',
    },
    'pitch_expression': {
      376: 'Heel Pitch',
      377: 'Toe Pitch',
      378: 'Pedal Position',
      379: 'Mix',
      380: 'Level',
      381: 'Pedal Curve',
    },
  };

  static const Map<String, String> _hardwareNames = {
    'drive': 'Ibanez Tube Screamer TS808',
    'drive_gold': 'Klon Centaur',
    'drive_rat': 'Pro Co RAT 2',
    'drive_vintage_fuzz': 'Dallas Arbiter Fuzz Face',
    'drive_sustain_fuzz': 'Electro-Harmonix Big Muff Pi',
    'delay': 'Boss DD-8 Digital Delay',
    'delay_warm': 'MXR Carbon Copy',
    'delay_tape': 'Roland RE-201 Space Echo',
    'delay_slap': 'Catalinbread Belle Epoch',
    'reverb_hall': 'Strymon BigSky Hall',
    'reverb_plate': 'Empress Effects Reverb Plate',
    'reverb_spring': "Boss FRV-1 '63 Fender Reverb",
    'reverb_shimmer': 'EarthQuaker Devices Astral Destiny',
    'reverb_cloud': 'Strymon Cloudburst',
    'mod_chorus': 'Boss CE-2 Chorus',
    'mod_flanger': 'Electro-Harmonix Electric Mistress',
    'mod_phaser': 'MXR Phase 90',
    'mod_tremolo': 'Demeter Tremulator',
    'compressor': 'Diamond Compressor CPR-1',
    'compressor_vintage': 'MXR Dyna Comp',
    'pitch_octave': 'Boss OC-2 Octaver',
    'pitch_chromatic': 'Boss PS-6 Harmonist',
    'pitch_expression': 'DigiTech Whammy',
  };

  /// Creates a pedal from [prompt]. The result is always valid and stable for
  /// the same prompt text.
  static GeneratedPedal generate(String prompt) {
    final text = prompt.trim();
    final lower = text.toLowerCase();
    final seed = _stableHash(lower);
    final intensity = _intensity(lower);
    final recipe = _recipe(lower, intensity);
    final palette = _palette(lower, recipe.family, seed);
    final adjective = _adjective(lower, seed);
    final name = '$adjective ${recipe.noun}';
    final style = _artStyle(lower, seed);
    final params = recipe.parameters;
    final labels = _labels[recipe.blockId] ?? const <int, String>{};
    final controls = [
      for (final entry in params.entries)
        PedalControl(
          id: entry.key,
          label: labels[entry.key] ?? 'Control',
          value: entry.value,
        ),
    ];
    final toneWord = intensity < 0.45
        ? 'gentle'
        : intensity < 0.7
            ? 'balanced'
            : 'high-gain';
    final description =
        'A $toneWord ${recipe.family.toLowerCase()} pedal with ${recipe.character}. '
        'Built on the ${_hardwareNames[recipe.blockId] ?? 'Tone Conquest'} circuit.';

    return GeneratedPedal(
      prompt: text,
      name: name,
      description: description,
      family: recipe.family,
      blockId: recipe.blockId,
      hardwareName: _hardwareNames[recipe.blockId] ?? recipe.blockId,
      parameters: params,
      controls: controls,
      bodyColor: palette.$1,
      labelColor: palette.$2,
      accentColor: palette.$3,
      knobCount: _knobCount(lower, seed),
      artStyle: style,
    );
  }

  static _PedalRecipe _recipe(String lower, double i) {
    bool has(List<String> words) => words.any(lower.contains);

    // Drive family.
    if (has(['fuzz', 'muff', 'fuzzy'])) {
      if (has(['muff', 'wall', 'sustain', 'sustainy', 'singing'])) {
        return _PedalRecipe(
          family: 'Drive',
          noun: 'Fuzz',
          character: 'a thick, singing wall of sustain',
          blockId: 'drive_sustain_fuzz',
          parameters: {
            154: _pct(55 + 30 * i),
            155: _pct(45 + 12 * i),
            156: _pct(62),
            157: _pct(32 + 18 * i),
            158: _pct(70),
          },
        );
      }
      return _PedalRecipe(
        family: 'Drive',
        noun: 'Fuzz',
        character: 'a warm, round fuzz with sweet cleanup',
        blockId: 'drive_vintage_fuzz',
        parameters: {
          149: _pct(55 + 35 * i),
          150: _pct(45 + 15 * i),
          151: _pct(70),
          152: _pct(42 + 18 * i),
          153: _pct(30 + 20 * i),
        },
      );
    }
    if (has([
      'distort',
      'distortion',
      'metal',
      'heavy',
      'brutal',
      'punk',
      'grunge',
      'hard rock',
      'riff',
    ])) {
      return _PedalRecipe(
        family: 'Drive',
        noun: 'Distortion',
        character: 'tight low end and an aggressive bite',
        blockId: 'drive_rat',
        parameters: {
          145: _pct(58 + 34 * i),
          146: _pct(45 + 12 * i),
          147: _pct(72),
          148: _pct(38 + 22 * i),
        },
      );
    }
    if (has(['boost', 'transparent', 'klon', 'gold', 'clean'])) {
      return _PedalRecipe(
        family: 'Drive',
        noun: 'Drive',
        character: 'a transparent lift that keeps your guitar clear',
        blockId: 'drive_gold',
        parameters: {
          135: _pct(18 + 34 * i),
          136: _pct(50 + 12 * i),
          137: _pct(66),
          138: _pct(30 + 10 * i),
          139: _pct(55),
        },
      );
    }
    if (has(['overdrive', 'drive', 'blues', 'crunch', 'tube', 'bluesy'])) {
      return _PedalRecipe(
        family: 'Drive',
        noun: 'Drive',
        character: 'warm tube breakup and a focused mid push',
        blockId: 'drive',
        parameters: {
          8: _pct(34 + 36 * i),
          9: _pct(40 + 22 * i),
          10: _pct(66),
          134: _pct(45 + 20 * i),
        },
      );
    }
    // Time and modulation families.
    if (has(['delay', 'echo', 'slapback', 'slap back', 'repeat'])) {
      if (has(['tape', 'space echo', 'reel', 'vintage echo'])) {
        return _PedalRecipe(
          family: 'Delay',
          noun: 'Echo',
          character: 'warm tape repeats that drift and bloom',
          blockId: 'delay_tape',
          parameters: {
            296: _pct(32 + 14 * i),
            297: _pct(36 + 20 * i),
            298: _pct(38 + 16 * i),
            301: _pct(40),
            302: _pct(60),
            303: _pct(25 + 18 * i),
            304: _pct(24 + 16 * i),
            305: _pct(24 + 16 * i),
            306: _pct(55),
          },
        );
      }
      if (has(['warm', 'analog', 'dark', 'carbon', 'smooth'])) {
        return _PedalRecipe(
          family: 'Delay',
          noun: 'Echo',
          character: 'soft, dark analog repeats',
          blockId: 'delay_warm',
          parameters: {
            284: _pct(30 + 14 * i),
            285: _pct(36 + 20 * i),
            286: _pct(42),
            288: _pct(50),
            289: _pct(36),
            290: _pct(56),
            291: _pct(20),
            292: _pct(26 + 14 * i),
            293: _pct(20),
            294: _pct(45),
            295: _pct(55),
          },
        );
      }
      if (has(['slapback', 'slap back', 'short', 'snappy'])) {
        return _PedalRecipe(
          family: 'Delay',
          noun: 'Echo',
          character: 'a quick, snappy slapback',
          blockId: 'delay_slap',
          parameters: {
            320: _pct(30 + 10 * i),
            321: _pct(20 + 10 * i),
            322: _pct(25 + 14 * i),
            323: _pct(35),
            324: _pct(56),
            325: _pct(15),
            326: _pct(45),
            327: _pct(52),
          },
        );
      }
      return _PedalRecipe(
        family: 'Delay',
        noun: 'Echo',
        character: 'clean digital repeats with a touch of modulation',
        blockId: 'delay',
        parameters: {
          273: _pct(30 + 14 * i),
          274: _pct(36 + 24 * i),
          275: _pct(40),
          276: _pct(62),
          279: _pct(42),
          280: _pct(20 + 10 * i),
          281: _pct(20 + 14 * i),
          282: _pct(20),
          283: _pct(56),
        },
      );
    }
    if (has([
      'reverb',
      'hall',
      'plate',
      'spring',
      'shimmer',
      'ambient',
      'space',
      'cavern',
      'wash',
      'dreamy',
      'ethereal',
    ])) {
      if (has(['spring', 'drip', 'surf'])) {
        return _PedalRecipe(
          family: 'Reverb',
          noun: 'Reverb',
          character: 'a lively spring drip and a warm tail',
          blockId: 'reverb_spring',
          parameters: {
            241: _pct(45 + 20 * i),
            242: _pct(45 + 20 * i),
            243: _pct(40 + 25 * i),
            244: _pct(50 + 10 * i),
            245: _pct(45),
            246: _pct(50),
            247: _pct(35 + 20 * i),
          },
        );
      }
      if (has(['plate', 'studio', 'polished', 'dense'])) {
        return _PedalRecipe(
          family: 'Reverb',
          noun: 'Reverb',
          character: 'a smooth, dense plate tail',
          blockId: 'reverb_plate',
          parameters: {
            233: _pct(45 + 20 * i),
            234: _pct(25),
            235: _pct(50),
            236: _pct(55),
            237: _pct(20 + 14 * i),
            238: _pct(20),
            239: _pct(50),
            240: _pct(30 + 16 * i),
          },
        );
      }
      if (has(['shimmer', 'cosmic', 'ethereal', 'celestial', 'astral'])) {
        return _PedalRecipe(
          family: 'Reverb',
          noun: 'Shimmer',
          character: 'upper-octave shimmer over a long wash',
          blockId: 'reverb_shimmer',
          parameters: {
            248: _pct(50 + 20 * i),
            249: _pct(25),
            250: _pct(60 + 18 * i),
            251: _pct(34 + 20 * i),
            252: _pct(55),
            253: _pct(55),
            254: _pct(52),
            255: _pct(35 + 20 * i),
          },
        );
      }
      if (has(['cloud', 'cavern', 'big', 'vast', 'endless'])) {
        return _PedalRecipe(
          family: 'Reverb',
          noun: 'Reverb',
          character: 'a huge, blooming cloud of ambience',
          blockId: 'reverb_cloud',
          parameters: {
            256: _pct(55 + 20 * i),
            257: _pct(55),
            258: _pct(55),
            259: _pct(30 + 14 * i),
            260: _pct(35),
            261: _pct(65),
            262: _pct(10),
            263: _pct(35 + 20 * i),
          },
        );
      }
      return _PedalRecipe(
        family: 'Reverb',
        noun: 'Reverb',
        character: 'a wide hall tail with soft diffusion',
        blockId: 'reverb_hall',
        parameters: {
          226: _pct(50 + 24 * i),
          227: _pct(25),
          228: _pct(55 + 14 * i),
          229: _pct(45),
          230: _pct(55),
          231: _pct(55),
          232: _pct(35 + 20 * i),
        },
      );
    }
    if (has([
      'chorus',
      'flanger',
      'phaser',
      'tremolo',
      'vibrato',
      'modulation',
      'mod',
      'wobble',
    ])) {
      if (has(['tremolo', 'pulse', 'surf', 'swell'])) {
        return _PedalRecipe(
          family: 'Modulation',
          noun: 'Tremolo',
          character: 'a smooth, pulsing volume wave',
          blockId: 'mod_tremolo',
          parameters: {
            352: _pct(30 + 24 * i),
            353: _pct(35 + 26 * i),
            354: _pct(50),
            355: _pct(50),
            356: _pct(50),
            357: _pct(66),
            358: _pct(50),
          },
        );
      }
      if (has(['phaser', 'swoosh', 'swirl'])) {
        return _PedalRecipe(
          family: 'Modulation',
          noun: 'Phaser',
          character: 'a deep, swirling phase sweep',
          blockId: 'mod_phaser',
          parameters: {
            344: _pct(30 + 20 * i),
            345: _pct(40 + 24 * i),
            346: _pct(50),
            347: _pct(35 + 14 * i),
            348: _pct(50),
            349: _pct(50),
            350: _pct(35 + 20 * i),
            351: _pct(50),
          },
        );
      }
      if (has(['flanger', 'jet', 'sweep'])) {
        return _PedalRecipe(
          family: 'Modulation',
          noun: 'Flanger',
          character: 'a jet-like sweep with a sharp edge',
          blockId: 'mod_flanger',
          parameters: {
            336: _pct(30 + 20 * i),
            337: _pct(40 + 24 * i),
            338: _pct(40),
            339: _pct(35 + 18 * i),
            340: _pct(35),
            341: _pct(60),
            342: _pct(35 + 20 * i),
            343: _pct(50),
          },
        );
      }
      return _PedalRecipe(
        family: 'Modulation',
        noun: 'Chorus',
        character: 'lush, wide shimmer on clean tones',
        blockId: 'mod_chorus',
        parameters: {
          328: _pct(30 + 18 * i),
          329: _pct(35 + 24 * i),
          330: _pct(40),
          331: _pct(25),
          332: _pct(55),
          333: _pct(55),
          334: _pct(35 + 20 * i),
          335: _pct(50),
        },
      );
    }
    if (has(['compress', 'compressor', 'squish', 'punchy', 'studio', 'sustain'])) {
      if (has(['vintage', 'dyna', 'squish', 'country'])) {
        return _PedalRecipe(
          family: 'Dynamics',
          noun: 'Comp',
          character: 'a squashy, country-style lift',
          blockId: 'compressor_vintage',
          parameters: {
            34: _pct(50 + 30 * i),
            35: _pct(45),
            36: _pct(55),
            37: _pct(40),
            38: _pct(66),
            39: _pct(35 + 15 * i),
          },
        );
      }
      return _PedalRecipe(
        family: 'Dynamics',
        noun: 'Comp',
        character: 'even dynamics and a firm, punchy response',
        blockId: 'compressor',
        parameters: {
          2: _pct(55 + 20 * i),
          3: _pct(45 + 14 * i),
          4: _pct(35),
          5: _pct(45),
          6: _pct(56),
          7: _pct(40 + 15 * i),
        },
      );
    }
    if (has([
      'octave',
      'octaver',
      'whammy',
      'pitch',
      'harmony',
      'harmonist',
      'detune',
      'drop',
    ])) {
      if (has(['whammy', 'expression', 'pedal', 'glide'])) {
        return _PedalRecipe(
          family: 'Pitch',
          noun: 'Whammy',
          character: 'a smooth pitch glide under the foot',
          blockId: 'pitch_expression',
          parameters: {
            376: _pct(20),
            377: _pct(80),
            378: _pct(50),
            379: _pct(65),
            380: _pct(66),
            381: _pct(50),
          },
        );
      }
      if (has(['harmony', 'harmonist', 'chromatic', 'detune'])) {
        return _PedalRecipe(
          family: 'Pitch',
          noun: 'Harmonist',
          character: 'a clean shifted harmony line',
          blockId: 'pitch_chromatic',
          parameters: {
            371: _pct(55 + 18 * i),
            372: _pct(50),
            373: _pct(45),
            374: _pct(40 + 18 * i),
            375: _pct(66),
          },
        );
      }
      return _PedalRecipe(
        family: 'Pitch',
        noun: 'Octave',
        character: 'a thick sub-octave weight under every note',
        blockId: 'pitch_octave',
        parameters: {
          366: _pct(66),
          367: _pct(35 + 20 * i),
          368: _pct(30 + 18 * i),
          369: _pct(10 + 10 * i),
          370: _pct(55),
        },
      );
    }
    // No known effect word: make a warm, expressive overdrive.
    return _PedalRecipe(
      family: 'Drive',
      noun: 'Drive',
      character: 'warm tube breakup and a focused mid push',
      blockId: 'drive',
      parameters: {
        8: _pct(34 + 36 * i),
        9: _pct(40 + 22 * i),
        10: _pct(66),
        134: _pct(45 + 20 * i),
      },
    );
  }

  static double _intensity(String lower) {
    bool has(List<String> words) => words.any(lower.contains);
    if (has([
      'heavy',
      'huge',
      'massive',
      'extreme',
      'brutal',
      'max',
      'full',
      'loud',
      'wall',
    ])) {
      return 0.9;
    }
    if (has(['gentle', 'soft', 'subtle', 'light', 'tiny', 'clean', 'warm'])) {
      return 0.35;
    }
    return 0.62;
  }

  static (Color, Color, Color) _palette(
    String lower,
    String family,
    int seed,
  ) {
    bool has(List<String> words) => words.any(lower.contains);
    if (has(['red', 'crimson', 'blood', 'ember', 'fire', 'scarlet'])) {
      return const (
        Color(0xFFB3261E),
        Color(0xFFFFF1E6),
        Color(0xFFFFC857),
      );
    }
    if (has(['blue', 'ocean', 'ice', 'sea', 'midnight', 'lunar', 'silver'])) {
      return const (
        Color(0xFF1F4E79),
        Color(0xFFEAF6FF),
        Color(0xFF7FD4FF),
      );
    }
    if (has(['green', 'forest', 'earth', 'moss', 'emerald'])) {
      return const (
        Color(0xFF2F6B4F),
        Color(0xFFF0FFF6),
        Color(0xFFB7E4C7),
      );
    }
    if (has(['purple', 'violet', 'cosmic', 'nebula', 'psychedelic', 'dreamy'])) {
      return const (
        Color(0xFF5B2E91),
        Color(0xFFFDF2FF),
        Color(0xFFF2A6D8),
      );
    }
    if (has(['gold', 'brass', 'royal'])) {
      return const (
        Color(0xFFB8860B),
        Color(0xFFFFF8E1),
        Color(0xFFFFE9A8),
      );
    }
    if (has(['pink', 'neon', 'synth', 'retro'])) {
      return const (
        Color(0xFFE05AA8),
        Color(0xFFFFFFFF),
        Color(0xFF6BF2FF),
      );
    }
    if (has(['black', 'shadow', 'obsidian', 'dark', 'metal'])) {
      return const (
        Color(0xFF23262B),
        Color(0xFFF2F4F7),
        Color(0xFFFF6B5C),
      );
    }
    if (has(['cream', 'vintage', 'desert', 'sand'])) {
      return const (
        Color(0xFFE6D6B8),
        Color(0xFF3B2A1A),
        Color(0xFFB5542A),
      );
    }
    if (has(['orange', 'amber', 'sunset'])) {
      return const (
        Color(0xFFD96B1C),
        Color(0xFFFFF4E3),
        Color(0xFFFFE0A3),
      );
    }
    if (has(['white', 'pearl'])) {
      return const (
        Color(0xFFD9DEE2),
        Color(0xFF1F2933),
        Color(0xFF2C6DB5),
      );
    }
    switch (family) {
      case 'Delay':
        return const (
          Color(0xFF1E6E78),
          Color(0xFFE9FBFF),
          Color(0xFF6FF2E8),
        );
      case 'Reverb':
        return const (
          Color(0xFF38327A),
          Color(0xFFF1F0FF),
          Color(0xFFA9B7FF),
        );
      case 'Modulation':
        return const (
          Color(0xFF2A5A9E),
          Color(0xFFEFF6FF),
          Color(0xFF8ED0FF),
        );
      case 'Dynamics':
        return const (
          Color(0xFF9C2F2A),
          Color(0xFFFFF1EE),
          Color(0xFFFFB4A8),
        );
      case 'Pitch':
        return const (
          Color(0xFF8A2E7A),
          Color(0xFFFFF0FB),
          Color(0xFFFFA6E8),
        );
      default:
        final pick = _adjectives[seed % _adjectives.length];
        final color = switch (pick) {
          'Crimson' || 'Scarlet' => const Color(0xFFA62B2B),
          'Golden' || 'Amber' || 'Solar' => const Color(0xFFC98A1B),
          'Neon' || 'Electric' => const Color(0xFFD94FA8),
          'Frost' || 'Lunar' => const Color(0xFF2C5F8A),
          'Emerald' => const Color(0xFF2F7A55),
          'Obsidian' => const Color(0xFF25282D),
          _ => const Color(0xFFB5621F),
        };
        final light = color.computeLuminance() < 0.25;
        return (
          color,
          light ? const Color(0xFFF5F7FA) : const Color(0xFF20160D),
          light ? const Color(0xFFFFD28A) : const Color(0xFFFFE2B8),
        );
    }
  }

  static String _adjective(String lower, int seed) {
    const words = <(String, String)>[
      ('cosmic', 'Cosmic'),
      ('midnight', 'Midnight'),
      ('neon', 'Neon'),
      ('golden', 'Golden'),
      ('gold', 'Golden'),
      ('warm', 'Velvet'),
      ('dreamy', 'Lunar'),
      ('vintage', 'Dusty'),
      ('heavy', 'Molten'),
      ('metal', 'Obsidian'),
      ('electric', 'Electric'),
      ('space', 'Cosmic'),
      ('wild', 'Wild'),
      ('ambient', 'Hollow'),
      ('ancient', 'Ancient'),
      ('bright', 'Solar'),
      ('dark', 'Obsidian'),
      ('crimson', 'Crimson'),
      ('red', 'Scarlet'),
      ('green', 'Emerald'),
      ('amber', 'Amber'),
    ];
    for (final (keyword, adjective) in words) {
      if (lower.contains(keyword)) return adjective;
    }
    return _adjectives[seed % _adjectives.length];
  }

  static PedalArtStyle _artStyle(String lower, int seed) {
    bool has(List<String> words) => words.any(lower.contains);
    if (has(['bolt', 'lightning', 'distort', 'metal', 'power', 'heavy'])) {
      return PedalArtStyle.bolts;
    }
    if (has(['wave', 'chorus', 'tremolo', 'ocean', 'tape', 'echo', 'delay'])) {
      return PedalArtStyle.waves;
    }
    if (has(['star', 'cosmic', 'space', 'shimmer', 'ambient', 'dreamy'])) {
      return PedalArtStyle.stars;
    }
    if (has(['phaser', 'swirl', 'phase', 'ring', 'halo'])) {
      return PedalArtStyle.rings;
    }
    if (has(['retro', 'pop', 'synth', 'dot'])) {
      return PedalArtStyle.dots;
    }
    return PedalArtStyle.values[seed % PedalArtStyle.values.length];
  }

  static int _knobCount(String lower, int seed) {
    if (lower.contains('one knob') || lower.contains('single knob')) return 2;
    if (lower.contains('many knob') || lower.contains('lots of knob')) return 4;
    return 2 + (seed % 3);
  }

  static double _pct(double value) =>
      value.clamp(0.0, 100.0).roundToDouble();

  static int _stableHash(String text) {
    var hash = 2166136261;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash;
  }
}

class _PedalRecipe {
  const _PedalRecipe({
    required this.family,
    required this.noun,
    required this.character,
    required this.blockId,
    required this.parameters,
  });

  final String family;
  final String noun;
  final String character;
  final String blockId;
  final Map<int, double> parameters;
}

/// A generated pedal preview with custom art. The body color, label, motif,
/// knobs, LED, and footswitch come from the prompt.
class CustomPedalArt extends StatelessWidget {
  const CustomPedalArt({
    super.key,
    required this.pedal,
    this.size = 180,
  });

  final GeneratedPedal pedal;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 1.38),
      painter: _CustomPedalArtPainter(pedal),
    );
  }
}

class _CustomPedalArtPainter extends CustomPainter {
  const _CustomPedalArtPainter(this.pedal);

  final GeneratedPedal pedal;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    var w = size.width;
    var h = w / 0.72;
    if (h > size.height) {
      h = size.height;
      w = h * 0.72;
    }
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: w,
      height: h,
    );
    canvas.save();
    canvas.translate(rect.left, rect.top);

    final bodyColor = pedal.bodyColor;
    final dark = Color.lerp(bodyColor, Colors.black, 0.32)!;
    final light = Color.lerp(bodyColor, Colors.white, 0.22)!;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(w * 0.15),
    );

    // Drop shadow and pedal body.
    canvas.drawRRect(
      body.shift(Offset(0, h * 0.012)),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, bodyColor, dark],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Motif clipped to the pedal face.
    canvas.save();
    canvas.clipRRect(body);
    _paintMotif(canvas, Size(w, h), pedal.artStyle, pedal.accentColor);
    canvas.restore();

    // Frame and side rails.
    canvas.drawRRect(
      body,
      Paint()
        ..color = dark
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, w * 0.025),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.035, h * 0.025, w * 0.93, h * 0.95),
        Radius.circular(w * 0.12),
      ),
      Paint()
        ..color = pedal.accentColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, w * 0.008),
    );

    // Knobs.
    final count = pedal.knobCount.clamp(2, 4);
    final knobR = w * (count >= 4 ? 0.070 : 0.085);
    final knobY = h * 0.145;
    final left = w * 0.22;
    final right = w * 0.78;
    for (var i = 0; i < count; i++) {
      final t = count == 1 ? 0.5 : i / (count - 1);
      final center = Offset(left + (right - left) * t, knobY);
      canvas.drawCircle(
        center,
        knobR,
        Paint()..color = const Color(0xFF16191D),
      );
      canvas.drawCircle(
        center,
        knobR,
        Paint()
          ..color = pedal.accentColor.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.7, knobR * 0.16),
      );
      final angle = -2.4 + (i * 0.9);
      final dir = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + dir * (knobR * 0.2),
        center + dir * (knobR * 0.82),
        Paint()
          ..color = const Color(0xFFF4F6F8)
          ..strokeWidth = math.max(0.9, knobR * 0.22)
          ..strokeCap = StrokeCap.round,
      );
    }

    // Status LED with a soft halo.
    final ledCenter = Offset(w / 2, h * 0.285);
    canvas.drawCircle(
      ledCenter,
      w * 0.075,
      Paint()..color = pedal.accentColor.withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      ledCenter,
      w * 0.040,
      Paint()..color = pedal.accentColor,
    );
    canvas.drawCircle(
      ledCenter - Offset(w * 0.012, w * 0.012),
      w * 0.013,
      Paint()..color = Colors.white.withValues(alpha: 0.8),
    );

    // Name plate.
    final namePainter = TextPainter(
      text: TextSpan(
        text: pedal.name.toUpperCase(),
        style: TextStyle(
          color: pedal.labelColor,
          fontFamily: toneBrandFontFamily,
          fontSize: w * 0.085,
          fontWeight: FontWeight.w700,
          letterSpacing: w * 0.006,
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.35),
              offset: Offset(0, w * 0.006),
              blurRadius: w * 0.012,
            ),
          ],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    );
    namePainter.layout(maxWidth: w * 0.80);
    namePainter.paint(
      canvas,
      Offset(w / 2 - namePainter.width / 2, h * 0.405),
    );

    // Small family tag.
    final tagPainter = TextPainter(
      text: TextSpan(
        text: pedal.family.toUpperCase(),
        style: TextStyle(
          color: pedal.labelColor.withValues(alpha: 0.82),
          fontFamily: toneBrandFontFamily,
          fontSize: w * 0.042,
          fontWeight: FontWeight.w600,
          letterSpacing: w * 0.012,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    );
    tagPainter.layout(maxWidth: w * 0.75);
    tagPainter.paint(
      canvas,
      Offset(w / 2 - tagPainter.width / 2, h * 0.585),
    );

    // Footswitch.
    final switchCenter = Offset(w / 2, h * 0.80);
    final outer = w * 0.17;
    canvas.drawCircle(
      switchCenter,
      outer,
      Paint()..color = const Color(0xFF8E959A),
    );
    canvas.drawCircle(
      switchCenter,
      outer * 0.78,
      Paint()..color = const Color(0xFFC4C9CD),
    );
    canvas.drawCircle(
      switchCenter,
      outer * 0.54,
      Paint()..color = const Color(0xFF9EA4A9),
    );
    canvas.drawCircle(
      switchCenter - Offset(outer * 0.08, outer * 0.10),
      outer * 0.15,
      Paint()..color = Colors.white.withValues(alpha: 0.7),
    );

    canvas.restore();
  }

  void _paintMotif(Canvas canvas, Size s, PedalArtStyle style, Color accent) {
    final w = s.width;
    final h = s.height;
    final paint = Paint()
      ..color = accent.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, w * 0.012);
    final fill = Paint()..color = accent.withValues(alpha: 0.18);
    switch (style) {
      case PedalArtStyle.stripes:
        for (var i = -4; i < 10; i++) {
          final x = w * i / 6;
          canvas.drawLine(
            Offset(x, 0),
            Offset(x + h * 0.55, h),
            paint,
          );
        }
      case PedalArtStyle.bolts:
        for (var i = 0; i < 3; i++) {
          final x = w * (0.18 + i * 0.34);
          final top = h * (0.06 + (i.isEven ? 0.0 : 0.08));
          final path = Path()
            ..moveTo(x, top)
            ..lineTo(x + w * 0.10, top + h * 0.12)
            ..lineTo(x + w * 0.02, top + h * 0.13)
            ..lineTo(x + w * 0.12, top + h * 0.28);
          canvas.drawPath(path, paint);
        }
      case PedalArtStyle.waves:
        for (var row = 0; row < 4; row++) {
          final path = Path();
          final baseY = h * (0.14 + row * 0.22);
          for (double x = 0; x <= w; x += 2) {
            final y = baseY + math.sin((x / w) * math.pi * 3 + row) * h * 0.035;
            if (x == 0) {
              path.moveTo(x, y);
            } else {
              path.lineTo(x, y);
            }
          }
          canvas.drawPath(path, paint);
        }
      case PedalArtStyle.stars:
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 4; c++) {
            final cx = w * (0.12 + c * 0.25) + (r.isOdd ? w * 0.08 : 0);
            final cy = h * (0.12 + r * 0.22);
            final radius = w * (0.035 + ((r + c) % 3) * 0.010);
            final path = Path()
              ..moveTo(cx, cy - radius)
              ..lineTo(cx + radius * 0.32, cy - radius * 0.32)
              ..lineTo(cx + radius, cy)
              ..lineTo(cx + radius * 0.32, cy + radius * 0.32)
              ..lineTo(cx, cy + radius)
              ..lineTo(cx - radius * 0.32, cy + radius * 0.32)
              ..lineTo(cx - radius, cy)
              ..lineTo(cx - radius * 0.32, cy - radius * 0.32)
              ..close();
            canvas.drawPath(path, fill);
          }
        }
      case PedalArtStyle.dots:
        for (var r = 0; r < 7; r++) {
          for (var c = 0; c < 5; c++) {
            final cx = w * (0.10 + c * 0.20) + (r.isOdd ? w * 0.06 : 0);
            final cy = h * (0.08 + r * 0.14);
            canvas.drawCircle(Offset(cx, cy), w * 0.022, fill);
          }
        }
      case PedalArtStyle.rings:
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(
            Offset(w * (0.24 + i * 0.26), h * (0.16 + i * 0.26)),
            w * (0.16 + i * 0.07),
            paint,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _CustomPedalArtPainter old) {
    final a = old.pedal;
    final b = pedal;
    return a.name != b.name ||
        a.bodyColor != b.bodyColor ||
        a.labelColor != b.labelColor ||
        a.accentColor != b.accentColor ||
        a.artStyle != b.artStyle ||
        a.knobCount != b.knobCount ||
        a.family != b.family;
  }
}
