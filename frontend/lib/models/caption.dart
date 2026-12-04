import 'package:flutter/material.dart';

import '../templates/caption_templates.dart';
export '../templates/caption_templates.dart';

/// Mirrors schemas.WordStyle on the backend.
enum WordStyle { normal, highlight, emphasis }

WordStyle wordStyleFromString(String s) => switch (s) {
      'highlight' => WordStyle.highlight,
      'emphasis' => WordStyle.emphasis,
      _ => WordStyle.normal,
    };

String wordStyleToString(WordStyle s) => switch (s) {
      WordStyle.highlight => 'highlight',
      WordStyle.emphasis => 'emphasis',
      WordStyle.normal => 'normal',
    };

class CaptionWord {
  CaptionWord(
      {required this.text,
      required this.start,
      required this.end,
      required this.style,
      this.weight = 50});

  final String text;
  final double start;
  final double end;
  final WordStyle style;
  final int weight; // 20-100 context importance assigned by Gemini

  /// Manual per-word style editing (spec: "user can also manually edit
  /// those captions"): tapping a word in the editor cycles its emphasis
  /// level without touching timing or text.
  CaptionWord cycleStyle() {
    final next = switch (style) {
      WordStyle.normal => WordStyle.highlight,
      WordStyle.highlight => WordStyle.emphasis,
      WordStyle.emphasis => WordStyle.normal,
    };
    return copyWith(style: next);
  }

  CaptionWord copyWith(
          {String? text,
          double? start,
          double? end,
          WordStyle? style,
          int? weight}) =>
      CaptionWord(
        text: text ?? this.text,
        start: start ?? this.start,
        end: end ?? this.end,
        style: style ?? this.style,
        weight: weight ?? this.weight,
      );

  factory CaptionWord.fromJson(Map<String, dynamic> json) => CaptionWord(
        text: json['text'] as String,
        start: (json['start'] as num).toDouble(),
        end: (json['end'] as num).toDouble(),
        style: wordStyleFromString(json['style'] as String? ?? 'normal'),
        weight: ((json['weight'] as num?)?.toInt() ?? 50).clamp(20, 100),
      );

  Map<String, dynamic> toJson() => {
        'text': text,
        'start': start,
        'end': end,
        'style': wordStyleToString(style),
        'weight': weight,
      };
}

/// Splits a caption segment into short display lines. Word weights determine
/// how many lines to use; each line contains at most four words and lines are
/// balanced to three or four words where possible.
List<List<int>> captionWordGroups(List<CaptionWord> words) {
  if (words.isEmpty) return const [];

  const minWordsPerLine = 3;
  const maxWordsPerLine = 4;
  const targetWeightPerLine = 200;
  final groups = <List<int>>[];
  var group = <int>[];
  var groupWeight = 0;

  for (var i = 0; i < words.length; i++) {
    group.add(i);
    groupWeight += words[i].weight.clamp(20, 100).toInt();
    if (group.length == maxWordsPerLine ||
        (group.length >= minWordsPerLine &&
            groupWeight >= targetWeightPerLine)) {
      groups.add(group);
      group = <int>[];
      groupWeight = 0;
    }
  }
  if (group.isNotEmpty) groups.add(group);

  final minimumGroups = (words.length + maxWordsPerLine - 1) ~/ maxWordsPerLine;
  final maximumGroups =
      words.length < 6 ? minimumGroups : words.length ~/ minWordsPerLine;
  final lineCount = groups.length.clamp(minimumGroups, maximumGroups).toInt();
  final wordsPerLine = words.length ~/ lineCount;
  final extraWords = words.length % lineCount;
  final balancedGroups = <List<int>>[];
  var nextWord = 0;
  for (var i = 0; i < lineCount; i++) {
    final count = wordsPerLine + (i < extraWords ? 1 : 0);
    balancedGroups.add(List<int>.generate(count, (_) => nextWord++));
  }
  return balancedGroups;
}

