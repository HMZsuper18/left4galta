import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/models/game_mode.dart';

void main() {
  test('game modes have the expected player counts', () {
    expect(GameMode.story2.requiredPlayers, 2);
    expect(GameMode.story4.requiredPlayers, 4);
    expect(GameMode.pvp2v2.requiredPlayers, 4);
    expect(GameMode.pvp1v1.requiredPlayers, 2);
  });
}
