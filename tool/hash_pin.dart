// お店の人の番号から、lib/src/shop.dart の pinHash に貼る文字を作る。
// 番号は画面に出さずに入れる（端末の履歴にも残らない）。
//   dart run tool/hash_pin.dart <お店ごとの文字>
import 'dart:io';

import 'package:stamp_card/src/card.dart';

void main(List<String> args) {
  if (args.length != 1 || args.first.trim().isEmpty) {
    stderr.writeln('使い方: dart run tool/hash_pin.dart <お店ごとの文字（salt）>');
    exit(64);
  }
  final salt = args.first.trim();
  stdout.write('4けたの番号（画面には出ません）: ');
  if (stdin.hasTerminal) stdin.echoMode = false;
  final pin = stdin.readLineSync()?.trim() ?? '';
  if (stdin.hasTerminal) stdin.echoMode = true;
  stdout.writeln();
  if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
    stderr.writeln('4けたの数字を入れてください');
    exit(65);
  }
  stdout.writeln("salt: '$salt'");
  stdout.writeln("pinHash: '${StaffPin.hashPin(pin, salt)}'");
}
