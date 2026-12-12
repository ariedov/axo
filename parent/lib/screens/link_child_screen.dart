import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../api/axo_api.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets/snacks.dart';

/// Shows a QR code the child's Axo app scans to link this account.
class LinkChildScreen extends StatefulWidget {
  const LinkChildScreen({super.key, required this.api});

  final AxoApi api;

  @override
  State<LinkChildScreen> createState() => _LinkChildScreenState();
}

class _LinkChildScreenState extends State<LinkChildScreen> {
  LinkCode? _code;
  String? _error;
  bool _loading = true;
  bool _expired = false;
  Timer? _poll;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _createCode();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _createCode() async {
    _poll?.cancel();
    setState(() {
      _loading = true;
      _error = null;
      _expired = false;
      _code = null;
    });
    try {
      final code = await widget.api.createLinkCode();
      if (!mounted) return;
      setState(() {
        _code = code;
        _loading = false;
      });
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _check());
    } on AxoApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = S.apiError(error);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = S.createLinkFailed(error);
      });
    }
  }

  void _check() {
    if (_finishing || _expired) return;
    final current = _code;
    if (current == null) return;
    _checkOnce(current);
  }

  Future<void> _checkOnce(LinkCode current) async {
    try {
      final latest = await widget.api.fetchLinkCode(current.id);
      if (!mounted) return;
      if (latest == null) {
        _stopPolling();
        setState(() {
          _code = current.copyWith(status: 'removed');
        });
        return;
      }
      if (latest.isClaimed) {
        _finishing = true;
        _poll?.cancel();
        if (!mounted) return;
        Navigator.of(context).pop(true);
        return;
      }
      if (latest.isExpired) {
        _stopPolling();
        setState(() {
          _expired = true;
          _code = latest;
        });
        return;
      }
      setState(() {
        _code = current.copyWith(status: latest.status);
      });
    } on AxoApiException {
      // A transient polling failure should not kill the flow.
    }
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  Future<void> _cancel() async {
    _stopPolling();
    final current = _code;
    if (current != null) {
      try {
        await widget.api.deleteLinkCode(current.id);
      } on AxoApiException catch (error) {
        if (mounted) showErrorSnack(context, error);
      }
    }
    if (!mounted) return;
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(S.linkTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    S.linkHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AxoColors.muted),
                  ),
                  const SizedBox(height: 24),
                  _buildCard(context),
                  const SizedBox(height: 20),
                  OutlinedButton(
                    key: const Key('link-cancel'),
                    onPressed: _cancel,
                    child: Text(S.cancel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _createCode, child: Text(S.tryAgain)),
            ],
          ),
        ),
      );
    }
    if (_expired) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(
                Icons.timer_off_rounded,
                size: 48,
                color: AxoColors.pinkDark,
              ),
              const SizedBox(height: 12),
              Text(
                S.codeExpired,
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('link-regenerate'),
                onPressed: _createCode,
                child: Text(S.generateNewCode),
              ),
            ],
          ),
        ),
      );
    }
    final code = _code;
    if (code == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: QrImageView(
                key: const Key('link-qr'),
                data: code.url,
                version: QrVersions.auto,
                size: 220,
                gapless: false,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: AxoColors.ink,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: AxoColors.ink,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(S.orTypeCode, style: TextStyle(color: AxoColors.muted)),
            const SizedBox(height: 6),
            Text(
              code.code,
              key: const Key('link-code'),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: 6,
                color: AxoColors.ink,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.hourglass_top_rounded,
                  size: 16,
                  color: AxoColors.muted,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    S.waitingForChild,
                    style: const TextStyle(color: AxoColors.muted),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
