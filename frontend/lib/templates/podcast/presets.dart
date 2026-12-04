import 'package:flutter/material.dart';

import '../caption_preset_info.dart';

const List<CaptionPresetInfo> podcastCaptionPresets = [
  CaptionPresetInfo(
      category: 'podcast',
      id: 'podcast_interview',
      label: 'Podcast Interview',
      description: 'Quiet interview captions with an optional speaker tag.',
      primaryPreview: Color(0xFFF7F5F0),
      highlightPreview: Color(0xFFE7C98C),
      emphasisPreview: Color(0xFFFFE5B8),
      backgroundPreview: Color(0xD9222529),
      bold: false,
      motion: 'none'),
];
