import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../strings.dart';
import '../theme.dart';

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final TaskStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status) {
      TaskStatus.pending => (AxoColors.blush, AxoColors.ink),
      TaskStatus.submitted => (AxoColors.gold, AxoColors.ink),
      TaskStatus.verified => (AxoColors.mint, AxoColors.mintDark),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == TaskStatus.verified) ...[
            Icon(Icons.check_rounded, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(
            S.statusLabel(status),
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}
