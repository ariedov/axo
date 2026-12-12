import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../util/dates.dart';

/// Everything the child did today beyond their task list: games played and
/// focus-timer sessions.
///
/// Both come from their own collections, uploaded by the kid app within a
/// second of the event, so today's numbers are live rather than waiting for
/// the day to close.
class ActivityCard extends StatelessWidget {
  const ActivityCard({
    super.key,
    required this.plays,
    required this.timers,
    required this.today,
  });

  final List<GamePlay> plays;
  final List<TimerSession> timers;

  /// The child's local day as `YYYY-MM-DD`.
  final String today;

  @override
  Widget build(BuildContext context) {
    // Only rows we can place on today count: a row without a usable date is
    // not evidence of play today.
    final todayPlays = [
      for (final play in plays)
        if (play.day == today) play,
    ];
    final todayTimers = [
      for (final timer in timers)
        if (timer.day == today) timer,
    ];

    // Rounds per game, most played first — the order the tally reads in.
    final counts = <String, int>{};
    for (final play in todayPlays) {
      final id = play.gameId.trim();
      if (id.isEmpty) continue;
      counts[id] = (counts[id] ?? 0) + 1;
    }
    final ranked = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });

    final rounds = todayPlays.length;
    final gameLine = rounds == 0
        ? S.noGamesToday
        : '${S.gameRounds(rounds)}'
              '${ranked.isEmpty ? '' : ' · ${S.gameTally([for (final e in ranked) S.gameName(e.key)], [for (final e in ranked) e.value])}'}';

    final minutes = todayTimers.fold<int>(0, (sum, t) => sum + t.focusedMinutes);
    final running = todayTimers.any((t) => t.isRunning);
    final focusLine = todayTimers.isEmpty
        ? S.noFocusToday
        : '${S.focusLine(todayTimers.length, minutes)}'
              '${running ? ' · ${S.focusRunning}' : ''}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ActivityRow(
              icon: Icons.sports_esports_rounded,
              label: S.gamesToday,
              value: gameLine,
              dim: rounds == 0,
            ),
            const SizedBox(height: 14),
            _ActivityRow(
              icon: Icons.timer_outlined,
              label: S.focusToday,
              value: focusLine,
              dim: todayTimers.isEmpty,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.dim,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AxoColors.blush,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: AxoColors.pinkDark),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  color: dim ? AxoColors.muted : AxoColors.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The "something good" notes the child wrote, newest first.
///
/// One note per day lives in `days.highlight`; empty days are skipped.
class GoodThingsCard extends StatelessWidget {
  const GoodThingsCard({super.key, required this.days, this.max = 5});

  final List<DayRecord> days;
  final int max;

  @override
  Widget build(BuildContext context) {
    final noted = [
      for (final day in days)
        if (day.highlight.trim().isNotEmpty) day,
    ].take(max).toList();

    if (noted.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            S.noGoodThings,
            style: const TextStyle(color: AxoColors.muted),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (final (index, day) in noted.indexed) ...[
              if (index > 0) const Divider(height: 1),
              ListTile(
                dense: true,
                leading: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 20,
                  color: AxoColors.mintDark,
                ),
                title: Text(
                  day.highlight,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _dayLabel(day),
                  style: const TextStyle(fontSize: 12, color: AxoColors.muted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _dayLabel(DayRecord day) {
    final date = day.date;
    return date == null ? day.day : shortDayLabel(date);
  }
}
