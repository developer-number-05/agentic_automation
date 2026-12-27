import 'package:material_ui/material_ui.dart';

import '../models/idea.dart';
import '../widgets/status_chip.dart';
import 'idea_detail_screen.dart';

class IdeasTab extends StatefulWidget {
  const IdeasTab({
    super.key,
    required this.ideas,
    required this.isLoading,
    required this.errorMessage,
    required this.onRefresh,
    required this.onUpdateUserStatus,
  });

  final List<Idea> ideas;
  final bool isLoading;
  final String? errorMessage;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String ideaId, String newUserStatus) onUpdateUserStatus;

  @override
  State<IdeasTab> createState() => _IdeasTabState();
}

class _IdeasTabState extends State<IdeasTab> {
  static const List<String> _filters = [
    'Pass',
    'Rising',
    'Hold',
    'Killed',
    'Saved',
    'Building',
  ];

  String _selectedFilter = 'Pass';

  List<Idea> get _filteredIdeas {
    final key = _selectedFilter.toLowerCase();
    if (key == 'saved' || key == 'building') {
      return widget.ideas.where((i) => i.userStatus == key).toList();
    }
    return widget.ideas.where((i) => i.status == key).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = _filteredIdeas;

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              for (final filter in _filters)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(filter),
                    selected: _selectedFilter == filter,
                    onSelected: (_) => setState(() => _selectedFilter = filter),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: widget.isLoading && widget.ideas.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : widget.errorMessage != null && widget.ideas.isEmpty
                  ? RefreshIndicator(
                      onRefresh: widget.onRefresh,
                      child: ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          const SizedBox(height: 80),
                          Text(
                            widget.errorMessage!,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: widget.onRefresh,
                      child: filtered.isEmpty
                          ? ListView(
                              padding: const EdgeInsets.all(24),
                              children: [
                                const SizedBox(height: 80),
                                Icon(
                                  Icons.lightbulb_outline,
                                  size: 48,
                                  color: scheme.outline,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No $_selectedFilter ideas yet',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final idea = filtered[index];
                                final badgeColor = ideaStatusColor(idea.status, scheme);
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => IdeaDetailScreen(
                                            idea: idea,
                                            onUpdateUserStatus: widget.onUpdateUserStatus,
                                          ),
                                        ),
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: badgeColor.withValues(alpha: 0.16),
                                                  borderRadius: BorderRadius.circular(999),
                                                  border: Border.all(
                                                    color: badgeColor.withValues(alpha: 0.5),
                                                  ),
                                                ),
                                                child: Text(
                                                  '${idea.score}/25',
                                                  style: TextStyle(
                                                    color: badgeColor,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                idea.status.toUpperCase(),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: badgeColor,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                              ),
                                              const Spacer(),
                                              Text(
                                                idea.runDate,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(color: scheme.outline),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            idea.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(fontWeight: FontWeight.w700),
                                          ),
                                          if (idea.pitch != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              idea.pitch!,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(color: scheme.onSurfaceVariant),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 12,
                                            runSpacing: 6,
                                            children: [
                                              if (idea.targetBuyer != null)
                                                _MetaText(
                                                  icon: Icons.person_outline,
                                                  text: idea.targetBuyer!,
                                                ),
                                              if (idea.priceIdea != null)
                                                _MetaText(
                                                  icon: Icons.payments_outlined,
                                                  text: idea.priceIdea!,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
        ),
      ],
    );
  }
}

class _MetaText extends StatelessWidget {
  const _MetaText({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
