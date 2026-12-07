/// カードを端末の中だけに保存する（アカウントも通信も無い）。
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'card.dart';

class CardStore {
  CardStore(this._prefs);

  static const key = 'stamp_card_v1';
  final SharedPreferencesWithCache _prefs;

  static Future<CardStore> open() async => CardStore(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {key}),
    ),
  );

  /// 保存したカード。無い・壊れているときは新しいカード
  StampCard load() =>
      StampCard.tryParse(_prefs.getString(key)) ?? const StampCard();

  Future<void> save(StampCard card) =>
      _prefs.setString(key, jsonEncode(card.toJson()));

  Future<void> clear() => _prefs.remove(key);
}
