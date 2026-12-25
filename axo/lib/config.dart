/// Knobs you will actually want to change.
class AppConfig {
  static const appName = 'Аксо';

  /// Server a bare link code is claimed against when neither the input nor the
  /// stored link names one. Override at build time with
  /// `--dart-define=AXO_SERVER=https://your.server`.
  static const defaultServer = String.fromEnvironment(
    'AXO_SERVER',
    defaultValue: 'https://parent.axo.dleibovych.com',
  );

  static Uri get defaultServerUri => Uri.parse(defaultServer);
  static const mascotName = 'Аксо';
  static const minPasswordLength = 4;
  static const defaultStartingPoints = 50;
  static const strikesToPenalty = 3;
  static const defaultPenaltyPoints = 10;
  static const defaultCompletionBonusEnabled = true;
  static const defaultCompletionBonusPoints = 10;
  static const defaultDayHighlightEnabled = true;
  static const defaultAutoLockPreviousDaysEnabled = true;
  static const dayHighlightMaxLength = 200;
  static const defaultStreakBonusEnabled = true;
  static const defaultStreakBonusMaxPoints = 20;
  static const streakBonusPerDay = 1;

  static const timesTablesMin = 1;
  static const timesTablesMax = 10;

  static const defaultGameLimitEnabled = true;
  static const rewardedPlays = 5;
  static const playLimitMinutes = 15;
  static const playLimitWindow = Duration(minutes: playLimitMinutes);
  static const roundLength = 10;
  static const gamePlayPoints = 5;
  static const spellingRoundPoints = 5;
  static const timesTablesEasyPoints = 1;
  static const timesTablesNormalPoints = 3;
  static const timesTablesHardPoints = 5;
  static const englishOneWayPoints = 3;
  static const englishBothWaysPoints = 5;

  static const timesTablesGame = 'times_tables';
  static const spellingGame = 'spelling';
  static const englishGame = 'english';
  static const divisionGame = 'division';
  static const memoryGame = 'memory';
  static const memoryRoundPoints = 3;
  static const memoryPairs = 8;
  static const simonGame = 'simon';
  static const simonStartLength = 2;
  static const simonPads = 4;
  static const simonRoundPoints = 3;

  static const defaultTimerEnabled = true;
  static const defaultTimerMusicMuted = false;
  static const timerMusic = 'sounds/timer.mp3';
  static const timerDefaultMinutes = 5;
  static const timerMinMinutes = 1;
  static const timerMaxMinutes = 60;
  static const timerHistoryLimit = 100;
  static const timerPresetsMinutes = [1, 2, 5, 10, 15, 20, 30, 60];

  static const defaultEveningReminderEnabled = true;
  static const defaultEveningReminderHour = 21;
  static const defaultEveningReminderMinute = 0;

  static const defaultMoodNudgesEnabled = true;
  static const defaultMissesYouEnabled = true;
  static const axoMorningEnergy = 20;
  static const axoSleepyBelowEnergy = 25;
  static const axoProudNudgeDelay = Duration(minutes: 10);
  static const axoMissesAfterDays = 2;
  static const axoMissesRepeatDays = 3;
  static const axoMissesHour = 10;
  static const axoScoredGamesPerDay = 3;
  static const axoTimerSessionsPerDay = 2;
  static const axoTimerMinMinutes = 5;
}
