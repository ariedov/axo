/// Base URL of the Axo backend, overridable with
/// `--dart-define=AXO_SERVER=https://axo.example.com`.
const String axoServer = String.fromEnvironment(
  'AXO_SERVER',
  defaultValue: 'https://parent.axo.dleibovych.com',
);
