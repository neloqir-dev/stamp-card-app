/// 見本の架空のお店の決まり。お店ごとに、ここを変えてビルドする。
library;

import 'card.dart';

class Shop {
  const Shop({
    required this.name,
    required this.rules,
    required this.pinHash,
    required this.pinSalt,
    required this.address,
    required this.hours,
  });

  final String name;
  final CardRules rules;

  /// お店の人の番号のハッシュ（StaffPin.hashPin で作る）。番号そのものはアプリに入れない
  final String pinHash;

  /// ハッシュを作るときに混ぜた、お店ごとの文字
  final String pinSalt;
  final String address;
  final String hours;
}

/// 見本のお店。お店の人の番号は「1234」（見本なので画面にも書いている）
final sampleShop = Shop(
  name: 'まめの木珈琲（見本）',
  rules: const CardRules(
    goal: 10,
    maxPerDay: 3,
    couponDays: 90,
    reward: 'お好きなドリンク1杯無料',
  ),
  pinHash: StaffPin.hashPin('1234', 'mamenoki-sample'),
  pinSalt: 'mamenoki-sample',
  address: '架空県見本市まめ町1-2-3（見本の住所）',
  hours: '8:00〜18:00（火曜定休）',
);
