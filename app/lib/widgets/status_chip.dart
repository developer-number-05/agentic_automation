import 'package:material_ui/material_ui.dart';

class MetricPill extends StatelessWidget {
  const MetricPill({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

Color ideaStatusColor(String status, ColorScheme scheme) {
  return switch (status.toLowerCase()) {
    'pass' => const Color(0xFF34D399),
    'rising' => const Color(0xFF38BDF8),
    'hold' => const Color(0xFFFBBF24),
    'killed' => const Color(0xFFF87171),
    _ => scheme.primary,
  };
}

Color emailStatusColor(String status, ColorScheme scheme) {
  return switch (status.toLowerCase()) {
    'ready' => const Color(0xFF38BDF8),
    'sent' => const Color(0xFF34D399),
    'sending' => const Color(0xFFFBBF24),
    'failed' => const Color(0xFFF87171),
    'skipped' => scheme.outline,
    _ => scheme.primary,
  };
}
