/// スタンプカードの決まり（画面にも保存にも頼らない部分）。
/// 時刻は外から渡す（テストで日付を自由に決められるように）。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// お店ごとに変える決まり。
class CardRules {
  const CardRules({
    this.goal = 10,
    this.maxPerDay = 3,
    this.couponDays = 90,
    this.reward = 'お好きなドリンク1杯無料',
  });

  /// 何個でいっぱいになるか
  final int goal;

  /// 1日に押せる数の上限（まとめ押しや押しまちがいを防ぐ）
  final int maxPerDay;

  /// クーポンの有効期限（日数）
  final int couponDays;

  /// いっぱいになったときにもらえるもの
  final String reward;
}

enum EventKind { stamp, couponEarned, couponUsed }

class CardEvent {
  const CardEvent(this.kind, this.at, {this.count = 1, this.couponId});

  final EventKind kind;
  final DateTime at;
  final int count;
  final String? couponId;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'at': at.toIso8601String(),
    'count': count,
    'couponId': couponId,
  };

  static CardEvent fromJson(Map<String, Object?> j) => CardEvent(
    EventKind.values.byName(j['kind']! as String),
    DateTime.parse(j['at']! as String),
    count: (j['count'] as int?) ?? 1,
    couponId: j['couponId'] as String?,
  );
}

class Coupon {
  const Coupon({
    required this.id,
    required this.reward,
    required this.earnedAt,
    required this.expiresAt,
    this.usedAt,
  });

  final String id;
  final String reward;
  final DateTime earnedAt;
  final DateTime expiresAt;
  final DateTime? usedAt;

  bool isUsable(DateTime now) => usedAt == null && now.isBefore(expiresAt);
  bool isExpired(DateTime now) => usedAt == null && !now.isBefore(expiresAt);

  Coupon used(DateTime at) => Coupon(
    id: id,
    reward: reward,
    earnedAt: earnedAt,
    expiresAt: expiresAt,
    usedAt: at,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'reward': reward,
    'earnedAt': earnedAt.toIso8601String(),
    'expiresAt': expiresAt.toIso8601String(),
    'usedAt': usedAt?.toIso8601String(),
  };

  static Coupon fromJson(Map<String, Object?> j) => Coupon(
    id: j['id']! as String,
    reward: j['reward']! as String,
    earnedAt: DateTime.parse(j['earnedAt']! as String),
    expiresAt: DateTime.parse(j['expiresAt']! as String),
    usedAt: j['usedAt'] == null ? null : DateTime.parse(j['usedAt']! as String),
  );
}

/// スタンプを押した結果
class StampResult {
  const StampResult(
    this.card, {
    required this.added,
    required this.newCoupons,
    this.refused,
  });

  final StampCard card;
  final int added;
  final List<Coupon> newCoupons;

  /// 押さなかった理由（押せたときは null）
  final String? refused;
}

/// 日付だけ（時刻を捨てる）
DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

class StampCard {
  const StampCard({
    this.stamps = 0,
    this.coupons = const [],
    this.history = const [],
    this.nextCouponNo = 1,
  });

  /// いまのカードのスタンプの数（0〜goal-1）
  final int stamps;
  final List<Coupon> coupons;
  final List<CardEvent> history;
  final int nextCouponNo;

  int stampsOn(DateTime day) => history
      .where((e) => e.kind == EventKind.stamp && _day(e.at) == _day(day))
      .fold(0, (sum, e) => sum + e.count);

  /// 今日あと何個押せるか
  int remainingToday(CardRules rules, DateTime now) =>
      (rules.maxPerDay - stampsOn(now)).clamp(0, rules.maxPerDay);

  List<Coupon> usableCoupons(DateTime now) =>
      coupons.where((c) => c.isUsable(now)).toList();

