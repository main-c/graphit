import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'shared/providers/share_intent_provider.dart';

class GrapHitApp extends ConsumerStatefulWidget {
  const GrapHitApp({super.key});

  @override
  ConsumerState<GrapHitApp> createState() => _GrapHitAppState();
}

class _GrapHitAppState extends ConsumerState<GrapHitApp> {
  StreamSubscription<List<SharedMediaFile>>? _intentSub;

  @override
  void initState() {
    super.initState();

    // Warm start : l'app est déjà ouverte, quelqu'un partage un lien
    _intentSub =
        ReceiveSharingIntent.instance.getMediaStream().listen((files) {
      final url = _extractUrl(files);
      if (url != null) {
        ref.read(sharedUrlProvider.notifier).state = url;
      }
    });

    // Cold start : l'app s'est ouverte via un partage
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      final url = _extractUrl(files);
      if (url != null) {
        ref.read(sharedUrlProvider.notifier).state = url;
        ReceiveSharingIntent.instance.reset();
      }
    });
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  /// Extrait la première URL http(s) partagée (texte ou URL explicite).
  String? _extractUrl(List<SharedMediaFile> files) {
    for (final f in files) {
      final text = f.path;
      if (text.startsWith('http://') || text.startsWith('https://')) {
        return text;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Grap hit',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: appRouter,
    );
  }
}
