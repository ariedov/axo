import 'package:material_ui/material_ui.dart';

import '../api/axo_api.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../util/dates.dart';
import '../widgets/snacks.dart';
import '../widgets/task_icon.dart';
import '../widgets/language_button.dart';
import 'child_screen.dart';
import 'link_child_screen.dart';

/// One card per linked child, with points and today's progress.
class ChildrenScreen extends StatefulWidget {
  const ChildrenScreen({
    super.key,
    required this.api,
    required this.onSignedOut,
  });

  final AxoApi api;
  final VoidCallback onSignedOut;

  @override
  State<ChildrenScreen> createState() => _ChildrenScreenState();
}

class _ChildrenScreenState extends State<ChildrenScreen> {
  bool _loading = true;
  String? _error;
  List<_ChildCard> _cards = const [];
  Family? _family;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _cards.isEmpty;
      _error = null;
    });
    try {
      final family = await widget.api.fetchFamily();
      // An unlinked child is no longer part of the family, so it does not get
      // a card. Its record stays on the server, which is how a re-linked phone
      // finds the same history again.
      final devices = [
        for (final device in await widget.api.fetchDevices())
          if (!device.isUnlinked) device,
      ];
      final today = dayKey(DateTime.now());
      final cards = await Future.wait([
        for (final device in devices)
          () async {
            final state = await widget.api.fetchDeviceState(device.id);
            final days = await widget.api.fetchDays(device.id, limit: 7);
            DayRecord? todayRow;
            for (final day in days) {
              if (day.day == today) {
                todayRow = day;
                break;
              }
            }
            return _ChildCard(device: device, state: state, today: todayRow);
          }(),
      ]);
      if (!mounted) return;
      setState(() {
        _cards = cards;
        _family = family;
        _loading = false;
      });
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
        _error = S.loadChildrenFailed(error);
      });
    }
  }

  Future<void> _openLinkFlow() async {
    final linked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LinkChildScreen(api: widget.api)),
    );
    if (linked == true) {
      await _load();
      if (!mounted) return;
      showInfoSnack(context, S.childLinked);
    }
  }

  Future<void> _openChild(_ChildCard card) async {
    final unlinkedName = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ChildScreen(api: widget.api, device: card.device),
      ),
    );
    if (!mounted) return;
    await _load();
    if (!mounted || unlinkedName == null) return;
    showInfoSnack(context, S.childUnlinked(unlinkedName));
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.signOutQuestion),
        content: Text(S.signOutBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(S.stay),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(S.signOut),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.api.signOut();
    if (!mounted) return;
    widget.onSignedOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(S.myChildren),
            if (_family != null)
              Text(
                _family!.name,
                key: const Key('family-name'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AxoColors.muted,
                ),
              ),
          ],
        ),
        actions: [
          const LanguageButton(),
          IconButton(
            key: const Key('sign-out'),
            tooltip: S.signOut,
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      floatingActionButton: _cards.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openLinkFlow,
              backgroundColor: AxoColors.pinkDark,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.qr_code_2_rounded),
              label: Text(S.linkChild),
            ),
      body: RefreshIndicator(onRefresh: _load, child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AxoColors.pinkDark,
          ),
          const SizedBox(height: 16),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AxoColors.ink),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              _load();
            },
            child: Text(S.tryAgain),
          ),
        ],
      );
    }
    if (_family == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          const Icon(
            Icons.family_restroom_rounded,
            size: 64,
            color: AxoColors.pink,
          ),
          const SizedBox(height: 16),
          Text(
            S.noFamilyYet,
            key: const Key('no-family'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            S.noFamilyHint,
            textAlign: TextAlign.center,
            style: TextStyle(color: AxoColors.muted),
          ),
        ],
      );
    }
    if (_cards.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.favorite_rounded, size: 64, color: AxoColors.pink),
          const SizedBox(height: 16),
          Text(
            S.noChildrenYet,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            S.noChildrenHint,
            textAlign: TextAlign.center,
            style: TextStyle(color: AxoColors.muted),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('link-child-cta'),
            onPressed: _openLinkFlow,
            icon: const Icon(Icons.qr_code_2_rounded),
            label: Text(S.linkChild),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: _cards.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final card = _cards[index];
        return _ChildCardTile(
          key: Key('child-card-${card.device.id}'),
          card: card,
          onTap: () => _openChild(card),
        );
      },
    );
  }
}

class _ChildCard {
  const _ChildCard({required this.device, this.state, this.today});

  final ChildDevice device;
  final DeviceState? state;
  final DayRecord? today;
}

class _ChildCardTile extends StatelessWidget {
  const _ChildCardTile({super.key, required this.card, required this.onTap});

  final _ChildCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final device = card.device;
    final today = card.today;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              PlatformGlyph(device),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${S.platformLabel(device.platform)} · '
                      '${S.lastUpload(lastUploadLabel(device.lastUploadAt))}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AxoColors.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _Pill(
                          icon: Icons.star_rounded,
                          label: S.pointsShort(card.state?.points ?? 0),
                        ),
                        const SizedBox(width: 8),
                        if (today != null)
                          _Pill(
                            icon: Icons.check_circle_outline_rounded,
                            label: S.todayProgress(
                              today.completed,
                              today.total,
                            ),
                          )
                        else
                          _Pill(
                            icon: Icons.hourglass_empty_rounded,
                            label: S.noDayYet,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AxoColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: AxoColors.blush,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AxoColors.ink),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AxoColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
