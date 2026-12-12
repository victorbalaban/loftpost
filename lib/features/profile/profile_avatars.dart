import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Preset pigeon/bird avatar badge options for Loftpost profiles.
class PigeonAvatarPreset {
  const PigeonAvatarPreset({
    required this.id,
    required this.label,
    required this.emoji,
    required this.accentColor,
    required this.backgroundColor,
  });

  final String id;
  final String label;
  final String emoji;
  final Color accentColor;
  final Color backgroundColor;
}

const List<PigeonAvatarPreset> kPigeonAvatarPresets = [
  PigeonAvatarPreset(
    id: 'pigeon_amber',
    label: 'Amber Courier',
    emoji: '🕊️',
    accentColor: AppColors.avatarAmberAccent,
    backgroundColor: AppColors.avatarAmberBg,
  ),
  PigeonAvatarPreset(
    id: 'pigeon_teal',
    label: 'Teal Swift',
    emoji: '🐦',
    accentColor: AppColors.avatarTealAccent,
    backgroundColor: AppColors.avatarTealBg,
  ),
  PigeonAvatarPreset(
    id: 'pigeon_owl',
    label: 'Night Owl',
    emoji: '🦉',
    accentColor: AppColors.avatarVioletAccent,
    backgroundColor: AppColors.avatarVioletBg,
  ),
  PigeonAvatarPreset(
    id: 'pigeon_eagle',
    label: 'Skyline Hawk',
    emoji: '🦅',
    accentColor: AppColors.avatarBlueAccent,
    backgroundColor: AppColors.avatarBlueBg,
  ),
  PigeonAvatarPreset(
    id: 'pigeon_parrot',
    label: 'Tropical Post',
    emoji: '🦜',
    accentColor: AppColors.avatarEmeraldAccent,
    backgroundColor: AppColors.avatarEmeraldBg,
  ),
  PigeonAvatarPreset(
    id: 'pigeon_swan',
    label: 'Cloud Swan',
    emoji: '🦢',
    accentColor: AppColors.avatarPinkAccent,
    backgroundColor: AppColors.avatarPinkBg,
  ),
  PigeonAvatarPreset(
    id: 'pigeon_phoenix',
    label: 'Sunburst',
    emoji: '🐦‍🔥',
    accentColor: AppColors.avatarRoseAccent,
    backgroundColor: AppColors.avatarRoseBg,
  ),
  PigeonAvatarPreset(
    id: 'pigeon_duck',
    label: 'Harbor Gull',
    emoji: '🦆',
    accentColor: AppColors.avatarSkyAccent,
    backgroundColor: AppColors.avatarSkyBg,
  ),
];

PigeonAvatarPreset resolvePigeonAvatar(String? avatarId) {
  if (avatarId == null || avatarId.isEmpty) {
    return kPigeonAvatarPresets.first;
  }
  for (final preset in kPigeonAvatarPresets) {
    if (preset.id == avatarId) return preset;
  }
  return kPigeonAvatarPresets.first;
}

/// Circular avatar badge rendering a user's chosen [PigeonAvatarPreset].
class PigeonAvatarBadge extends StatelessWidget {
  const PigeonAvatarBadge({
    super.key,
    required this.avatarId,
    this.radius = 24,
    this.showBorder = true,
  });

  final String? avatarId;
  final double radius;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final preset = resolvePigeonAvatar(avatarId);
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: preset.backgroundColor,
        border: showBorder
            ? Border.all(
                color: preset.accentColor.withValues(alpha: 0.75),
                width: radius >= 36 ? 2.5 : 1.5,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        preset.emoji,
        style: AppTypography.avatarEmoji(radius),
      ),
    );
  }
}
