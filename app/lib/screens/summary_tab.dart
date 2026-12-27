import 'package:material_ui/material_ui.dart';

import '../models/daily_summary.dart';
import '../widgets/status_chip.dart';
import '../widgets/url_helper.dart';

class SummaryTab extends StatelessWidget {
  const SummaryTab({
    super.key,
    required this.summary,
    required this.isLoading,
    required this.errorMessage,
    required this.onRefresh,
  });

  final DailySummary? summary;
  final bool isLoading;
  final String? errorMessage;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (isLoading && summary == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (errorMessage != null && summary == null) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 80),
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              errorMessage!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      );
    }

    final data = summary;
    if (data == null) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 100),
            Icon(
              Icons.inbox_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'No overnight summaries yet',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Pull down to refresh once the 00:30 IST pipeline finishes a run.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Icon(Icons.calendar_today_outlined, size: 16, color: scheme.primary),
              const SizedBox(width: 8),
              Text(
                'Run Date: ${data.runDate} (IST)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              MetricPill(
                label: 'PASS',
                value: '${data.passCount}',
                color: const Color(0xFF34D399),
              ),
              MetricPill(
                label: 'HOLD',
                value: '${data.holdCount}',
                color: const Color(0xFFFBBF24),
              ),
              MetricPill(
                label: 'KILLED',
                value: '${data.killedCount}',
                color: const Color(0xFFF87171),
              ),
              MetricPill(
                label: 'RISING',
                value: '${data.risingCount}',
                color: const Color(0xFF38BDF8),
              ),
              MetricPill(
                label: 'Emails Ready',
                value: '${data.emailsReadyCount}',
                color: scheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Overnight Brief',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    data.summaryText ?? 'No summary text recorded for this run.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                ],
              ),
            ),
          ),
          if (data.bestQuote != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.format_quote_rounded, color: scheme.secondary),
                        const SizedBox(width: 6),
                        Text(
                          'Best Quote of the Night',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: scheme.secondary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '"${data.bestQuote!}"',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontStyle: FontStyle.italic,
                            height: 1.45,
                          ),
                    ),
                    if (data.bestQuoteUrl != null) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: () => openExternalUrl(context, data.bestQuoteUrl!),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Open Verified Source'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        data.blockedSources.isEmpty
                            ? Icons.check_circle_outline
                            : Icons.warning_amber_rounded,
                        size: 20,
                        color: data.blockedSources.isEmpty
                            ? const Color(0xFF34D399)
                            : const Color(0xFFFBBF24),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Blocked Sources',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (data.blockedSources.isEmpty)
                    Text(
                      'All configured sources reachable',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFF34D399),
                          ),
                    )
                  else
                    for (final source in data.blockedSources)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $source',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                ],
              ),
            ),
          ),
          if (data.sheetUrl != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => openExternalUrl(context, data.sheetUrl!),
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('Open Google Sheet'),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
