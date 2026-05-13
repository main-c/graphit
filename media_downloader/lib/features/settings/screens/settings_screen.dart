import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Écran paramètres.
/// TODO: brancher sur un SettingsProvider (SharedPreferences).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Paramètres', style: AppTextStyles.headlineLarge),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _SettingsSection(
            title: 'Téléchargements',
            children: [
              _SettingsTile(
                  icon: Icons.high_quality_outlined,
                  label: 'Qualité par défaut',
                  trailing: const Text('Meilleure qualité')),
              _SettingsTile(
                  icon: Icons.audio_file_outlined,
                  label: 'Format audio par défaut',
                  trailing: const Text('MP3')),
              _SettingsTile(
                  icon: Icons.folder_outlined,
                  label: 'Répertoire de téléchargement',
                  trailing: const Icon(Icons.edit_outlined, size: 18)),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsSection(
            title: 'Réseau',
            children: [
              _SettingsTile(
                  icon: Icons.download_for_offline_outlined,
                  label: 'Téléchargements simultanés',
                  trailing: const Text('3')),
              _SettingsTile(
                  icon: Icons.vpn_key_outlined,
                  label: 'Proxy',
                  trailing: const Text('Désactivé')),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsSection(
            title: 'Stockage',
            children: [
              _SettingsTile(
                  icon: Icons.auto_delete_outlined,
                  label: 'Nettoyage automatique',
                  trailing: const Text('Après 24h')),
              _SettingsTile(
                  icon: Icons.cleaning_services_outlined,
                  label: 'Nettoyer maintenant',
                  trailing: const Icon(Icons.chevron_right)),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsSection(
            title: 'À propos',
            children: [
              _SettingsTile(
                  icon: Icons.info_outline,
                  label: 'Version',
                  trailing: const Text('1.0.0')),
              _SettingsTile(
                icon: Icons.grid_view_outlined,
                label: 'Plateformes supportées',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PhaseBadge(label: 'YouTube', phase: '1'),
                    const SizedBox(width: 6),
                    _PhaseBadge(
                        label: 'TikTok / IG', phase: '2', muted: true),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection(
      {required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title.toUpperCase(),
            style: AppTextStyles.metaLabel.copyWith(
              color: AppColors.onSurface.withValues(alpha: 0.4),
              fontSize: 11,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: children
                .map((child) => Column(children: [
                      child,
                      if (child != children.last)
                        const SizedBox(height: 0),
                    ]))
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile(
      {required this.icon, required this.label, required this.trailing});
  final IconData icon;
  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 14),
          Expanded(
              child: Text(label, style: AppTextStyles.bodyMedium)),
          DefaultTextStyle(
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.onSurface.withValues(alpha: 0.5),
            ),
            child: trailing,
          ),
        ],
      ),
    );
  }
}

class _PhaseBadge extends StatelessWidget {
  const _PhaseBadge(
      {required this.label, required this.phase, this.muted = false});
  final String label;
  final String phase;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: muted
            ? AppColors.surfaceContainerHigh
            : AppColors.primaryContainer.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label · Phase $phase',
        style: AppTextStyles.metaLabel.copyWith(
          color: muted
              ? AppColors.onSurface.withValues(alpha: 0.35)
              : AppColors.primary,
          fontSize: 9,
        ),
      ),
    );
  }
}
