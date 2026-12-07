import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:stamp_card/src/card.dart';

void main() {
  const rules = CardRules(goal: 10, maxPerDay: 3, couponDays: 90);
  final day1 = DateTime(2026, 12, 7, 10);

  test('押すと数が増え、履歴に残る', () {
    final r = const StampCard().addStamps(2, rules, day1);
    expect(r.refused, isNull);
    expect(r.card.stamps, 2);
    expect(r.card.history.single.count, 2);
    expect(r.card.remainingToday(rules, day1), 1);
  });

  test('1日の上限をこえて押せない（日が変われば押せる）', () {
    var c = const StampCard().addStamps(3, rules, day1).card;
    final r = c.addStamps(1, rules, day1.add(const Duration(hours: 5)));
    expect(r.refused, contains('今日はもう3個'));
    expect(r.card.stamps, 3);
    expect(c.addStamps(2, rules, day1).refused, isNotNull);
    c = c.addStamps(3, rules, DateTime(2026, 12, 8, 9)).card;
    expect(c.stamps, 6);
    expect(c.addStamps(0, rules, DateTime(2026, 12, 9)).refused, isNotNull);
  });

  test('いっぱいになるとクーポンになり、あまりは次のカードへ', () {
    var c = const StampCard();
    for (var d = 0; d < 3; d++) {
      c = c.addStamps(3, rules, day1.add(Duration(days: d))).card;
    }
    expect(c.stamps, 9);
    final r = c.addStamps(3, rules, DateTime(2026, 12, 10, 15));
    expect(r.newCoupons.length, 1);
    expect(r.card.stamps, 2);
    expect(r.card.coupons.single.id, 'C001');
    // 期限は、もらった日から90日目の終わりまで
    expect(r.card.coupons.single.expiresAt, DateTime(2027, 3, 11));
    expect(r.card.history.last.kind, EventKind.couponEarned);
  });

  test('クーポンは1回だけ使える・期限を過ぎると使えない', () {
    var c = const StampCard();
    for (var d = 0; d < 4; d++) {
      c = c.addStamps(3, rules, day1.add(Duration(days: d))).card;
    }
    final id = c.coupons.single.id;
    final used = c.useCoupon(id, DateTime(2026, 12, 20));
    expect(used, isNotNull);
    expect(used!.usableCoupons(DateTime(2026, 12, 20)), isEmpty);
    expect(used.useCoupon(id, DateTime(2026, 12, 21)), isNull);
    expect(
      c.useCoupon(id, DateTime(2027, 3, 10, 23, 59)),
      isNotNull,
    ); // 期限の日の終わりまで
    expect(c.useCoupon(id, DateTime(2027, 3, 11)), isNull);
    expect(c.coupons.single.isExpired(DateTime(2027, 3, 11)), isTrue);
    expect(c.useCoupon('C999', day1), isNull);
  });

  test('保存の形に直して、戻せる。壊れた保存は読まない', () {
    var c = const StampCard();
    for (var d = 0; d < 4; d++) {
      c = c.addStamps(3, rules, day1.add(Duration(days: d))).card;
    }
    c = c.useCoupon('C001', DateTime(2026, 12, 12))!;
    final back = StampCard.tryParse(jsonEncodeForTest(c))!;
    expect(back.stamps, c.stamps);
    expect(back.nextCouponNo, 2);
    expect(back.coupons.single.usedAt, DateTime(2026, 12, 12));
    expect(back.history.length, c.history.length);
    expect(StampCard.tryParse('{こわれた'), isNull);
    expect(StampCard.tryParse('{"version":2}'), isNull);
    expect(StampCard.tryParse(null), isNull);
  });

  test('お店の人の番号：合う・ちがう・続けてまちがえると待つ', () {
    final pin = StaffPin.fromPin('1234');
    final t = DateTime(2026, 12, 7, 10);
    expect(pin.check('1234', t), isTrue);
    for (var i = 0; i < 4; i++) {
      expect(pin.check('0000', t), isFalse);
    }
    expect(pin.lockedFor(t), isNull);
    expect(pin.check('0000', t), isFalse); // 5回目で待ちになる
    expect(pin.lockedFor(t), const Duration(seconds: 30));
    expect(
      pin.check('1234', t.add(const Duration(seconds: 10))),
      isFalse,
    ); // 待ちのあいだは正しくても受け付けない
    expect(pin.check('1234', t.add(const Duration(seconds: 31))), isTrue);
    expect(pin.saltedHash, isNot(contains('1234')));
  });
}

String jsonEncodeForTest(StampCard c) => jsonEncode(c.toJson());
