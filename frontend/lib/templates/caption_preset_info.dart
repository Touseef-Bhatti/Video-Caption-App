import 'package:flutter/material.dart';

/// Display metadata for a reusable caption design.
class CaptionPresetInfo {
  const CaptionPresetInfo({
    required this.id,
    required this.label,
    required this.description,
    required this.primaryPreview,
    required this.highlightPreview,
    required this.emphasisPreview,
    required this.backgroundPreview,
    required this.bold,
    required this.motion,
    this.category = 'basic',
  });

  final String id;
  final String label;
  final String description;
  final Color primaryPreview;
  final Color highlightPreview;
  final Color emphasisPreview;
  final Color backgroundPreview;
  final bool bold;
  final String motion;
  final String category;
}