/// Word grouping for older captions that have text but no word timings.
/// Groups are balanced to three or four words where possible.
List<String> captionTextGroups(String text) {
  final tokens = text.trim().split(RegExp(r'\s+'))
    ..removeWhere((token) => token.isEmpty);
  if (tokens.isEmpty) return const [];
  final lineCount = (tokens.length + 3) ~/ 4;
  final wordsPerLine = tokens.length ~/ lineCount;
  final extraWords = tokens.length % lineCount;
  final groups = <String>[];
  var start = 0;
  for (var i = 0; i < lineCount; i++) {
    final count = wordsPerLine + (i < extraWords ? 1 : 0);
    groups.add(tokens.skip(start).take(count).join(' '));
    start += count;
  }
  return groups;
}

class CaptionSegment {
  CaptionSegment({
    required this.start,
    required this.end,
    required this.text,
    required this.weight,
    required this.words,
    this.speaker,
    this.positionX,
    this.positionY,
    this.scale,
    this.rotationDegrees,
    this.stylePreset,
    this.fontFamily,
    this.fontSize,
    this.motionEnabled,
  });

  final double start;
  final double end;
  final String text;
  final double
      weight; // 0.0-1.0, Gemini's context-weight judgment for this line
  final List<CaptionWord> words;
  final String? speaker;
  final double? positionX;
  final double? positionY;
  final double? scale;
  final double? rotationDegrees;
  final String? stylePreset;
  final String? fontFamily;
  final int? fontSize;
  final bool? motionEnabled;

  CaptionSegment copyWith({
    String? text,
    double? start,
    double? end,
    List<CaptionWord>? words,
    String? speaker,
    double? positionX,
    double? positionY,
    double? scale,
    double? rotationDegrees,
    String? stylePreset,
    String? fontFamily,
    bool clearFontFamily = false,
    int? fontSize,
    bool? motionEnabled,
  }) =>
      CaptionSegment(
        start: start ?? this.start,
        end: end ?? this.end,
        text: text ?? this.text,
        weight: weight,
        words: words ?? this.words,
        speaker: speaker ?? this.speaker,
        positionX: positionX ?? this.positionX,
        positionY: positionY ?? this.positionY,
        scale: scale ?? this.scale,
        rotationDegrees: rotationDegrees ?? this.rotationDegrees,
        stylePreset: stylePreset ?? this.stylePreset,
        fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
        fontSize: fontSize ?? this.fontSize,
        motionEnabled: motionEnabled ?? this.motionEnabled,
      );

