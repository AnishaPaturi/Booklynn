import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'quality_config.dart';

class RenderPreference {
  static const _key = 'renderer.quality';
  static final selected = ValueNotifier<RenderQualityTier?>(null);

  static Future<void> load() async {
    final store = await SharedPreferences.getInstance();
    final saved = store.getString(_key);
    selected.value = RenderQualityTier.values
        .where((tier) => tier.name == saved)
        .firstOrNull;
  }

  static Future<bool> save(RenderQualityTier? tier) async {
    final store = await SharedPreferences.getInstance();
    final saved = tier == null
        ? await store.remove(_key)
        : await store.setString(_key, tier.name);
    if (saved) selected.value = tier;
    return saved;
  }
}
