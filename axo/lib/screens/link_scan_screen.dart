import 'package:flutter/material.dart';

import '../data/axo_link_request.dart';
import '../state/habit_scope.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets/link_qr_camera.dart';
import '../widgets/link_sync_text.dart';

/// Swap point for tests: builds the widget that reports scanned strings.
typedef LinkCameraBuilder = Widget Function(
  BuildContext context,
  ValueChanged<String> onDetect,
);

enum _Stage { scanning, confirm, connecting, done }

/// Links this phone by scanning the QR code shown in the parent app.
///
/// The deep link (`axo://connect…`) depends on the browser handing the URL
/// over and on the intent filter being registered. This route does the same
/// job from inside the app and walks every step: read the code, name the
/// server it came from, claim it, then confirm the phone is registered.
class LinkScanScreen extends StatefulWidget {
  const LinkScanScreen({super.key, this.cameraBuilder});

  /// Tests inject a fake; the app uses [LinkQrCamera].
  final LinkCameraBuilder? cameraBuilder;

  @override
  State<LinkScanScreen> createState() => _LinkScanScreenState();
}

class _LinkScanScreenState extends State<LinkScanScreen> {
  _Stage _stage = _Stage.scanning;
  AxoLinkRequest? _request;
  String? _host;
  String? _deviceName;
  String? _error;
  String? _hint;

  /// The last scanned text, so one QR code is not claimed twice.
  String? _lastSeen;

  void _onScan(String raw) {
    if (_stage != _Stage.scanning) return;
    final scanned = raw.trim();
    if (scanned.isEmpty || scanned == _lastSeen) return;
    _lastSeen = scanned;

    final request = AxoLinkRequest.tryParse(scanned);
    if (request == null) {
      setState(() => _hint = S.linkScanWrongCode);
      return;
    }
    final store = HabitScope.of(context);
    final server = request.server ?? store.sync.serverUri;
    if (server == null) {
      setState(() => _hint = S.linkNeedServer);
      return;
    }
    setState(() {
      _hint = null;
      _error = null;
      _request = request;
      _host = server.authority;
      _stage = _Stage.confirm;
    });
  }

  void _scanAgain() {
    setState(() {
      _stage = _Stage.scanning;
      _request = null;
      _error = null;
      _hint = null;
      _lastSeen = null;
    });
  }

  Future<void> _connect() async {
    final request = _request;
    if (request == null) return;
    final store = HabitScope.of(context);
    setState(() {
      _stage = _Stage.connecting;
      _error = null;
    });
    final ok = await store.connectDevice(request);
    if (!mounted) return;
    if (!ok || !store.isLinked) {
      setState(() {
        _stage = _Stage.confirm;
        _error = syncFailureText(store.syncFailure);
      });
      return;
    }
    setState(() {
      _stage = _Stage.done;
      _deviceName = store.sync.deviceName ?? '';
      _host = (store.sync.serverUri ?? request.server)?.authority ?? _host;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.linkScanTitle)),
      body: SafeArea(child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    switch (_stage) {
      case _Stage.scanning:
        return _scanning(context);
      case _Stage.confirm:
      case _Stage.connecting:
        return _confirming(context);
      case _Stage.done:
        return _done(context);
    }
  }

  Widget _scanning(BuildContext context) {
    final cameraBuilder = widget.cameraBuilder;
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: cameraBuilder == null
              ? LinkQrCamera(onDetect: _onScan)
              : cameraBuilder(context, _onScan),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _hint ?? S.linkScanHint,
                  key: const Key('scan-hint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _hint == null ? AppColors.muted : AppColors.pinkDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  S.linkScanTypeInstead,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _confirming(BuildContext context) {
    final request = _request;
    final connecting = _stage == _Stage.connecting;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.qr_code_2_rounded,
                    size: 48,
                    color: AppColors.pinkDark,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    S.linkScanConfirmTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    S.linkScanConfirmBody(request?.code ?? '', _host ?? ''),
                    textAlign: TextAlign.center,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      key: const Key('scan-error'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.pinkDark),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('scan-connect'),
                    onPressed: connecting ? null : _connect,
                    child: Text(
                      connecting ? S.linkConnecting : S.linkConnectConfirm,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const Key('scan-again'),
                    onPressed: connecting ? null : _scanAgain,
                    child: Text(S.linkScanAgain),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _done(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 56,
                    color: AppColors.tealDark,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    S.linkConnected,
                    key: const Key('scan-done'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    S.linkScanDoneBody(_deviceName ?? '', _host ?? ''),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('scan-finish'),
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(S.linkScanDone),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
