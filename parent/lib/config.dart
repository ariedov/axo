/// Base URL of the Axo backend, overridable with
/// `--dart-define=AXO_SERVER=https://axo.example.com`.
const String axoServer = String.fromEnvironment(
  'AXO_SERVER',
  defaultValue: 'https://parent.axo.dleibovych.com',
);

/// Strikes it takes to cost the child penalty points, mirroring the kid app's
/// `AppConfig.strikesToPenalty`. The phone enforces it; the parent app only
/// shows it so the count reads as "1 of 3".
const int axoStrikeThreshold = 3;
