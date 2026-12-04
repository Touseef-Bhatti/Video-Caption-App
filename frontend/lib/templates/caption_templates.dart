import 'caption_preset_info.dart';
import 'basic/presets.dart';
import 'islamic/presets.dart';
import 'podcast/presets.dart';
import 'short_reel/presets.dart';
export 'caption_preset_info.dart';
export 'basic/presets.dart';
export 'islamic/presets.dart';
export 'podcast/presets.dart';
export 'short_reel/presets.dart';

/// All caption templates in the order shown in the picker.
const kCaptionPresets = [
  ...basicCaptionPresets,
  ...podcastCaptionPresets,
  ...islamicCaptionPresets,
  ...short_reelCaptionPresets,
];

const kCaptionTemplateCategories = {
  'all': 'All templates',
  'basic': 'Basic',
  'podcast': 'Podcast',
  'islamic': 'Islamic',
  'short_reel': 'Short Reel',
};

/// Matches every picker search against the same searchable preset metadata.
bool captionPresetMatchesQuery(CaptionPresetInfo preset, String query) {
  final terms = query
      .toLowerCase()
      .trim()
      .split(RegExp(r'\s+'))
      .where((term) => term.isNotEmpty)
      .toList();
  if (terms.isEmpty ||
      terms.join(' ') == 'all' ||
      terms.join(' ') == 'all templates') {
    return true;
  }

  final searchableText = [
    preset.id.replaceAll('_', ' '),
    preset.label,
    preset.description,
    preset.motion,
    kCaptionTemplateCategories[preset.category] ?? preset.category,
  ].join(' ').toLowerCase();
  return terms.every(searchableText.contains);
}
