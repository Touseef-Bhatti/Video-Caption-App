import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_exception.dart';
import '../models/caption.dart';
import 'core_providers.dart';
import 'settings_provider.dart';

const Map<String, String> kVideoFormatLabels = {
  '9:16': '9:16  ·  Reel / TikTok',
  '1:1': '1:1  ·  Square',
  '4:5': '4:5  ·  Portrait',
  '16:9': '16:9  ·  YouTube',
  'original': 'Original video size',
};

class CaptionEditorState {
  const CaptionEditorState({
    this.transcript,
    this.stylePreset = 'classic',
    this.styleOverrides = const StyleOverrides(),
    this.videoFormat = 'original',
    this.isLoading = true,
    this.isSaving = false,
    this.isRendering = false,
    this.isTranslating = false,
    this.isChangingScript = false,
    this.hasUnsavedChanges = false,
    this.hasUnrenderedChanges = false,
    this.canUndo = false,
    this.canRedo = false,
    this.errorMessage,
    this.lastRenderJobId,
  });

  final CaptionTranscript? transcript;
  final String stylePreset;
  final StyleOverrides styleOverrides;
  final String videoFormat;
  final bool isLoading;
  final bool isSaving;
  final bool isRendering;
  final bool isTranslating;
  final bool isChangingScript;
  final bool hasUnsavedChanges;
  final bool hasUnrenderedChanges;
  final bool canUndo;
  final bool canRedo;
  final String? errorMessage;
  final String? lastRenderJobId;

  CaptionEditorState copyWith({
    CaptionTranscript? transcript,
    String? stylePreset,
    StyleOverrides? styleOverrides,
    String? videoFormat,
    bool? isLoading,
    bool? isSaving,
    bool? isRendering,
    bool? isTranslating,
    bool? isChangingScript,
    bool? hasUnsavedChanges,
    bool? hasUnrenderedChanges,
    bool? canUndo,
    bool? canRedo,
    String? errorMessage,
    bool clearError = false,
    String? lastRenderJobId,
  }) =>
      CaptionEditorState(
        transcript: transcript ?? this.transcript,
        stylePreset: stylePreset ?? this.stylePreset,
        styleOverrides: styleOverrides ?? this.styleOverrides,
        videoFormat: videoFormat ?? this.videoFormat,
        isLoading: isLoading ?? this.isLoading,
        isSaving: isSaving ?? this.isSaving,
        isRendering: isRendering ?? this.isRendering,
        isTranslating: isTranslating ?? this.isTranslating,
        isChangingScript: isChangingScript ?? this.isChangingScript,
        hasUnsavedChanges: hasUnsavedChanges ?? this.hasUnsavedChanges,
        hasUnrenderedChanges: hasUnrenderedChanges ?? this.hasUnrenderedChanges,
        canUndo: canUndo ?? this.canUndo,
        canRedo: canRedo ?? this.canRedo,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        lastRenderJobId: lastRenderJobId ?? this.lastRenderJobId,
      );
}

class CaptionEditorNotifier extends StateNotifier<CaptionEditorState> {
  CaptionEditorNotifier(this._ref, this.projectId)
      : super(const CaptionEditorState()) {
    load();
  }

  final Ref _ref;
  final String projectId;
  int _editRevision = 0;
  int? _renderRevision;
  String? _savedFingerprint;
  int? _activeRenderResolution;
  int? _activeRenderFps;
  Future<bool>? _saveFuture;
  final List<_CaptionEditSnapshot> _undoStack = [];
  final List<_CaptionEditSnapshot> _redoStack = [];

  _CaptionEditSnapshot _snapshot() => _CaptionEditSnapshot(
        transcript: state.transcript,
        preset: state.stylePreset,
        overrides: state.styleOverrides,
        format: state.videoFormat,
      );

