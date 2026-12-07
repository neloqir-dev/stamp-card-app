import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:stamp_card/src/app.dart';
import 'package:stamp_card/src/card.dart';
import 'package:stamp_card/src/shop.dart';
import 'package:stamp_card/src/store.dart';

void main() {
  late DateTime now;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    now = DateTime(2026, 12, 7, 10);
  });

  Future<CardStore> pump(WidgetTester tester) async {
    final store = await CardStore.open();
    await tester.pumpWidget(
      StampCardApp(store: store, shop: sampleShop, clock: () => now),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> enterPin(WidgetTester tester, String pin) async {
    for (final d in pin.split('')) {
      await tester.tap(find.widgetWithText(OutlinedButton, d));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('お店の人が番号を入れると、スタンプが押されて保存される', (tester) async {
    final store = await pump(tester);
    expect(find.textContaining('0 / 10'), findsOneWidget);
    await tester.tap(find.text('スタンプを押してもらう'));
    await tester.pumpAndSettle();
    expect(find.text('ここからは、お店の人が操作します'), findsOneWidget);
    await tester.tap(find.text('2個'));
    await enterPin(tester, '1234');
    expect(find.textContaining('2 / 10'), findsOneWidget);
    expect(find.text('2個 押しました'), findsOneWidget);
    expect(store.load().stamps, 2);
  });

  testWidgets('番号がちがうと押されない', (tester) async {
    final store = await pump(tester);
    await tester.tap(find.text('スタンプを押してもらう'));
    await tester.pumpAndSettle();
    await enterPin(tester, '9999');
    expect(find.text('番号がちがいます'), findsOneWidget);
    expect(store.load().stamps, 0);
  });

  testWidgets('いっぱいになるとクーポンが届き、使うと使用済みになる', (tester) async {
    var card = const StampCard();
    for (var d = 0; d < 3; d++) {
      card = card
          .addStamps(3, sampleShop.rules, DateTime(2026, 12, 1 + d))
          .card;
    }
    final pre = await CardStore.open();
    await pre.save(card);
    final store = await pump(tester);
    expect(find.textContaining('9 / 10'), findsOneWidget);
    await tester.tap(find.text('スタンプを押してもらう'));
    await tester.pumpAndSettle();
    await enterPin(tester, '1234');
    expect(find.text('カードがいっぱいになりました'), findsOneWidget);
    await tester.tap(find.text('クーポンを見る'));
    await tester.pumpAndSettle();
    expect(find.text('お好きなドリンク1杯無料'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '使う'));
    await tester.pumpAndSettle();
    await enterPin(tester, '1234');
    expect(find.textContaining('使用済み'), findsOneWidget);
    expect(store.load().coupons.single.usedAt, isNotNull);
  });

  testWidgets('今日の上限まで押したら、番号の画面を出さずに知らせる', (tester) async {
    final pre = await CardStore.open();
    await pre.save(const StampCard().addStamps(3, sampleShop.rules, now).card);
    await pump(tester);
    await tester.tap(find.text('スタンプを押してもらう'));
    await tester.pumpAndSettle();
    expect(find.text('ここからは、お店の人が操作します'), findsNothing);
    expect(find.textContaining('今日はもう3個'), findsOneWidget);
  });

  testWidgets('履歴とアプリの説明', (tester) async {
    final pre = await CardStore.open();
    await pre.save(const StampCard().addStamps(1, sampleShop.rules, now).card);
    await pump(tester);
    await tester.tap(find.text('履歴'));
    await tester.pumpAndSettle();
    expect(find.text('スタンプ 1個'), findsOneWidget);
    await tester.tap(find.byTooltip('このアプリについて'));
    await tester.pumpAndSettle();
    expect(find.textContaining('どこにも送りません'), findsOneWidget);
  });

  testWidgets('デモの「見本のスタンプ」は、デモのときだけ出る', (tester) async {
    // 縦長のスマートフォンの大きさにして、ボタンが画面の中に入るようにする（「出ない」を確かめるため）
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pump(tester);
    expect(find.text('8:00〜18:00（火曜定休）'), findsOneWidget);
    expect(find.textContaining('デモ：'), findsNothing);
    final store = await CardStore.open();
    await tester.pumpWidget(
      StampCardApp(
        store: store,
        shop: sampleShop,
        clock: () => now,
        showDemoNote: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('デモ：'), 200);
    await tester.tap(find.textContaining('デモ：'));
    await tester.pumpAndSettle();
    final c = store.load();
    expect(c.history, isNotEmpty);
    expect(c.coupons.length, 2);
    expect(c.usableCoupons(now).length, 1);
  });
}
