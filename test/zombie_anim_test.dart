// Guards the zombie frame pipeline: the manifest, the atlas geometry and the
// frame maths that decide walk / attack / death poses.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:left4galta/models/zombie_anim.dart';

Map<String, dynamic> _manifest() =>
    (jsonDecode(
              File('assets/data/zombie_anim.json').readAsStringSync(),
            ) as Map)
        .cast<String, dynamic>();

/// PNG width/height live in the IHDR chunk at a fixed offset, so the atlas can
/// be checked without decoding 11 MB of pixels in a unit test.
({int width, int height}) _pngSize(String path) {
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(Uint8List.fromList(bytes));
  expect(bytes[0], 0x89, reason: 'not a PNG: $path');
  return (
    width: data.getUint32(16, Endian.big),
    height: data.getUint32(20, Endian.big),
  );
}

void main() {
  test('manifest carries seven archetypes with 4/3/4 frames', () {
    final json = _manifest();
    final spec = ZombieAnimSpec.fromJson(json);
    expect(spec.walk, 4);
    expect(spec.attack, 3);
    expect(spec.death, 4);
    expect(spec.walkFps, 8);
    expect(spec.attackFps, 10);
    expect(spec.deathFps, 8);
    expect(json['archetypes'], hasLength(7));
    expect(spec.deathHold, closeTo(3 / 8, 1e-9));
  });

  test('every atlas is an 11-cell grid that fits mobile texture limits', () {
    final json = _manifest();
    final cell = (json['frameSize'] as num).toInt();
    final columns = (json['columns'] as num).toInt();
    final rows = (11 + columns - 1) ~/ columns;
    for (final name in (json['archetypes'] as Map).keys) {
      final size = _pngSize('assets/sprites/runtime/zombies/anim/$name.png');
      expect(size.width, cell * columns, reason: '$name width');
      expect(size.height, cell * rows, reason: '$name height');
      expect(size.width, lessThanOrEqualTo(2048), reason: '$name too wide');
    }
  });

  test('every zombie texture has a matching atlas folder', () {
    final archetypes = (_manifest()['archetypes'] as Map).keys.toSet();
    final zombies =
        jsonDecode(File('assets/data/zombies.json').readAsStringSync()) as List;
    for (final item in zombies) {
      final texture = (item as Map)['texture'] as String;
      final archetype = texture.replaceAll('.png', '');
      expect(
        archetypes,
        contains(archetype),
        reason: '${item['id']} has no animation strip',
      );
    }
  });

  test('walk cycles through four frames and wraps', () {
    expect(walkFrameIndex(0, 4), 0);
    expect(walkFrameIndex(.99, 4), 0);
    expect(walkFrameIndex(1, 4), 1);
    expect(walkFrameIndex(2.4, 4), 2);
    expect(walkFrameIndex(3.9, 4), 3);
    expect(walkFrameIndex(4.0, 4), 0);
    expect(walkFrameIndex(-.2, 4), 3);
  });

  test('attack plays all three frames across the synced timer', () {
    // ZombieState.attackAnim is 0.3 s, matching 3 frames at 10 fps.
    const d = .3;
    expect(attackFrameIndex(d, d, 3), 0);
    expect(attackFrameIndex(.25, d, 3), 0);
    expect(attackFrameIndex(.15, d, 3), 1);
    expect(attackFrameIndex(.05, d, 3), 2);
    expect(attackFrameIndex(0, d, 3), 2);
  });

  test('death advances at 8 fps and holds the last frame', () {
    expect(deathFrameIndex(0, 4, 8, 3), 0);
    expect(deathFrameIndex(.13, 4, 8, 3), 1);
    expect(deathFrameIndex(.25, 4, 8, 3), 2);
    expect(deathFrameIndex(.5, 4, 8, 3), 3);
    expect(deathFrameIndex(.6, 4, 8, 3), 3, reason: 'held pose');
    expect(deathFrameIndex(30, 4, 8, 3), 3, reason: 'never overruns');
  });

  test('slots add the state offset inside the strip', () {
    final json = _manifest();
    final spec = ZombieAnimSpec.fromJson(json);
    expect(spec.walkStart, 0);
    expect(spec.attackStart, 4);
    expect(spec.deathStart, 7);
    expect(spec.totalFrames, 11);
    expect(spec.columns, 6);
  });
}
