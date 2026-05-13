import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/models/media_info.dart';

/// Ligne de pills indiquant les plateformes supportées.
/// YouTube = coloré et actif. Les autres = grisés + badge "bientôt".
/// La pill correspondant à l'URL collée s'anime (scale + glow).
class PlatformPillsRow extends StatelessWidget {
  const PlatformPillsRow({super.key, this.activePlatform});

  final Platform? activePlatform;

  static const _platforms = [
    _PlatformConfig(
      platform: Platform.youtube,
      label: 'YouTube',
      icon: Icons.play_circle_outline,
      color: Color(0xFFFF4444),
      supported: true,
    ),
    _PlatformConfig(
      platform: Platform.tiktok,
      label: 'TikTok',
      icon: Icons.music_note_outlined,
      color: Color(0xFF69C9D0),
      supported: false,
    ),
    _PlatformConfig(
      platform: Platform.instagram,
      label: 'Instagram',
      icon: Icons.photo_camera_outlined,
      color: Color(0xFFE1306C),
      supported: false,
    ),
    _PlatformConfig(
      platform: Platform.twitter,
      label: 'Twitter/X',
      icon: Icons.close,
      color: Color(0xFF1DA1F2),
      supported: false,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Wrap(
        children: _platforms.map((p) {
          final isDetected = activePlatform == p.platform;
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: _PlatformPill(
              config: p,
              isDetected: isDetected,
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PlatformPill extends StatelessWidget {
  const _PlatformPill({
    required this.config,
    required this.isDetected,
  });

  final _PlatformConfig config;
  final bool isDetected;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: isDetected ? 1.08 : 1.0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: config.supported || isDetected
              ? config.color.withValues(alpha: 0.12)
              : AppColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          boxShadow: isDetected
              ? [
                  BoxShadow(
                    color: config.color.withValues(alpha: 0.3),
                    blurRadius: 12,
                    spreadRadius: 1,
                  ),
                ]
              : null,
          border: isDetected
              ? Border.all(color: config.color.withValues(alpha: 0.5), width: 1)
              : null,
        ),
        child: Opacity(
          opacity: config.supported || isDetected ? 1.0 : 0.5,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                config.icon,
                size: 16,
                color: config.supported || isDetected
                    ? config.color
                    : AppColors.onSurface.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 6),
              Text(
                config.label,
                style: AppTextStyles.labelMedium.copyWith(
                  color: config.supported || isDetected
                      ? config.color
                      : AppColors.onSurface.withValues(alpha: 0.5),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              if (!config.supported) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.onSurface.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'bientôt',
                    style: AppTextStyles.metaLabel.copyWith(
                      fontSize: 9,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatformConfig {
  const _PlatformConfig({
    required this.platform,
    required this.label,
    required this.icon,
    required this.color,
    required this.supported,
  });
  final Platform platform;
  final String label;
  final IconData icon;
  final Color color;
  final bool supported;
}