  void _recordEdit() {
    if (state.transcript == null) return;
    _undoStack.add(_snapshot());
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _redoStack.clear();
    state = state.copyWith(canUndo: true, canRedo: false);
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_snapshot());
    final previous = _undoStack.removeLast();
    _editRevision++;
    state = state.copyWith(
      transcript: previous.transcript,
      stylePreset: previous.preset,
      styleOverrides: previous.overrides,
      videoFormat: previous.format,
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
      canUndo: _undoStack.isNotEmpty,
      canRedo: true,
    );
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_snapshot());
    final next = _redoStack.removeLast();
    _editRevision++;
    state = state.copyWith(
      transcript: next.transcript,
      stylePreset: next.preset,
      styleOverrides: next.overrides,
      videoFormat: next.format,
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
      canUndo: true,
      canRedo: _redoStack.isNotEmpty,
    );
  }

  bool _loadInProgress = false;

  Future<void> load({bool silent = false}) async {
    if (_loadInProgress) return;
    _loadInProgress = true;
    if (!silent) state = state.copyWith(isLoading: true, clearError: true);
    try {
      final json = await _ref
          .read(apiClientProvider)
          .get('/api/projects/$projectId/captions');
      _savedFingerprint = json['render_fingerprint'] as String?;
      state = state.copyWith(
        transcript: CaptionTranscript.fromJson(
            json['caption_data'] as Map<String, dynamic>),
        stylePreset: json['style_preset'] as String? ?? 'classic',
        styleOverrides: StyleOverrides.fromJson(
            json['style_overrides'] as Map<String, dynamic>?),
        videoFormat: json['aspect_ratio'] as String? ?? 'original',
        hasUnrenderedChanges: json['matching_export_id'] == null,
        isLoading: false,
        clearError: true,
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } finally {
      _loadInProgress = false;
    }
  }

  /// Manual per-word style edit (spec: user can manually edit captions) --
  /// tapping a word in the editor cycles normal -> highlight -> emphasis.
  void cycleWordStyle(int segmentIndex, int wordIndex) {
    _editRevision++;
    final transcript = state.transcript;
    if (transcript == null) return;
    _recordEdit();
    final segments = [...transcript.segments];
    final segment = segments[segmentIndex];
    final words = [...segment.words];
    words[wordIndex] = words[wordIndex].cycleStyle();
    segments[segmentIndex] = segment.copyWith(words: words);
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  /// Edits one word's text, keeping its timing and style. The renderer draws
  /// captions word by word, so this (not the segment text) is what changes
  /// the exported video; the segment's own text is rebuilt to match.
  void updateWordText(int segmentIndex, int wordIndex, String newText) {
    _editRevision++;
    final transcript = state.transcript;
    final cleaned = newText.trim();
    if (transcript == null || cleaned.isEmpty) return;
    _recordEdit();
    final segments = [...transcript.segments];
    final segment = segments[segmentIndex];
    final words = [...segment.words];
    words[wordIndex] = words[wordIndex].copyWith(text: cleaned);
    segments[segmentIndex] = segment.copyWith(
        words: words, text: words.map((w) => w.text).join(' '));
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void updateSegmentText(int segmentIndex, String newText) {
    _editRevision++;
    final transcript = state.transcript;
    if (transcript == null ||
        segmentIndex < 0 ||
        segmentIndex >= transcript.segments.length) return;
    _recordEdit();
    final segments = [...transcript.segments];
    final segment = segments[segmentIndex];
    final tokens = newText.trim().isEmpty
        ? <String>[]
        : newText.trim().split(RegExp(r'\s+'));
    var words = <CaptionWord>[];
    if (segment.words.isNotEmpty && tokens.isNotEmpty) {
      final totalCharacters =
          tokens.fold<int>(0, (total, token) => total + token.runes.length);
      var elapsedCharacters = 0;
      for (var i = 0; i < tokens.length; i++) {
        final oldIndex = tokens.length == 1 || segment.words.length == 1
            ? 0
            : (i * (segment.words.length - 1) / (tokens.length - 1)).round();
        final start = segment.start +
            (segment.end - segment.start) * elapsedCharacters / totalCharacters;
        elapsedCharacters += tokens[i].runes.length;
        final end = i == tokens.length - 1
            ? segment.end
            : segment.start +
                (segment.end - segment.start) *
                    elapsedCharacters /
                    totalCharacters;
        words.add(CaptionWord(
          text: tokens[i],
          start: start,
          end: end,
          style: segment.words[oldIndex].style,
          weight: segment.words[oldIndex].weight,
        ));
      }
    }
    segments[segmentIndex] = segment.copyWith(
      text: newText,
      words: words,
    );
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void updateSegmentTiming(int segmentIndex, double start, double end) {
    final transcript = state.transcript;
    if (transcript == null ||
        !start.isFinite ||
        !end.isFinite ||
        start < 0 ||
        end <= start) return;
    final old = transcript.segments[segmentIndex];
    if (start == old.start && end == old.end) return;
    final duration = old.end - old.start;
    if (duration <= 0) return;
    final newDuration = end - start;
    final words = old.words.map((word) {
      final wordStartRatio =
          ((word.start - old.start) / duration).clamp(0.0, 1.0);
      final wordEndRatio = ((word.end - old.start) / duration).clamp(0.0, 1.0);
      final wordStart = start + wordStartRatio * newDuration;
      final wordEnd = start + wordEndRatio * newDuration;
      return word.copyWith(start: wordStart, end: wordEnd);
    }).toList();
    _recordEdit();
    _editRevision++;
    final segments = [...transcript.segments];
    segments[segmentIndex] = old.copyWith(start: start, end: end, words: words);
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void deleteSegment(int segmentIndex) {
    final transcript = state.transcript;
    if (transcript == null ||
        segmentIndex < 0 ||
        segmentIndex >= transcript.segments.length) return;
    _recordEdit();
    _editRevision++;
    final segments = [...transcript.segments]..removeAt(segmentIndex);
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  bool splitSegment(int segmentIndex) {
    final transcript = state.transcript;
    if (transcript == null ||
        segmentIndex < 0 ||
        segmentIndex >= transcript.segments.length) return false;
    final segment = transcript.segments[segmentIndex];
    if (segment.end - segment.start <= 0.002) return false;
    List<CaptionWord> leftWords;
    List<CaptionWord> rightWords;
    if (segment.words.length >= 2) {
      final middle = segment.words.length ~/ 2;
      leftWords = segment.words.sublist(0, middle);
      rightWords = segment.words.sublist(middle);
    } else {
      final tokens = segment.text.trim().split(RegExp(r'\s+'));
      if (tokens.length < 2) return false;
      final middle = tokens.length ~/ 2;
      leftWords = [];
      rightWords = [];
      final leftText = tokens.sublist(0, middle).join(' ');
      final rightText = tokens.sublist(middle).join(' ');
      final splitAt = (segment.start + segment.end) / 2;
      _recordEdit();
      _editRevision++;
      final segments = [...transcript.segments];
      segments.replaceRange(segmentIndex, segmentIndex + 1, [
        CaptionSegment(
            start: segment.start,
            end: splitAt,
            text: leftText,
            weight: segment.weight,
            words: leftWords,
            speaker: segment.speaker),
        CaptionSegment(
            start: splitAt,
            end: segment.end,
            text: rightText,
            weight: segment.weight,
            words: rightWords,
            speaker: segment.speaker),
      ]);
      state = state.copyWith(
          transcript: transcript.copyWith(segments: segments),
          hasUnsavedChanges: true,
          hasUnrenderedChanges: true);
      return true;
    }
    final splitAt = ((leftWords.last.end + rightWords.first.start) / 2)
        .clamp(segment.start + 0.001, segment.end - 0.001)
        .toDouble();
    final left = CaptionSegment(
        start: segment.start,
        end: splitAt,
        text: leftWords.map((word) => word.text).join(' '),
        weight: segment.weight,
        words: leftWords,
        speaker: segment.speaker);
    final right = CaptionSegment(
        start: splitAt,
        end: segment.end,
        text: rightWords.map((word) => word.text).join(' '),
        weight: segment.weight,
        words: rightWords,
        speaker: segment.speaker);
    _recordEdit();
    _editRevision++;
    final segments = [...transcript.segments];
    segments.replaceRange(segmentIndex, segmentIndex + 1, [left, right]);
    state = state.copyWith(
        transcript: transcript.copyWith(segments: segments),
        hasUnsavedChanges: true,
        hasUnrenderedChanges: true);
    return true;
  }

  void mergeSegmentWithNext(int segmentIndex) {
    final transcript = state.transcript;
    if (transcript == null ||
        segmentIndex < 0 ||
        segmentIndex + 1 >= transcript.segments.length) return;
    final first = transcript.segments[segmentIndex];
    final second = transcript.segments[segmentIndex + 1];
    _recordEdit();
    _editRevision++;
    final merged = CaptionSegment(
      start: first.start,
      end: second.end,
      text: '${first.text.trim()} ${second.text.trim()}'.trim(),
      weight: (first.weight + second.weight) / 2,
      words: [...first.words, ...second.words],
      speaker: first.speaker == second.speaker ? first.speaker : null,
    );
    final segments = [...transcript.segments];
    segments.replaceRange(segmentIndex, segmentIndex + 2, [merged]);
    state = state.copyWith(
        transcript: transcript.copyWith(segments: segments),
        hasUnsavedChanges: true,
        hasUnrenderedChanges: true);
  }

  void setPreset(String presetId) {
    if (presetId == state.stylePreset) return;
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      stylePreset: presetId,
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void setStyleOverrides(StyleOverrides overrides) {
    if (overrides.toJson().toString() ==
        state.styleOverrides.toJson().toString()) return;
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      styleOverrides: overrides,
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  /// Clears global and per-caption styling so every caption uses the selected
  /// preset's defaults again.
  void resetCustomizations() {
    final transcript = state.transcript;
    final segments = transcript?.segments
        .map((segment) => CaptionSegment(
              start: segment.start,
              end: segment.end,
              text: segment.text,
              weight: segment.weight,
              words: segment.words,
              speaker: segment.speaker,
            ))
        .toList();
    final hasSegmentCustomizations = transcript?.segments.any((segment) =>
            segment.positionX != null ||
            segment.positionY != null ||
            segment.scale != null ||
            segment.rotationDegrees != null ||
            segment.stylePreset != null ||
            segment.fontFamily != null ||
            segment.fontSize != null ||
            segment.motionEnabled != null) ??
        false;
    final hasGlobalCustomizations = state.styleOverrides.toJson().toString() !=
        const StyleOverrides().toJson().toString();
    if (!hasSegmentCustomizations && !hasGlobalCustomizations) return;

    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      styleOverrides: const StyleOverrides(),
      transcript:
          transcript == null ? null : transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void updateSegmentTransform(
    int segmentIndex, {
    required double x,
    required double y,
    required double scale,
    required double rotationDegrees,
  }) {
    final transcript = state.transcript;
    if (transcript == null ||
        segmentIndex < 0 ||
        segmentIndex >= transcript.segments.length) return;
    final segments = transcript.segments
        .map((segment) => segment.copyWith(
              positionX: x.clamp(0.05, 0.95).toDouble(),
              positionY: y.clamp(0.05, 0.95).toDouble(),
              scale: scale.clamp(0.5, 2).toDouble(),
              rotationDegrees: rotationDegrees.clamp(-30, 30).toDouble(),
            ))
        .toList();
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void updateSegmentStyle(
    int segmentIndex, {
    String? stylePreset,
    String? fontFamily,
    bool clearFontFamily = false,
    int? fontSize,
    bool? motionEnabled,
  }) {
    final transcript = state.transcript;
    if (transcript == null ||
        segmentIndex < 0 ||
        segmentIndex >= transcript.segments.length) return;
    final segments = transcript.segments
        .map((segment) => segment.copyWith(
              stylePreset: stylePreset,
              fontFamily: fontFamily,
              clearFontFamily: clearFontFamily,
              fontSize: fontSize,
              motionEnabled: motionEnabled,
            ))
        .toList();
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void applySegmentStyleToAll(int segmentIndex) {
    final transcript = state.transcript;
    if (transcript == null ||
        segmentIndex < 0 ||
        segmentIndex >= transcript.segments.length) return;
    final selected = transcript.segments[segmentIndex];
    final overrides = state.styleOverrides;
    final segments = transcript.segments
        .map((segment) => segment.copyWith(
              stylePreset: selected.stylePreset ?? state.stylePreset,
              fontFamily: selected.fontFamily ?? overrides.fontFamily,
              clearFontFamily:
                  selected.fontFamily == null && overrides.fontFamily == null,
              fontSize: selected.fontSize ?? overrides.fontSize,
              motionEnabled: selected.motionEnabled ?? overrides.motionEnabled,
              positionX: selected.positionX ?? overrides.positionX,
              positionY: selected.positionY ?? overrides.positionY,
              scale: selected.scale ?? overrides.scale,
              rotationDegrees:
                  selected.rotationDegrees ?? overrides.rotationDegrees,
            ))
        .toList();
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      transcript: transcript.copyWith(segments: segments),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void setVideoFormat(String format) {
    if (!kVideoFormatLabels.containsKey(format) || format == state.videoFormat)
      return;
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      videoFormat: format,
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  /// Reflows timed words into caption cards with the requested word count.
  void setWordsPerCaption(int count) {
    if (count < 1 || count > 9) return;
    final transcript = state.transcript;
    if (transcript == null) return;
    final rebuilt = <CaptionSegment>[];
    for (final segment in transcript.segments) {
      if (segment.words.isEmpty) {
        rebuilt.add(segment);
        continue;
      }
      for (var start = 0; start < segment.words.length; start += count) {
        final words = segment.words.skip(start).take(count).toList();
        rebuilt.add(segment.copyWith(
          start: words.first.start,
          end: words.last.end,
          text: words.map((word) => word.text).join(' '),
          words: words,
        ));
      }
    }
    if (rebuilt.length == transcript.segments.length &&
        rebuilt.asMap().entries.every(
            (entry) => entry.value.text == transcript.segments[entry.key].text))
      return;
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      transcript: transcript.copyWith(segments: rebuilt),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  void selectCaptionTrack(String track, {String? language}) {
    final transcript = state.transcript;
    if (transcript == null) return;
    final selected = track == 'translation'
        ? transcript.translationTracks.cast<CaptionTrack?>().firstWhere(
              (item) =>
                  item?.language.toLowerCase() ==
                  (language ??
                          transcript.activeTranslationLanguage ??
                          transcript.language)
                      .toLowerCase(),
              orElse: () => null,
            )
        : transcript.sourceTrack;
    if (selected == null) return;
    if (track == transcript.activeTrack &&
        (track != 'translation' ||
            selected.language.toLowerCase() ==
                transcript.language.toLowerCase())) {
      return;
    }
    _recordEdit();
    _editRevision++;
    state = state.copyWith(
      transcript: transcript.copyWith(
        language: selected.language,
        segments: selected.segments,
        activeTrack: track,
        activeTranslationLanguage:
            track == 'translation' ? selected.language : null,
      ),
      hasUnsavedChanges: true,
      hasUnrenderedChanges: true,
    );
  }

  Future<bool> setCaptionScript(String targetScript) async {
    final transcript = state.transcript;
    if (transcript == null ||
        !{'roman', 'native'}.contains(targetScript) ||
        state.isTranslating ||
        state.isChangingScript) {
      return false;
    }
    final source = transcript.sourceTrack ??
        (transcript.activeTrack == 'source'
            ? CaptionTrack(
                language: transcript.language, segments: transcript.segments)
            : null);
    if (source == null) {
      state = state.copyWith(
        errorMessage:
            'The original caption text is unavailable to change its script.',
      );
      return false;
    }
    if (targetScript ==
        detectedCaptionScript(source, fallback: transcript.captionScript)) {
      return false;
    }

    final revision = _editRevision;
    state = state.copyWith(isChangingScript: true, clearError: true);
    try {
      final result = await _ref.read(apiClientProvider).post(
        '/api/projects/$projectId/captions/script',
        data: {
          'caption_data': source.toJson(),
          'target_script': targetScript,
        },
      );
      if (revision != _editRevision) {
        state = state.copyWith(
          isChangingScript: false,
          errorMessage:
              'Captions changed while the script was being updated. Please try again.',
        );
        return false;
      }
      final converted = CaptionTranscript.fromJson(
          result['caption_data'] as Map<String, dynamic>);
      final convertedSource = CaptionTrack(
        language: source.language,
        segments: converted.segments,
      );
      _recordEdit();
      _editRevision++;
      state = state.copyWith(
        transcript: transcript.copyWith(
          sourceTrack: convertedSource,
          segments:
              transcript.activeTrack == 'source' ? converted.segments : null,
          captionScript: targetScript,
        ),
        isChangingScript: false,
        hasUnsavedChanges: true,
        hasUnrenderedChanges: true,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isChangingScript: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isChangingScript: false,
        errorMessage:
            'Could not change the caption text script. Please try again.',
      );
      return false;
    }
  }

  Future<bool> translateTo(String targetLanguage) async {
    final transcript = state.transcript;
    final target = targetLanguage.trim();
    if (transcript == null ||
        target.length < 2 ||
        state.isTranslating ||
        state.isChangingScript) return false;
    final source = transcript.sourceTrack ??
        CaptionTrack(
            language: transcript.language, segments: transcript.segments);
    final revision = _editRevision;
    state = state.copyWith(isTranslating: true, clearError: true);
    try {
      final result = await _ref.read(apiClientProvider).post(
        '/api/projects/$projectId/captions/translate',
        data: {
          'caption_data': source.toJson(),
          'target_language': target,
        },
      );
      if (revision != _editRevision) {
        state = state.copyWith(
          isTranslating: false,
          errorMessage:
              'Captions changed while Gemini was working. Please try again.',
        );
        return false;
      }
      final translated = CaptionTranscript.fromJson(
          result['caption_data'] as Map<String, dynamic>);
      final translationTrack = CaptionTrack(
        language: translated.language,
        segments: translated.segments,
      );
      _recordEdit();
      _editRevision++;
      state = state.copyWith(
        transcript: CaptionTranscript(
          language: translationTrack.language,
          segments: translationTrack.segments,
          sourceTrack: source,
          translationTracks: [
            ...transcript.translationTracks.where((track) =>
                track.language.toLowerCase() !=
                translationTrack.language.toLowerCase()),
            translationTrack,
          ],
          activeTrack: 'translation',
          activeTranslationLanguage: translationTrack.language,
          captionScript: transcript.captionScript,
        ),
        isTranslating: false,
        hasUnsavedChanges: true,
        hasUnrenderedChanges: true,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isTranslating: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isTranslating: false,
        errorMessage:
            'Gemini could not change the caption language. Please try again.',
      );
      return false;
    }
  }

  Future<bool> save() {
    final inFlight = _saveFuture;
    if (inFlight != null) return inFlight;
    final future = _saveCaptionChanges();
    _saveFuture = future;
    return future.whenComplete(() {
      if (identical(_saveFuture, future)) _saveFuture = null;
    });
  }

  Future<bool> _saveCaptionChanges() async {
    final transcript = state.transcript;
    if (transcript == null) return false;
    final revision = _editRevision;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final result = await _ref
          .read(apiClientProvider)
          .put('/api/projects/$projectId/captions', data: {
        'style_preset': state.stylePreset,
        'caption_data': transcript.toJson(),
        'style_overrides': state.styleOverrides.toJson(),
        'aspect_ratio': state.videoFormat,
      });
      if (revision == _editRevision) {
        _savedFingerprint = result['render_fingerprint'] as String?;
      }
      state = state.copyWith(
          isSaving: false, hasUnsavedChanges: revision != _editRevision);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isSaving: false, errorMessage: e.message);
      return false;
    }
  }

  /// Saves any pending edits, then re-renders the final video from the
  /// saved caption data -- never re-invokes Gemini (section 56), so this
  /// is fast and free of extra AI cost. Returns the active or new job id so
  /// callers can resume waiting if a render is already running.
  Future<String?> saveAndRerender({
    int outputResolution = 0,
    int outputFps = 0,
  }) async {
    if (state.isRendering) {
      if (_activeRenderResolution == outputResolution &&
          _activeRenderFps == outputFps) {
        return state.lastRenderJobId;
      }
      state = state.copyWith(
        errorMessage: 'A render with different settings is already running.',
      );
      return null;
    }
    if (state.isSaving || state.hasUnsavedChanges) {
      final saved = await save();
      if (!saved) return null;
    }
    if (state.hasUnsavedChanges) {
      final saved = await save();
      if (!saved || state.hasUnsavedChanges) return null;
    }
    final revision = _editRevision;
    _renderRevision = revision;
    _activeRenderResolution = outputResolution;
    _activeRenderFps = outputFps;
    state = state.copyWith(isRendering: true, clearError: true);
    try {
      final quality = _ref.read(settingsProvider).defaultExportQuality;
      final json = await _ref
          .read(apiClientProvider)
          .post('/api/projects/$projectId/render', data: {
        'quality': quality,
        'aspect_ratio': state.videoFormat,
        'output_resolution': outputResolution,
        'output_fps': outputFps,
      });
      final jobId = json['job_id'] as String;
      state = state.copyWith(
        isRendering: true,
        hasUnrenderedChanges: true,
        lastRenderJobId: jobId,
      );
      return jobId;
    } on ApiException catch (e) {
      _activeRenderResolution = null;
      _activeRenderFps = null;
      state = state.copyWith(isRendering: false, errorMessage: e.message);
      return null;
    }
  }

  /// Enqueueing is not completion. A failed/cancelled job never makes an older
  /// export downloadable, and edits made during a job stay dirty.
  Future<void> finishRender(String jobId, {required bool completed}) async {
    if (state.lastRenderJobId != jobId) return;
    _activeRenderResolution = null;
    _activeRenderFps = null;
    state = state.copyWith(
      isRendering: false,
      hasUnrenderedChanges: !completed || _renderRevision != _editRevision,
    );
  }

  Future<String?> matchingExportId() async {
    if (state.hasUnsavedChanges ||
        state.hasUnrenderedChanges ||
        state.isRendering) return null;
    final revision = _editRevision;
    final json = await _ref
        .read(apiClientProvider)
        .get('/api/projects/$projectId/captions');
    if (revision != _editRevision) return null;
    if (json['render_fingerprint'] != _savedFingerprint) return null;
    return json['matching_export_id'] as String?;
  }
}

class _CaptionEditSnapshot {
  const _CaptionEditSnapshot({
    required this.transcript,
    required this.preset,
    required this.overrides,
    required this.format,
  });

  final CaptionTranscript? transcript;
  final String preset;
  final StyleOverrides overrides;
  final String format;
}

final captionEditorProvider = StateNotifierProvider.family<
    CaptionEditorNotifier, CaptionEditorState, String>(
  (ref, projectId) => CaptionEditorNotifier(ref, projectId),
);
