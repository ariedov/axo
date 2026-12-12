import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';

/// Covers the app while a sync merges the parent's answers into local state.
///
/// The barrier swallows every touch and there is no way to dismiss it: a merge
/// takes a moment, and a tap landing on a task that is being rewritten is worse
/// than the wait. It fails silently — if the sync does not work out, the cover
/// lifts and the child never sees an error.
class SyncBlockingOverlay extends StatelessWidget {
  const SyncBlockingOverlay({
    super.key,
    required this.blocking,
    required this.child,
  });

  static const blockerKey = Key('sync-blocking');

  final bool blocking;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!blocking) return child;
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: Material(
            key: blockerKey,
            type: MaterialType.transparency,
            child: Stack(
              children: [
                ModalBarrier(
                  dismissible: false,
                  color: Colors.black.withValues(alpha: 0.32),
                ),
                Center(
                  child: Card(
                    elevation: 6,
                    color: AppColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 20,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.6),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            S.syncing,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