  factory CaptionSegment.fromJson(Map<String, dynamic> json) => CaptionSegment(
        start: (json['start'] as num).toDouble(),
        end: (json['end'] as num).toDouble(),
        text: json['text'] as String,
        speaker: json['speaker'] as String?,
        positionX: (json['position_x'] as num?)?.toDouble(),
        positionY: (json['position_y'] as num?)?.toDouble(),
        scale: (json['scale'] as num?)?.toDouble(),
        rotationDegrees: (json['rotation_degrees'] as num?)?.toDouble(),
        stylePreset: json['style_preset'] as String?,
        fontFamily: normalizedCaptionFont(json['font_family'] as String?),
        fontSize: (json['font_size'] as num?)?.toInt(),
        motionEnabled: json['motion_enabled'] as bool?,
        weight: (json['weight'] as num?)?.toDouble() ?? 0.5,
        words: (json['words'] as List<dynamic>? ?? [])
            .map((w) => CaptionWord.fromJson(w as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'text': text,
        if (speaker != null) 'speaker': speaker,
        'weight': weight,
        if (positionX != null) 'position_x': positionX,
        if (positionY != null) 'position_y': positionY,
        if (scale != null) 'scale': scale,
        if (rotationDegrees != null) 'rotation_degrees': rotationDegrees,
        if (stylePreset != null) 'style_preset': stylePreset,
        if (fontFamily != null) 'font_family': fontFamily,
        if (fontSize != null) 'font_size': fontSize,
        if (motionEnabled != null) 'motion_enabled': motionEnabled,
        'words': words.map((w) => w.toJson()).toList(),
      };
}

class CaptionTranscript {
  CaptionTranscript({
    required this.language,
    required this.segments,
    this.sourceTrack,
    List<CaptionTrack> translationTracks = const [],
    CaptionTrack? translationTrack,
    this.activeTrack = 'source',
    this.activeTranslationLanguage,
    this.captionScript = 'native',
  }) : translationTracks = _mergeTranslationTracks(
          translationTracks,
          translationTrack,
        );

  final String language;
  final List<CaptionSegment> segments;
  final CaptionTrack? sourceTrack;
  final List<CaptionTrack> translationTracks;
  final String activeTrack;
  final String? activeTranslationLanguage;
  final String captionScript;

  CaptionTrack? get activeTranslationTrack {
    final selectedLanguage = activeTranslationLanguage ??
        (activeTrack == 'translation' ? language : null);
    if (selectedLanguage != null) {
      for (final track in translationTracks) {
        if (track.language.toLowerCase() == selectedLanguage.toLowerCase()) {
          return track;
        }
      }
    }
    return translationTracks.isEmpty ? null : translationTracks.last;
  }

  /// Compatibility helper for older editor call sites and saved payloads.
  CaptionTrack? get translationTrack => activeTranslationTrack;

  CaptionTranscript copyWith({
    String? language,
    List<CaptionSegment>? segments,
    CaptionTrack? sourceTrack,
    List<CaptionTrack>? translationTracks,
    CaptionTrack? translationTrack,
    String? activeTrack,
    String? activeTranslationLanguage,
    String? captionScript,
  }) {
    final nextSegments = segments ?? this.segments;
    final nextLanguage = language ?? this.language;
    final nextActiveTrack = activeTrack ?? this.activeTrack;
    var nextSource = sourceTrack ?? this.sourceTrack;
    var nextTranslations = translationTracks ?? this.translationTracks;
    if (translationTrack != null) {
      nextTranslations =
          _mergeTranslationTracks(nextTranslations, translationTrack);
    }
    final nextTranslationLanguage = activeTranslationLanguage ??
        this.activeTranslationLanguage ??
        (nextActiveTrack == 'translation' ? nextLanguage : null);
    if (segments != null) {
      final active =
          CaptionTrack(language: nextLanguage, segments: nextSegments);
      if (nextActiveTrack == 'translation') {
        nextTranslations = _mergeTranslationTracks(nextTranslations, active);
      } else {
        nextSource = active;
      }
    }
    return CaptionTranscript(
      language: nextLanguage,
      segments: nextSegments,
      sourceTrack: nextSource,
      translationTracks: nextTranslations,
      activeTrack: nextActiveTrack,
      activeTranslationLanguage: nextTranslationLanguage,
      captionScript: captionScript ?? this.captionScript,
    );
  }

  factory CaptionTranscript.fromJson(Map<String, dynamic> json) {
    final activeTrack = json['active_track'] as String? ?? 'source';
    final savedTracks = (json['translation_tracks'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(CaptionTrack.fromJson)
        .toList();
    final legacyTrack = json['translation_track'] is Map<String, dynamic>
        ? CaptionTrack.fromJson(
            json['translation_track'] as Map<String, dynamic>)
        : null;
    return CaptionTranscript(
      language: json['language'] as String,
      segments: (json['segments'] as List<dynamic>? ?? [])
          .map((s) => CaptionSegment.fromJson(s as Map<String, dynamic>))
          .toList(),
      sourceTrack: json['source_track'] is Map<String, dynamic>
          ? CaptionTrack.fromJson(json['source_track'] as Map<String, dynamic>)
          : (activeTrack == 'translation'
              ? null
              : CaptionTrack.fromActiveJson(json)),
      translationTracks: savedTracks,
      translationTrack: legacyTrack,
      activeTrack: activeTrack,
      activeTranslationLanguage: json['active_translation_language']
              as String? ??
          (activeTrack == 'translation' ? json['language'] as String? : null),
      captionScript: json['caption_script'] as String? ?? 'native',
    );
  }

  Map<String, dynamic> toJson() {
    final activeTranslation = activeTranslationTrack;
    return {
      'language': language,
      'segments': segments.map((s) => s.toJson()).toList(),
      if (sourceTrack != null) 'source_track': sourceTrack!.toJson(),
      if (translationTracks.isNotEmpty)
        'translation_tracks':
            translationTracks.map((track) => track.toJson()).toList(),
      if (activeTranslation != null)
        'translation_track': activeTranslation.toJson(),
      'active_track': activeTrack,
      'caption_script': captionScript,
      if (activeTranslation != null)
        'active_translation_language': activeTranslation.language,
    };
  }

  static List<CaptionTrack> _mergeTranslationTracks(
    List<CaptionTrack> tracks,
    CaptionTrack? replacement,
  ) {
    final merged = [...tracks];
    if (replacement == null) return merged;
    final index = merged.indexWhere((track) =>
        track.language.toLowerCase() == replacement.language.toLowerCase());
    if (index < 0) {
      merged.add(replacement);
    } else {
      merged[index] = replacement;
    }
    return merged;
  }
}

class CaptionTrack {
  const CaptionTrack({required this.language, required this.segments});

  final String language;
  final List<CaptionSegment> segments;

  factory CaptionTrack.fromActiveJson(Map<String, dynamic> json) =>
      CaptionTrack(
        language: json['language'] as String,
        segments: (json['segments'] as List<dynamic>? ?? [])
            .map((s) => CaptionSegment.fromJson(s as Map<String, dynamic>))
            .toList(),
      );

  factory CaptionTrack.fromJson(Map<String, dynamic> json) =>
      CaptionTrack.fromActiveJson(json);

  Map<String, dynamic> toJson() => {
        'language': language,
        'segments': segments.map((s) => s.toJson()).toList(),
      };
}

String detectedCaptionScript(CaptionTrack track, {String fallback = 'native'}) {
  if (track.language.toLowerCase().trim() == 'urdu') {
    final text = track.segments.map((segment) => segment.text).join(' ');
    if (RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]').hasMatch(text)) {
      return 'native';
    }
    if (RegExp(r'[A-Za-z]').hasMatch(text)) return 'roman';
  }
  return fallback;
}

String? normalizedCaptionFont(String? family) => switch (family) {
      null => null,
      'Arial' => 'Roboto',
      'Georgia' || 'Times New Roman' => 'Lato',
      'Courier New' => 'Roboto',
      _ => family,
    };

/// Mirrors schemas.StyleOverrides. Color values stay as #RRGGBB on the wire
/// and are converted to Flutter [Color] by the shared preview/export scene.
class StyleOverrides {
  const StyleOverrides({
    this.primaryColor,
    this.highlightColor,
    this.emphasisColor,
    this.backgroundColor,
    this.backgroundOpacity,
    this.fontSize,
    this.fontFamily,
    this.letterSpacing,
    this.italic,
    this.bold,
    this.position,
    this.positionX,
    this.positionY,
    this.scale = 1,
    this.rotationDegrees = 0,
    this.motionEnabled = false,
    this.liquidGlassEnabled = false,
  });

  final String? primaryColor;
  final String? highlightColor;
  final String? emphasisColor;
  final String? backgroundColor;
  final double? backgroundOpacity;
  final int? fontSize;
  final String? fontFamily;
  final double? letterSpacing;
  final bool? italic;
  final bool? bold;
  final String? position; // "top" | "center" | "bottom"
  final double? positionX; // normalized 0.0-1.0 caption center
  final double? positionY; // normalized 0.0-1.0 caption center
  final double scale;
  final double rotationDegrees;
  final bool motionEnabled;
  final bool liquidGlassEnabled;

  StyleOverrides copyWith({
    String? primaryColor,
    String? highlightColor,
    String? emphasisColor,
    String? backgroundColor,
    double? backgroundOpacity,
    int? fontSize,
    String? fontFamily,
    bool clearFontFamily = false,
    double? letterSpacing,
    bool? italic,
    bool? bold,
    String? position,
    bool clearPosition = false,
    double? positionX,
    double? positionY,
    double? scale,
    double? rotationDegrees,
    bool? motionEnabled,
    bool? liquidGlassEnabled,
  }) =>
      StyleOverrides(
        primaryColor: primaryColor ?? this.primaryColor,
        highlightColor: highlightColor ?? this.highlightColor,
        emphasisColor: emphasisColor ?? this.emphasisColor,
        backgroundColor: backgroundColor ?? this.backgroundColor,
        backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
        fontSize: fontSize ?? this.fontSize,
        fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
        letterSpacing: letterSpacing ?? this.letterSpacing,
        italic: italic ?? this.italic,
        bold: bold ?? this.bold,
        position: clearPosition ? null : (position ?? this.position),
        positionX: positionX ?? this.positionX,
        positionY: positionY ?? this.positionY,
        scale: scale ?? this.scale,
        rotationDegrees: rotationDegrees ?? this.rotationDegrees,
        motionEnabled: motionEnabled ?? this.motionEnabled,
        liquidGlassEnabled: liquidGlassEnabled ?? this.liquidGlassEnabled,
      );

  factory StyleOverrides.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const StyleOverrides();
    return StyleOverrides(
      primaryColor: json['primary_color'] as String?,
      highlightColor: json['highlight_color'] as String?,
      emphasisColor: json['emphasis_color'] as String?,
      backgroundColor: json['background_color'] as String?,
      backgroundOpacity: (json['background_opacity'] as num?)?.toDouble(),
      fontSize: (json['font_size'] as num?)?.toInt(),
      fontFamily: normalizedCaptionFont(json['font_family'] as String?),
      letterSpacing: (json['letter_spacing'] as num?)?.toDouble(),
      italic: json['italic'] as bool?,
      bold: json['bold'] as bool?,
      position: json['position'] as String?,
      positionX: (json['position_x'] as num?)?.toDouble(),
      positionY: (json['position_y'] as num?)?.toDouble(),
      scale: (json['scale'] as num?)?.toDouble() ?? 1,
      rotationDegrees: (json['rotation_degrees'] as num?)?.toDouble() ?? 0,
      motionEnabled: json['motion_enabled'] as bool? ?? false,
      liquidGlassEnabled: json['liquid_glass_enabled'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        if (primaryColor != null) 'primary_color': primaryColor,
        if (highlightColor != null) 'highlight_color': highlightColor,
        if (emphasisColor != null) 'emphasis_color': emphasisColor,
        if (backgroundColor != null) 'background_color': backgroundColor,
        if (backgroundOpacity != null) 'background_opacity': backgroundOpacity,
        if (fontSize != null) 'font_size': fontSize,
        if (fontFamily != null) 'font_family': fontFamily,
        if (letterSpacing != null) 'letter_spacing': letterSpacing,
        if (italic != null) 'italic': italic,
        if (bold != null) 'bold': bold,
        if (position != null) 'position': position,
        if (positionX != null) 'position_x': positionX,
        if (positionY != null) 'position_y': positionY,
        if (scale != 1) 'scale': scale,
        if (rotationDegrees != 0) 'rotation_degrees': rotationDegrees,
        'motion_enabled': motionEnabled,
        'liquid_glass_enabled': liquidGlassEnabled,
      };
}

Color colorFromHex(String hex) {
  final h = hex.replaceFirst('#', '');
  return Color(int.parse('FF$h', radix: 16));
}

String colorToHex(Color color) =>
    '#${color.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

/// A caption preset rendered by CaptionScene in both the live editor and the
/// export worker. Static and animated presets share the same visual model.

final Map<String, String> kCaptionPresetLabels = {
  for (final p in kCaptionPresets) p.id: p.label,
};

CaptionPresetInfo presetInfoFor(String id) {
  const aliases = {
    'clean': 'minimal',
    'bold': 'comic',
    'highlight': 'creator',
    'dynamic': 'classic',
    'elegant': 'cinematic'
  };
  final resolved = aliases[id] ?? id;
  return kCaptionPresets.firstWhere((p) => p.id == resolved,
      orElse: () => kCaptionPresets.first);
}
