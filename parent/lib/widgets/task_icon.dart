import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';

/// The icon keys the parent app offers, matching the kid app's Material
/// glyphs. Unknown keys fall back to the star.
class TaskIcons {
  static const choices = <String, IconData>{
    'star': Icons.star_rounded,
    'brush': Icons.brush_rounded,
    'book': Icons.menu_book_rounded,
    'music': Icons.music_note_rounded,
    'sport': Icons.sports_soccer_rounded,
    'tidy': Icons.cleaning_services_rounded,
    'teeth': Icons.water_drop_rounded,
    'bed': Icons.bed_rounded,
    'food': Icons.restaurant_rounded,
    'pet': Icons.pets_rounded,
  };

  /// Kid-app keys are accepted too, so their tasks show a matching glyph.
  static const _aliases = <String, IconData>{
    'gift': Icons.card_giftcard_rounded,
    'hygiene': Icons.water_drop_rounded,
    'homework': Icons.menu_book_rounded,
    'read': Icons.auto_stories_rounded,
    'toys': Icons.toys_rounded,
    'walk': Icons.directions_run_rounded,
    'help': Icons.cleaning_services_rounded,
    'night': Icons.nights_stay_rounded,
    'cook': Icons.soup_kitchen_rounded,
  };

  static IconData of(String? key) =>
      choices[key] ?? _aliases[key] ?? Icons.star_rounded;

  /// A key that can be saved and shown in the picker.
  static String canonical(String? key) => choices.containsKey(key)
      ? key!
      : _aliases.keys.firstWhere(
          (alias) => _aliases[alias] == of(key),
          orElse: () => 'star',
        );
}

class TaskGlyph extends StatelessWidget {
  const TaskGlyph(this.icon, {super.key, this.size = 26});

  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 16,
      height: size + 16,
      decoration: const BoxDecoration(
        color: AxoColors.blush,
        shape: BoxShape.circle,
      ),
      child: Icon(TaskIcons.of(icon), size: size, color: AxoColors.ink),
    );
  }
}

/// A small avatar for a child device.
class PlatformGlyph extends StatelessWidget {
  const PlatformGlyph(this.device, {super.key, this.size = 26});

  final ChildDevice device;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = switch (device.platform) {
      'android' => Icons.phone_android_rounded,
      'ios' => Icons.phone_iphone_rounded,
      'web' => Icons.language_rounded,
      _ => Icons.devices_other_rounded,
    };
    return Container(
      width: size + 22,
      height: size + 22,
      decoration: BoxDecoration(
        color: AxoColors.pink,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Icon(icon, size: size, color: AxoColors.ink),
    );
  }
}