  /// スタンプを count 個押す。いっぱいになったらクーポンにして、あまりは次のカードへ。
  StampResult addStamps(int count, CardRules rules, DateTime now) {
    if (count < 1) {
      return StampResult(
        this,
        added: 0,
        newCoupons: const [],
        refused: '1個以上を選んでください',
      );
    }
    final left = remainingToday(rules, now);
    if (left == 0) {
      return StampResult(
        this,
        added: 0,
        newCoupons: const [],
        refused: '今日はもう${rules.maxPerDay}個押しました。また来てください',
      );
    }
    if (count > left) {
      return StampResult(
        this,
        added: 0,
        newCoupons: const [],
        refused: '今日押せるのは、あと$left個です',
      );
    }
    var total = stamps + count;
    var no = nextCouponNo;
    final events = [...history, CardEvent(EventKind.stamp, now, count: count)];
    final earned = <Coupon>[];
    while (total >= rules.goal) {
      total -= rules.goal;
      final c = Coupon(
        id: 'C${no.toString().padLeft(3, '0')}',
        reward: rules.reward,
        earnedAt: now,
        expiresAt: _day(now)
            .add(Duration(days: rules.couponDays + 1)), // 期限の日の終わりまで使える
      );
      no++;
      earned.add(c);
      events.add(CardEvent(EventKind.couponEarned, now, couponId: c.id));
    }
    return StampResult(
      StampCard(
        stamps: total,
        coupons: [...coupons, ...earned],
        history: events,
        nextCouponNo: no,
      ),
      added: count,
      newCoupons: earned,
    );
  }

  /// クーポンを使う。使えないときは null
  StampCard? useCoupon(String id, DateTime now) {
    final i = coupons.indexWhere((c) => c.id == id);
    if (i < 0 || !coupons[i].isUsable(now)) return null;
    final list = [...coupons]..[i] = coupons[i].used(now);
    return StampCard(
      stamps: stamps,
      coupons: list,
      history: [
        ...history,
        CardEvent(EventKind.couponUsed, now, couponId: id),
      ],
      nextCouponNo: nextCouponNo,
    );
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'stamps': stamps,
    'nextCouponNo': nextCouponNo,
    'coupons': coupons.map((c) => c.toJson()).toList(),
    'history': history.map((e) => e.toJson()).toList(),
  };

  /// 保存した文字から戻す。壊れていたら null（呼ぶ側で新しいカードにする）
  static StampCard? tryParse(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final j = jsonDecode(text) as Map<String, Object?>;
      if (j['version'] != 1) return null;
      return StampCard(
        stamps: j['stamps']! as int,
        nextCouponNo: j['nextCouponNo']! as int,
        coupons: (j['coupons']! as List)
            .map((e) => Coupon.fromJson((e as Map).cast<String, Object?>()))
            .toList(),
        history: (j['history']! as List)
            .map((e) => CardEvent.fromJson((e as Map).cast<String, Object?>()))
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// お店の人が入れる4けたの番号。
/// アプリの中に番号そのものは置かず、ハッシュだけを置く。ただし4けたなので、本気で調べれば分かる。
/// 「お客様が自分で押してしまう」のを防ぐための仕組みで、不正を防ぐ守りではない（README の「できないこと」）。
class StaffPin {
  StaffPin(
    this.saltedHash, {
    this.salt = 'mamenoki-sample',
    this.maxTries = 5,
    this.lockFor = const Duration(seconds: 30),
  });

  factory StaffPin.fromPin(String pin, {String salt = 'mamenoki-sample'}) =>
      StaffPin(hashPin(pin, salt), salt: salt);

  final String saltedHash;
  final String salt;
  final int maxTries;
  final Duration lockFor;
  int _wrong = 0;
  DateTime? _lockedUntil;

  static String hashPin(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  /// 待ちの残り（待たなくてよいときは null）
  Duration? lockedFor(DateTime now) {
    final until = _lockedUntil;
    if (until == null || !now.isBefore(until)) return null;
    return until.difference(now);
  }

  /// 番号が合えば true。続けて maxTries 回まちがえると、しばらく受け付けない
  bool check(String pin, DateTime now) {
    if (lockedFor(now) != null) return false;
    if (hashPin(pin, salt) == saltedHash) {
      _wrong = 0;
      return true;
    }
    _wrong++;
    if (_wrong >= maxTries) {
      _wrong = 0;
      _lockedUntil = now.add(lockFor);
    }
    return false;
  }
}
