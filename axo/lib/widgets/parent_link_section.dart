import 'package:material_ui/material_ui.dart';

import '../data/axo_link_request.dart';
import '../screens/link_scan_screen.dart';
import '../state/habit_scope.dart';
import '../state/habit_store.dart';
import '../strings.dart';
import '../theme.dart';
import 'link_sync_text.dart';
import 'settings_sheet.dart';

Future<void> showParentLinkSheet(BuildContext context) {
  final messenger = ScaffoldMessenger.of(context);
  return showParentSheet(
    context: context,
    builder: (context) => ParentLinkSection(messenger: messenger),
  );
}

class ParentLinkSection extends StatefulWidget {
  const ParentLinkSection({super.key, required this.messenger});

  final ScaffoldMessengerState messenger;

  @override
  State<ParentLinkSection> createState() => _ParentLinkSectionState();
}

class _ParentLinkSectionState extends State<ParentLinkSection> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _connect(HabitStore store) async {
    final request = AxoLinkRequest.tryParse(_controller.text);
    if (request == null) {
      setState(() => _error = S.linkBadCode);
      return;
    }
    setState(() => _error = null);
    final ok = await store.connectDevice(request);
    if (!mounted) return;
    setState(() {
      _error = ok ? null : syncFailureText(store.syncFailure);
    });
    if (ok) {
      widget.messenger.hideCurrentSnackBar();
      widget.messenger.showSnackBar(
        SnackBar(
          content: Text(
            store.syncFailure == null ? S.linkConnected : S.linkSyncFailed,
          ),
        ),
      );
    }
  }

  /// Opens the in-app QR scanner so linking does not depend on the deep link
  /// surviving the trip through the browser.
  Future<void> _scan(HabitStore store) async {
    final linked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => const LinkScanScreen(),
        fullscreenDialog: true,
      ),
    );
    if (!mounted || linked != true) return;
    widget.messenger.hideCurrentSnackBar();
    widget.messenger.showSnackBar(SnackBar(content: Text(S.linkConnected)));
  }

  /// A sync that does not work out stays quiet: the child asked for a refresh,
  /// not for an error. [HabitStore.syncFailure] stays set for the status line,
  /// which only pairing reads.
  Future<void> _sync(HabitStore store) async {
    final ok = await store.syncNow();
    if (!mounted || !ok) return;
    widget.messenger.hideCurrentSnackBar();
    widget.messenger.showSnackBar(SnackBar(content: Text(S.linkSentNow)));
  }

  Future<void> _unlink(HabitStore store) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text(S.linkUnlinkTitle),
        content: Text(S.linkUnlinkBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(S.cancel),
          ),
          FilledButton(
            key: const Key('sync-unlink-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(S.linkUnlink),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await store.unlinkDevice();
    if (!mounted) return;
    widget.messenger.hideCurrentSnackBar();
    widget.messenger.showSnackBar(SnackBar(content: Text(S.linkUnlinked)));
  }

  @override
  Widget build(BuildContext context) {
    final store = HabitScope.of(context);
    return SettingsSheetScaffold(
      title: S.parentLink,
      hint: S.linkHint,
      child: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: store.isLinked && !store.syncRevoked
                  ? _linked(store)
                  : _unlinked(store),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _unlinked(HabitStore store) {
    return [
      // A parent unlinked this phone: say why the code field is back, the
      // stored device id is still here and a new code keeps the child's data.
      if (store.syncRevoked) ...[
        const SizedBox(height: 8),
        Text(S.linkUnauthorized, style: const TextStyle(color: Colors.red)),
      ],
      const SizedBox(height: 8),
      TextField(
        key: const Key('sync-code-field'),
        controller: _controller,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: S.linkCodeLabel,
          errorText: _error,
        ),
        onSubmitted: (_) => _connect(store),
      ),
      const SizedBox(height: 16),
      FilledButton(
        key: const Key('sync-connect'),
        onPressed: store.syncing ? null : () => _connect(store),
        child: Text(store.syncing ? S.linkConnecting : S.linkConnect),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const Key('sync-scan'),
        onPressed: store.syncing ? null : () => _scan(store),
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: Text(S.linkScan),
      ),
    ];
  }

  List<Widget> _linked(HabitStore store) {
    final server = store.sync.serverUri;
    final sent = store.sync.lastUploadedAt;
    return [
      _row(S.linkServer, server == null ? '' : server.authority),
      if ((store.sync.deviceName ?? '').isNotEmpty)
        _row(S.linkDevice, store.sync.deviceName!),
      _row(
        S.linkLastSent,
        sent == null ? S.linkNeverSent : formatSyncMoment(sent),
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!, style: const TextStyle(color: Colors.red)),
      ],
      const SizedBox(height: 16),
      FilledButton(
        key: const Key('sync-send'),
        onPressed: store.syncing ? null : () => _sync(store),
        child: Text(store.syncing ? S.linkSending : S.linkSendNow),
      ),
      const SizedBox(height: 4),
      TextButton(
        key: const Key('sync-unlink'),
        onPressed: store.syncing ? null : () => _unlink(store),
        child: Text(S.linkUnlink),
      ),
    ];
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// `12.12 18:40` — the household cares about the day, not the timezone.
String formatSyncMoment(DateTime moment) {
  final local = moment.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.day}.${local.month} $hour:$minute';
}
