/// 画面。決まりは card.dart、保存は store.dart。
library;

import 'package:material_ui/material_ui.dart';

import 'card.dart';
import 'shop.dart';
import 'store.dart';

typedef Clock = DateTime Function();

const _bean = Color(0xFF4A2C1D);
const _cream = Color(0xFFFBF5EC);
const _ink = Color(0xFFB4462A);

class StampCardApp extends StatelessWidget {
  const StampCardApp({
    super.key,
    required this.store,
    required this.shop,
    this.clock = DateTime.now,
    this.showDemoNote = false,
    this.initialTab = 0,
  });

  final CardStore store;
  final Shop shop;
  final Clock clock;

  /// はじめに開くタブ（Web のデモの画像を撮るため）
  final int initialTab;

  /// Web のデモのときだけ「見本の番号は 1234」と出す
  final bool showDemoNote;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _bean,
      primary: _bean,
      surface: _cream,
    );
    return MaterialApp(
      title: shop.name,
      debugShowCheckedModeBanner: false,
      locale: const Locale('ja'),
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: _cream,
        useMaterial3: true,
      ),
      home: HomePage(
        store: store,
        shop: shop,
        clock: clock,
        showDemoNote: showDemoNote,
        initialTab: initialTab,
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.shop,
    required this.clock,
    required this.showDemoNote,
    this.initialTab = 0,
  });

  final CardStore store;
  final Shop shop;
  final Clock clock;
  final bool showDemoNote;
  final int initialTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late StampCard _card = widget.store.load();
  late final StaffPin _pin = StaffPin(
    widget.shop.pinHash,
    salt: widget.shop.pinSalt,
  );
  late int _tab = widget.initialTab.clamp(0, 2);
  int _justAdded = 0;

  CardRules get _rules => widget.shop.rules;

  Future<void> _update(StampCard next) async {
    setState(() => _card = next);
    await widget.store.save(next);
  }

  Future<void> _askStamp() async {
    final now = widget.clock();
    final left = _card.remainingToday(_rules, now);
    if (left == 0) {
      _toast('今日はもう${_rules.maxPerDay}個押しました。また来てください');
      return;
    }
    final count = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StaffSheet(
        pin: _pin,
        clock: widget.clock,
        maxCount: left,
        title: 'スタンプを押す',
        showDemoNote: widget.showDemoNote,
      ),
    );
    if (count == null || !mounted) return;
    final r = _card.addStamps(count, _rules, widget.clock());
    if (r.refused != null) {
      _toast(r.refused!);
      return;
    }
    _justAdded = r.added;
    await _update(r.card);
    if (r.newCoupons.isNotEmpty && mounted) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('カードがいっぱいになりました'),
          content: Text(
            '「${_rules.reward}」のクーポンをどうぞ。\n有効期限は${_date(r.newCoupons.last.expiresAt.subtract(const Duration(days: 1)))}までです。',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                setState(() => _tab = 1);
              },
              child: const Text('クーポンを見る'),
            ),
          ],
        ),
      );
    } else {
      _toast('$count個 押しました');
    }
  }

  Future<void> _askUse(Coupon c) async {
    final ok = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StaffSheet(
        pin: _pin,
        clock: widget.clock,
        maxCount: 0,
        title: 'クーポンを使う',
        showDemoNote: widget.showDemoNote,
      ),
    );
    if (ok == null || !mounted) return;
    final next = _card.useCoupon(c.id, widget.clock());
    if (next == null) {
      _toast('このクーポンは使えません（期限切れか、使用済み）');
      return;
    }
    await _update(next);
    _toast('クーポンを使いました');
  }

  void _toast(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final usable = _card.usableCoupons(now).length;
    final pages = [
      _CardTab(
        card: _card,
        rules: _rules,
        now: now,
        justAdded: _justAdded,
        onStamp: _askStamp,
        shop: widget.shop,
        onSample: widget.showDemoNote
            ? () => _update(sampleCard(_rules, now))
            : null,
      ),
      _CouponTab(card: _card, now: now, onUse: _askUse),
      _HistoryTab(card: _card),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.shop.name),
        backgroundColor: _cream,
        actions: [
          IconButton(
            tooltip: 'このアプリについて',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _AboutDialog(shop: widget.shop),
            ),
          ),
        ],
      ),
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _justAdded = 0;
        }),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.local_cafe_outlined),
            selectedIcon: Icon(Icons.local_cafe),
            label: 'カード',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: usable > 0,
              label: Text('$usable'),
              child: const Icon(Icons.confirmation_number_outlined),
            ),
            selectedIcon: const Icon(Icons.confirmation_number),
            label: 'クーポン',
          ),
          const NavigationDestination(icon: Icon(Icons.history), label: '履歴'),
        ],
      ),
    );
  }
}

