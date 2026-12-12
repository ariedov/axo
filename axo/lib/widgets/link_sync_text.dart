import '../data/axo_sync_repository.dart';
import '../strings.dart';

/// Localized wording for a failed link or sync. Shared by the deep-link
/// dialog, the parent-link sheet and the QR scanner.
String syncFailureText(AxoSyncFailure? failure) {
  return switch (failure) {
    null => '',
    AxoSyncFailure.notLinked => S.linkNotConnected,
    AxoSyncFailure.noServer => S.linkNeedServer,
    AxoSyncFailure.network => S.linkNoNetwork,
    AxoSyncFailure.unauthorized => S.linkUnauthorized,
    AxoSyncFailure.codeNotFound => S.linkBadCode,
    AxoSyncFailure.server || AxoSyncFailure.badResponse => S.linkServerError,
    AxoSyncFailure.storage => S.linkStorageFailed,
  };
}
