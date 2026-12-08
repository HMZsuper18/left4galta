import 'dart:convert';

/// Snapshot datagrams must fit the LAN MTU: a 15-zombie snapshot is ~3.4 KB of
/// JSON, so it is cut into chunks that stay well under 1200 bytes on the wire.
/// Chunk payloads are split on UTF-8 byte boundaries (Arabic text is 2 bytes
/// per character) and each frame carries the group id, index and total.
class SnapshotCodec {
  /// Maximum raw bytes per chunk; JSON framing adds ~45 bytes on top.
  static const int maxChunkBytes = 900;

  static List<Map<String, dynamic>> encode(Map<String, dynamic> snapshot, int group) {
    final bytes = utf8.encode(jsonEncode(snapshot));
    final chunks = <String>[];
    var start = 0;
    while (start < bytes.length) {
      var end = start + maxChunkBytes;
      if (end >= bytes.length) {
        end = bytes.length;
      } else {
        // never split a multi-byte character
        while (end > start && (bytes[end] & 0xC0) == 0x80) {
          end--;
        }
      }
      chunks.add(utf8.decode(bytes.sublist(start, end)));
      start = end;
    }
    return [
      for (var i = 0; i < chunks.length; i++)
        {
          't': 's',
          'g': group,
          'i': i,
          'n': chunks.length,
          'd': chunks[i],
        },
    ];
  }
}

/// Reassembles chunked snapshots on the guest, dropping stale groups.
class SnapshotAssembler {
  final Map<int, List<String?>> _parts = {};
  int _lastGroup = -1;

  /// Returns the decoded snapshot once the last chunk of a group arrives.
  Map<String, dynamic>? add(Map<String, dynamic> frame) {
    final group = (frame['g'] as num?)?.toInt();
    final index = (frame['i'] as num?)?.toInt();
    final total = (frame['n'] as num?)?.toInt();
    if (group == null || index == null || total == null) return null;
    if (total <= 0 || total > 512 || index < 0 || index >= total) return null;
    // UDP can deliver an older snapshot after a newer one. Applying it would
    // rewind positions, health and zombies, so anything not newer is dropped.
    if (group <= _lastGroup) return null;

    _parts.removeWhere((key, _) => key < group);
    final parts = _parts.putIfAbsent(group, () => List<String?>.filled(total, null));
    if (parts.length != total) return null;
    parts[index] = frame['d'] as String? ?? '';
    if (parts.any((part) => part == null)) return null;
    _parts.remove(group);
    try {
      final decoded = jsonDecode(parts.join());
      if (decoded is Map) {
        _lastGroup = group;
        return decoded.cast<String, dynamic>();
      }
    } catch (_) {}
    return null;
  }

  void clear() {
    _parts.clear();
    _lastGroup = -1;
  }
}