String _date(DateTime t) => '${t.year}年${t.month}月${t.day}日';
String _dateTime(DateTime t) =>
    '${t.month}月${t.day}日 ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _CardTab extends StatelessWidget {
  const _CardTab({
    required this.card,
    required this.rules,
    required this.now,
    required this.justAdded,
    required this.onStamp,
    required this.shop,
    this.onSample,
  });

  final StampCard card;
  final CardRules rules;
  final DateTime now;
  final int justAdded;
  final VoidCallback onStamp;
  final Shop shop;

  /// Web のデモで、見本のスタンプを入れる（null なら出さない）
  final VoidCallback? onSample;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final left = card.remainingToday(rules, now);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE4D6C3)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'スタンプカード',
                style: t.labelLarge?.copyWith(color: _bean, letterSpacing: 2),
              ),
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${card.stamps} / ${rules.goal}',
                      style: t.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: _bean,
                      ),
                    ),
                    Text(
                      'あと${rules.goal - card.stamps}個で「${rules.reward}」',
                      style: t.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _StampGrid(
                stamps: card.stamps,
                goal: rules.goal,
                justAdded: justAdded,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: onStamp,
          icon: const Icon(Icons.approval),
          label: const Text('スタンプを押してもらう'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            textStyle: t.titleMedium,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'お会計のときに、お店の人に画面を見せてください。お店の人が番号を入れて押します。（今日あと$left個まで）',
          style: t.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Text(shop.hours, style: t.bodyMedium, textAlign: TextAlign.center),
        if (onSample != null && card.history.isEmpty) ...[
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onSample,
            child: const Text('デモ：見本のスタンプが入ったカードで試す'),
          ),
        ],
      ],
    );
  }
}

class _StampGrid extends StatelessWidget {
  const _StampGrid({
    required this.stamps,
    required this.goal,
    required this.justAdded,
  });

  final int stamps;
  final int goal;
  final int justAdded;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const perRow = 5;
        final size = (box.maxWidth - 12 * (perRow - 1)) / perRow;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < goal; i++)
              Semantics(
                label: i < stamps ? '${i + 1}個目 押してあります' : '${i + 1}個目 まだ',
                child: SizedBox(
                  width: size,
                  height: size,
                  child: i < stamps
                      ? _Stamp(
                          key: ValueKey('stamp-$i'),
                          animate: i >= stamps - justAdded,
                          last: i == goal - 1,
                        )
                      : _EmptySlot(no: i + 1, last: i == goal - 1),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.no, required this.last});

  final int no;
  final bool last;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: last ? _ink : const Color(0xFFD9C8B1),
        width: last ? 2 : 1.5,
      ),
    ),
    child: Center(
      child: last
          ? const Icon(Icons.card_giftcard, color: _ink)
          : Text(
              '$no',
              style: const TextStyle(
                color: Color(0xFFB9A58B),
                fontWeight: FontWeight.w600,
              ),
            ),
    ),
  );
}

class _Stamp extends StatelessWidget {
  const _Stamp({super.key, required this.animate, required this.last});

  final bool animate;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final face = Transform.rotate(
      angle: -0.2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: _ink, width: 2.5),
          color: const Color(0x10B4462A),
        ),
        child: const Center(child: Icon(Icons.coffee, color: _ink)),
      ),
    );
    if (!animate) return face;
    // 押した瞬間：少し大きく浮いてから、紙に置かれるように縮む
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.6, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (_, s, child) => Opacity(
        opacity: (2.2 - s).clamp(0, 1).toDouble(),
        child: Transform.scale(scale: s, child: child),
      ),
      child: face,
    );
  }
}

class _CouponTab extends StatelessWidget {
  const _CouponTab({
    required this.card,
    required this.now,
    required this.onUse,
  });

  final StampCard card;
  final DateTime now;
  final void Function(Coupon) onUse;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (card.coupons.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'カードがいっぱいになると、ここにクーポンが入ります',
            style: t.bodyLarge,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final list = [...card.coupons]
      ..sort(
        (a, b) => (a.isUsable(now) == b.isUsable(now))
            ? b.earnedAt.compareTo(a.earnedAt)
            : (a.isUsable(now) ? -1 : 1),
      );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final c in list)
          Card(
            color: c.isUsable(now) ? Colors.white : const Color(0xFFF1ECE4),
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              leading: Icon(
                Icons.confirmation_number,
                color: c.isUsable(now) ? _ink : Colors.grey,
              ),
              title: Text(c.reward, style: t.titleMedium),
              subtitle: Text(
                c.usedAt != null
                    ? '使用済み（${_dateTime(c.usedAt!)}）'
                    : c.isExpired(now)
                    ? '期限切れ（${_date(c.expiresAt.subtract(const Duration(days: 1)))}まで）'
                    : '${_date(c.expiresAt.subtract(const Duration(days: 1)))}まで　No.${c.id}',
              ),
              trailing: c.isUsable(now)
                  ? FilledButton(
                      onPressed: () => onUse(c),
                      child: const Text('使う'),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.card});

  final StampCard card;

