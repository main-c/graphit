import 'package:flutter_riverpod/flutter_riverpod.dart';

/// URL partagée depuis une autre app (YouTube, TikTok…).
/// Consommée une seule fois par HomeScreen puis remise à null.
final sharedUrlProvider = StateProvider<String?>((ref) => null);
