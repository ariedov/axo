import 'package:material_ui/material_ui.dart';

import '../data/axo_mood.dart';
import '../theme.dart';

export '../data/axo_mood.dart';

class AxolotlMascot extends StatefulWidget {
  const AxolotlMascot({
    super.key,
    required this.mood,
    this.size = 180,
    this.animate = true,
  });

  final AxolotlMood mood;
  final double size;
  final bool animate;

  static const happy = 'assets/mascot/axolotl_happy.png';
  static const cheer = 'assets/mascot/axolotl_cheer.png';
  static const celebrate = 'assets/mascot/axolotl_celebrate.png';
  static const sleepy = 'assets/mascot/axolotl_sleepy.png';
  static const waiting = 'assets/mascot/axolotl_waiting.png';
  static const encouraging = 'assets/mascot/axolotl_encouraging.png';
  static const misses = 'assets/mascot/axolotl_misses.png';

  @override
  State<AxolotlMascot> createState() => _AxolotlMascotState();
}

class _AxolotlMascotState extends State<AxolotlMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.animate) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  String get _asset => switch (widget.mood) {
    AxolotlMood.celebrate => AxolotlMascot.celebrate,
    AxolotlMood.cheer => AxolotlMascot.cheer,
    AxolotlMood.sleepy => AxolotlMascot.sleepy,
    AxolotlMood.waiting => AxolotlMascot.waiting,
    AxolotlMood.encouraging => AxolotlMascot.encouraging,
    AxolotlMood.misses => AxolotlMascot.misses,
    AxolotlMood.happy => AxolotlMascot.happy,
  };

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      _asset,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );
    final box = SizedBox(width: widget.size, height: widget.size, child: image);
    if (!widget.animate) return box;

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final scale = 0.97 + (_pulse.value * 0.06);
        return Transform.scale(scale: scale, child: child);
      },
      child: box,
    );
  }
}

class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontWeight: FontWeight.w800, height: 1.3);
    final fontSize = style?.fontSize ?? 16;
    final lineHeight = fontSize * (style?.height ?? 1.3);
    final twoLines = MediaQuery.textScalerOf(context).scale(lineHeight) * 2;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.pink.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: SizedBox(
        height: twoLines,
        width: double.infinity,
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ),
    );
  }
}
