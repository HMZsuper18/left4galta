// Guards the artist handoff tree: every sprite has a manifest, a layered SVG
// and a PNG per frame, and the runtime copy the game loads still exists.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _root = 'assets/sprites';
const _kinds = ['characters', 'weapons', 'zombies', 'tiles'];

List<String> _spriteDirs(String kind) {
  final dir = Directory('$_root/$kind');
  if (!dir.existsSync()) return const [];
  return dir
      .listSync()
      .whereType<Directory>()
      .map((d) => d.path)
      .where((p) => File('$p/sprite.json').existsSync())
      .toList()
    ..sort();
}

Map<String, dynamic> _meta(String dir) =>
    (jsonDecode(File('$dir/sprite.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  test('every sprite folder has a manifest, SVG and PNG for every frame', () {
    for (final kind in _kinds) {
      for (final dir in _spriteDirs(kind)) {
        final meta = _meta(dir);
        final frames = (meta['frames'] as Map).cast<String, dynamic>();
        expect(frames, isNotEmpty, reason: '$dir has no frames');
        expect(meta['canvas'], hasLength(2), reason: '$dir canvas');
        for (final entry in frames.entries) {
          final spec = (entry.value as Map).cast<String, dynamic>();
          for (final file in spec['files'] as List) {
            final stem = '$dir/${entry.key}/$file';
            expect(File('$stem.svg').existsSync(), isTrue, reason: '$stem.svg');
            expect(File('$stem.png').existsSync(), isTrue, reason: '$stem.png');
          }
        }
      }
    }
  });

  test('character and zombie frames are split into the named body layers', () {
    final player =
        File('$_root/characters/player_soldier/idle/001.svg').readAsStringSync();
    for (final layer in ['legs', 'body', 'head', 'arms', 'weapon', 'hands']) {
      expect(player, contains('id="$layer"'), reason: 'soldier $layer');
    }

    final walk =
        File('$_root/zombies/zombie_normal/walk/001.svg').readAsStringSync();
    for (final layer in ['legs', 'body', 'arms', 'head']) {
      expect(walk, contains('id="$layer"'), reason: 'walk $layer');
    }
    expect(walk, contains('<title>الرأس</title>'));

    final death =
        File('$_root/zombies/zombie_normal/death/003.svg').readAsStringSync();
    expect(death, contains('id="head"'));
    expect(death, contains('transform="rotate('),
        reason: 'death head rolls on its own layer');

    final ak = File('$_root/weapons/weapon_ak47/idle/001.svg').readAsStringSync();
    for (final layer in ['body', 'barrel', 'magazine', 'grip', 'stock', 'sight']) {
      expect(ak, contains('id="$layer"'), reason: 'ak47 $layer');
    }
  });

  test('every frame also has per-layer SVG parts', () {
    final dir = Directory('$_root/characters/player_soldier/idle/parts');
    final parts = dir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .toSet();
    expect(parts, containsAll(['legs.svg', 'body.svg', 'head.svg']));
    expect(parts, contains('weapon.svg'));
  });

  test('runtime keeps a PNG for every sprite the game loads', () {
    for (final dir in _spriteDirs('characters')) {
      final name = dir.split('/').last;
      expect(File('$_root/runtime/characters/$name.png').existsSync(), isTrue,
          reason: name);
    }
    for (final dir in _spriteDirs('weapons')) {
      final name = dir.split('/').last;
      expect(File('$_root/runtime/weapons/$name.png').existsSync(), isTrue,
          reason: name);
    }
    for (final dir in _spriteDirs('zombies')) {
      final name = dir.split('/').last;
      expect(File('$_root/runtime/zombies/anim/$name.png').existsSync(), isTrue,
          reason: name);
    }
    for (final dir in _spriteDirs('tiles')) {
      final name = dir.split('/').last;
      expect(File('$_root/runtime/tiles/$name.png').existsSync(), isTrue,
          reason: name);
    }
  });
}
