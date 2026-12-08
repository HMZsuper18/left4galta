import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/net/snapshot_codec.dart';

void main() {
  test('a complete older snapshot group is dropped after a newer one', () {
    final assembler = SnapshotAssembler();
    final newer = SnapshotCodec.encode({'tick': 2, 'players': []}, 2);
    final older = SnapshotCodec.encode({'tick': 1, 'players': []}, 1);

    Map<String, dynamic>? applied;
    for (final frame in newer) {
      applied = assembler.add(frame) ?? applied;
    }
    expect(applied?['tick'], 2);

    for (final frame in older) {
      expect(assembler.add(frame), isNull,
          reason: 'a reordered old snapshot must not rewind the guest');
    }
  });

  test('the current group still assembles after an old one is dropped', () {
    final assembler = SnapshotAssembler();
    final old = SnapshotCodec.encode({'tick': 1}, 1);
    final current = SnapshotCodec.encode({'tick': 5}, 5);

    for (final frame in old) {
      assembler.add(frame);
    }
    Map<String, dynamic>? applied;
    for (final frame in current) {
      applied = assembler.add(frame) ?? applied;
    }
    expect(applied?['tick'], 5);
  });

  test('clear resets the ordering guard', () {
    final assembler = SnapshotAssembler();
    for (final frame in SnapshotCodec.encode({'tick': 9}, 9)) {
      assembler.add(frame);
    }
    assembler.clear();
    Map<String, dynamic>? applied;
    for (final frame in SnapshotCodec.encode({'tick': 1}, 1)) {
      applied = assembler.add(frame) ?? applied;
    }
    expect(applied?['tick'], 1);
  });
}
