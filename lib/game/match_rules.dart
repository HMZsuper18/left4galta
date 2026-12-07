class MatchRules {
  MatchRules({required this.type, required this.limit, this.teamA = 'فريق أ', this.teamB = 'فريق ب'});

  final String type;
  final int limit;
  final String teamA;
  final String teamB;
  double elapsed = 0;
  int scoreA = 0;
  int scoreB = 0;
  bool ended = false;
  int result = 0;

  void registerKill(int attackerTeam, int victimTeam, int attackerPeer, int victimPeer) {
    if (ended) return;
    if (attackerTeam != 0 && attackerTeam != 1) return;
    if (victimTeam != 0 && victimTeam != 1) return;
    if (attackerPeer < 0 || attackerPeer == victimPeer) return;
    if (attackerTeam == victimTeam) return;
    if (attackerTeam == 0) {
      scoreA++;
    } else {
      scoreB++;
    }
    if (type == 'kills' && (scoreA > scoreB ? scoreA : scoreB) >= limit) _finish();
  }

  void tick(double dt) {
    if (ended) return;
    if (type == 'time') {
      elapsed += dt;
      if (elapsed >= limit) {
        elapsed = limit.toDouble();
        _finish();
      }
    }
  }

  double get remaining => type == 'time' ? (limit - elapsed).clamp(0, limit.toDouble()) : 0;

  void _finish() {
    ended = true;
    if (scoreA > scoreB) {
      result = 1;
    } else if (scoreB > scoreA) {
      result = 2;
    } else {
      result = 3;
    }
  }

  String get resultText {
    switch (result) {
      case 1:
        return 'فاز $teamA';
      case 2:
        return 'فاز $teamB';
      case 3:
        return 'تعادل';
      default:
        return '';
    }
  }

  String get scoreLine => '$teamA  $scoreA  -  $scoreB  $teamB';
}
