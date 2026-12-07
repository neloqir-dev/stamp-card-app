import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/shop.dart';
import 'src/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await CardStore.open();
  var tab = 0;
  if (kIsWeb) {
    // Web は GitHub Pages のデモ。?sample=1 で見本のカード、?tab=1 でクーポン、?tab=2 で履歴から始める（画面の画像を撮るため）
    final q = Uri.base.queryParameters;
    if (q['sample'] == '1' && store.load().history.isEmpty) {
      await store.save(sampleCard(sampleShop.rules, DateTime.now()));
    }
    tab = int.tryParse(q['tab'] ?? '') ?? 0;
  }
  runApp(
    StampCardApp(
      store: store,
      shop: sampleShop,
      showDemoNote: kIsWeb,
      initialTab: tab,
    ),
  );
}
