import 'package:material_ui/material_ui.dart';

import '../models/idea.dart';
import '../widgets/status_chip.dart';
import '../widgets/url_helper.dart';

class IdeaDetailScreen extends StatefulWidget {
  const IdeaDetailScreen({
    super.key,
    required this.idea,
    required this.onUpdateUserStatus,
  });

  final Idea idea;
  final Future<void> Function(String ideaId, String newUserStatus) onUpdateUserStatus;

  @override
  State<IdeaDetailScreen> createState() => _IdeaDetailScreenState();
}

class _IdeaDetailScreenState extends State<IdeaDetailScreen> {
  static const List<String> _userStatuses = ['new', 'saved', 'building', 'skipped'];
  static const Map<String, String> _scoreLabels = {
    'mentions': 'Mentions',
    'cost': 'Cost / Pain',
    'paying_bad_fix': 'Paying for Bad Fix',
    'reach': 'Buyer Reachability',
    'solo_2wk_v1': 'Solo 2-Week V1',
  };

  late String _userStatus;
  bool _savingStatus = false;

  @override
  void initState() {
    super.initState();
    _userStatus = widget.idea.userStatus;
  }

  Future<void> _setUserStatus(String nextStatus) async {
    if (_savingStatus || nextStatus == _userStatus) return;
    setState(() => _savingStatus = true);
    try {
      await widget.onUpdateUserStatus(widget.idea.id, nextStatus);
      if (mounted) {
        setState(() => _userStatus = nextStatus);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Marked as $nextStatus')),
        );
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update status: $err')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _savingStatus = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final idea = widget.idea;
    final scheme = Theme.of(context).colorScheme;
    final statusColor = ideaStatusColor(idea.status, scheme);

    return Scaffold(
      appBar: AppBar(
        title: Text(idea.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  '${idea.score}/25 · ${idea.status.toUpperCase()}',
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                idea.runDate,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: scheme.outline),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (idea.pitch != null)
            Text(
              idea.pitch!,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(height: 1.35),
            ),
          const SizedBox(height: 12),
          Text(
            'Your Status',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final status in _userStatuses)
                ChoiceChip(
                  label: Text(status[0].toUpperCase() + status.substring(1)),
                  selected: _userStatus == status,
                  onSelected: _savingStatus ? null : (_) => _setUserStatus(status),
                ),
            ],
          ),
          if (idea.howItDies != null) ...[
            const SizedBox(height: 16),
            Card(
              color: scheme.errorContainer.withValues(alpha: 0.55),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: scheme.error.withValues(alpha: 0.65)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.dangerous_outlined, color: scheme.error),
                        const SizedBox(width: 8),
                        Text(
                          'HOW THIS IDEA DIES',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: scheme.error,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      idea.howItDies!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (idea.scoreBreakdown.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionHeader(title: 'Score Breakdown (1–5)', icon: Icons.bar_chart),
                    const SizedBox(height: 10),
                    for (final entry in _scoreLabels.entries)
                      if (idea.scoreBreakdown.containsKey(entry.key)) ...[
                        Row(
                          children: [
                            Expanded(child: Text(entry.value)),
                            Text(
                              '${idea.scoreBreakdown[entry.key]}/5',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: (idea.scoreBreakdown[entry.key] ?? 0) / 5.0,
                          minHeight: 7,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
              ),
            ),
          if (idea.quotes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionHeader(
                      title: 'Verified Verbatim Quotes',
                      icon: Icons.format_quote_rounded,
                    ),
                    const SizedBox(height: 8),
                    for (final q in idea.quotes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: InkWell(
                          onTap: () => openExternalUrl(context, q.sourceUrl),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '"${q.quote}"',
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        fontStyle: FontStyle.italic,
                                        height: 1.4,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        q.author != null ? '— ${q.author}' : 'Source',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(color: scheme.onSurfaceVariant),
                                      ),
                                    ),
                                    Icon(Icons.open_in_new, size: 14, color: scheme.primary),
                                  ],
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
          if (idea.competitors.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionHeader(title: 'Competitors', icon: Icons.compare_arrows),
                    const SizedBox(height: 10),
                    for (final comp in idea.competitors)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  comp.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  comp.price,
                                  style: TextStyle(color: scheme.onSurfaceVariant),
                                ),
                                if (comp.isEstimate)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.secondaryContainer,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '(est.)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSecondaryContainer,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (comp.loveHate.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text('Love/Hate: ${comp.loveHate}'),
                            ],
                            if (comp.gap.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text('Gap: ${comp.gap}'),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          _buildTextCard(context, 'Target Buyer', idea.targetBuyer),
          _buildTextCard(context, 'Market Gap', idea.gap),
          _buildTextCard(context, 'Price Idea', idea.priceIdea),
          _buildTextCard(context, 'Core Feature (V1)', idea.coreFeature),
          _buildTextCard(context, 'Skip List', idea.skipList),
          _buildTextCard(context, 'Tech Stack', idea.techStack),
          _buildTextCard(context, '14-Day Plan', idea.plan14Day),
          _buildTextCard(context, 'First 10 Customers', idea.first10Customers),
          _buildTextCard(context, 'Outreach Template', idea.outreachTemplate),
          _buildTextCard(context, 'Biggest Risk', idea.biggestRisk),
          _buildTextCard(context, 'Cheapest Test (48h)', idea.cheapestTest),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => openExternalUrl(context, idea.primarySourceUrl),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open Primary Source URL'),
          ),
          const SizedBox(height: 28),
        ],
      ),
    );
  }

  Widget _buildTextCard(BuildContext context, String title, String? content) {
    if (content == null || content.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                content,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        Icon(icon, size: 18, color: primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: primary,
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}