  @override
  Widget build(BuildContext context) {
    if (card.history.isEmpty) {
      return const Center(child: Text('まだ履歴はありません'));
    }
    final items = card.history.reversed.toList();
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final e = items[i];
        final (icon, text) = switch (e.kind) {
          EventKind.stamp => (Icons.approval, 'スタンプ ${e.count}個'),
          EventKind.couponEarned => (
            Icons.card_giftcard,
            'クーポンをもらった（No.${e.couponId}）',
          ),
          EventKind.couponUsed => (
            Icons.check_circle_outline,
            'クーポンを使った（No.${e.couponId}）',
          ),
        };
        return ListTile(
          leading: Icon(icon, color: _bean),
          title: Text(text),
          trailing: Text(_dateTime(e.at)),
        );
      },
    );
  }
}

/// お店の人が番号を入れるシート。maxCount が 1 以上なら、押す数も選ぶ。合えば数（クーポンのときは 1）を返す
class StaffSheet extends StatefulWidget {
  const StaffSheet({
    super.key,
    required this.pin,
    required this.clock,
    required this.maxCount,
    required this.title,
    this.showDemoNote = false,
  });

  final StaffPin pin;
  final Clock clock;
  final int maxCount;
  final String title;
  final bool showDemoNote;

  @override
  State<StaffSheet> createState() => _StaffSheetState();
}

class _StaffSheetState extends State<StaffSheet> {
  String _entered = '';
  int _count = 1;
  String? _message;

  void _press(String d) {
    if (_entered.length >= 4) return;
    setState(() {
      _entered += d;
      _message = null;
    });
    if (_entered.length == 4) _submit();
  }

  void _submit() {
    final now = widget.clock();
    if (widget.pin.check(_entered, now)) {
      Navigator.pop(context, widget.maxCount > 0 ? _count : 1);
      return;
    }
    final wait = widget.pin.lockedFor(now);
    setState(() {
      _entered = '';
      _message = wait != null
          ? '続けてまちがえたので、${wait.inSeconds}秒待ってください'
          : '番号がちがいます';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // 背の低い画面（横向き・小さいスマートフォン）でもはみ出さないよう、スクロールできるようにする
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.title, style: t.titleLarge),
          const SizedBox(height: 4),
          Text('ここからは、お店の人が操作します', style: t.bodyMedium),
          if (widget.maxCount > 0) ...[
            const SizedBox(height: 16),
            SegmentedButton<int>(
              segments: [
                for (var i = 1; i <= widget.maxCount; i++)
                  ButtonSegment(value: i, label: Text('$i個')),
              ],
              selected: {_count},
              onSelectionChanged: (s) => setState(() => _count = s.first),
            ),
          ],
          const SizedBox(height: 16),
          Semantics(
            label: '入れた番号 ${_entered.length}けた',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _entered.length ? _bean : null,
                      border: Border.all(color: _bean, width: 1.5),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 28,
            child: Center(
              child: Text(
                _message ?? '',
                style: t.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.8,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                  _Key(label: d, onTap: () => _press(d)),
                const SizedBox.shrink(),
                _Key(label: '0', onTap: () => _press('0')),
                _Key(
                  label: '消す',
                  onTap: () => setState(
                    () => _entered = _entered.isEmpty
                        ? ''
                        : _entered.substring(0, _entered.length - 1),
                  ),
                ),
              ],
            ),
          ),
          if (widget.showDemoNote) ...[
            const SizedBox(height: 10),
            Text('見本の番号は 1234 です', style: t.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    child: Text(label, style: Theme.of(context).textTheme.titleLarge),
  );
}

class _AboutDialog extends StatelessWidget {
  const _AboutDialog({required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('このアプリについて'),
    content: Text(
      '見本（架空のお店）のスタンプカードです。\n\n'
      '・スタンプとクーポンは、この端末の中にだけ保存します。アカウントは要らず、どこにも送りません\n'
      '・アプリを消すと、スタンプも消えます\n'
      '・${shop.rules.goal}個でいっぱい、1日${shop.rules.maxPerDay}個まで、クーポンは${shop.rules.couponDays}日間\n\n'
      '${shop.address}\n${shop.hours}',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('閉じる'),
      ),
    ],
  );
}

/// デモ用の見本のカード：これまでに来た分のスタンプ8個と、使えるクーポン1枚と使ったクーポン1枚
StampCard sampleCard(CardRules rules, DateTime now) {
  var c = const StampCard();
  final start = DateTime(
    now.year,
    now.month,
    now.day,
  ).subtract(const Duration(days: 40));
  for (var d = 0; d < 9; d++) {
    c = c
        .addStamps(
          d.isEven ? 2 : 3,
          rules,
          start.add(Duration(days: d * 4, hours: 9 + d % 3)),
        )
        .card;
  }
  c = c.useCoupon('C001', start.add(const Duration(days: 30, hours: 10))) ?? c;
  return c;
}
