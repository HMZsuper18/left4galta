enum GameMode {
  story2,
  story4,
  pvp2v2,
  pvp1v1;

  String get wire {
    switch (this) {
      case GameMode.story2:
        return 'story2';
      case GameMode.story4:
        return 'story4';
      case GameMode.pvp2v2:
        return 'pvp2v2';
      case GameMode.pvp1v1:
        return 'pvp1v1';
    }
  }

  String get label {
    switch (this) {
      case GameMode.story2:
        return 'قصة تعاونية';
      case GameMode.story4:
        return 'قصة تعاونية ٤';
      case GameMode.pvp2v2:
        return '٢ ضد ٢';
      case GameMode.pvp1v1:
        return '١ ضد ١';
    }
  }

  String get subtitle {
    switch (this) {
      case GameMode.story2:
        return 'لاعبان • زومبي';
      case GameMode.story4:
        return '٤ لاعبين • زومبي';
      case GameMode.pvp2v2:
        return '٤ لاعبين • فرق';
      case GameMode.pvp1v1:
        return 'لاعبان • فرق';
    }
  }

  int get requiredPlayers {
    switch (this) {
      case GameMode.story2:
      case GameMode.pvp1v1:
        return 2;
      case GameMode.story4:
      case GameMode.pvp2v2:
        return 4;
    }
  }

  bool get isPvp => this == GameMode.pvp2v2 || this == GameMode.pvp1v1;

  bool get forcesSolo => this == GameMode.pvp1v1;

  /// Co-op story modes scale their zombie budget to the squad size, so any
  /// number of joined players from [minPlayers] up to [requiredPlayers] may
  /// start a run. PvP still needs the exact head count.
  bool get isStory => !isPvp;

  int get minPlayers => isStory ? 1 : requiredPlayers;

  bool allowsPlayerCount(int count) =>
      isStory ? count >= minPlayers && count <= requiredPlayers : count == requiredPlayers;

  static GameMode fromWire(String value) {
    return GameMode.values.firstWhere((m) => m.wire == value, orElse: () => GameMode.story2);
  }
}
