import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/outreach_email.dart';
import '../services/scout_repository.dart';
import '../widgets/status_chip.dart';
import '../widgets/url_helper.dart';

class EmailsTab extends StatefulWidget {
  const EmailsTab({
    super.key,
    required this.emails,
    required this.isLoading,
    required this.errorMessage,
    required this.repository,
    required this.onRefresh,
  });

  final List<OutreachEmail> emails;
  final bool isLoading;
  final String? errorMessage;
  final ScoutRepository repository;
  final Future<void> Function() onRefresh;

  @override
  State<EmailsTab> createState() => _EmailsTabState();
}

class _EmailsTabState extends State<EmailsTab> {
  static const List<String> _filters = ['Ready', 'Sent', 'Skipped', 'Failed'];
  String _selectedFilter = 'Ready';

  List<OutreachEmail> get _filteredEmails {
    final status = _selectedFilter.toLowerCase();
    return widget.emails.where((e) => e.status == status).toList();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = _filteredEmails;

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
          child: widget.isLoading && widget.emails.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : widget.errorMessage != null && widget.emails.isEmpty
                  ? RefreshIndicator(
                      onRefresh: widget.onRefresh,
                      child: ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          const SizedBox(height: 80),
                          Text(widget.errorMessage!, textAlign: TextAlign.center),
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
                                  Icons.mark_email_read_outlined,
                                  size: 48,
                                  color: scheme.outline,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No $_selectedFilter emails',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final email = filtered[index];
                                return _EmailCard(
                                  key: ValueKey('${email.id}-${email.status}'),
                                  email: email,
                                  repository: widget.repository,
                                  onChanged: widget.onRefresh,
                                );
                              },
                            ),
                    ),
        ),
      ],
    );
  }
}

class _EmailCard extends StatefulWidget {
  const _EmailCard({
    super.key,
    required this.email,
    required this.repository,
    required this.onChanged,
  });

  final OutreachEmail email;
  final ScoutRepository repository;
  final Future<void> Function() onChanged;

  @override
  State<_EmailCard> createState() => _EmailCardState();
}

class _EmailCardState extends State<_EmailCard> {
  late final TextEditingController _subjectController;
  late final TextEditingController _bodyController;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _subjectController = TextEditingController(text: widget.email.subject);
    _bodyController = TextEditingController(text: widget.email.body);
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _saveDraft() async {
    final subject = _subjectController.text.trim();
    final body = _bodyController.text.trim();
    if (subject.isEmpty || body.isEmpty) {
      _showSnack('Subject and body cannot be empty.');
      return;
    }

    setState(() => _busy = true);
    try {
      await widget.repository.saveEmailDraft(
        emailId: widget.email.id,
        subject: subject,
        body: body,
      );
      _showSnack('Draft saved.');
      await widget.onChanged();
    } catch (err) {
      _showSnack('Failed to save draft: $err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _skip() async {
    setState(() => _busy = true);
    try {
      await widget.repository.skipEmail(widget.email.id);
      _showSnack('Email skipped.');
      await widget.onChanged();
    } catch (err) {
      _showSnack('Failed to skip email: $err');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAndSend() async {
    final subject = _subjectController.text.trim();
    final body = _bodyController.text.trim();
    if (subject.isEmpty || body.isEmpty) {
      _showSnack('Subject and body cannot be empty.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm Send'),
        content: Text('Send email to ${widget.email.toEmail}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Send'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final result = await widget.repository.sendApprovedEmail(
        emailId: widget.email.id,
        subject: subject,
        body: body,
      );
      if (result.ok) {
        final via = result.provider != null ? ' via ${result.provider}' : '';
        _showSnack('Sent to ${widget.email.toEmail}$via');
      } else {
        _showSnack('Send failed: ${result.error ?? "Unknown error"}');
      }
      await widget.onChanged();
    } catch (err) {
      _showSnack('Send error: $err');
      await widget.onChanged();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.email;
    final scheme = Theme.of(context).colorScheme;
    final isReady = email.status == 'ready';
    final badgeColor = emailStatusColor(email.status, scheme);
    final sentFormatter = DateFormat('yyyy-MM-dd HH:mm');

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    email.leadName,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: badgeColor.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    email.status.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      color: badgeColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (email.market != null)
                  Text(
                    'Market: ${email.market}',
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                if (email.budgetSignal != null)
                  Text(
                    'Budget: ${email.budgetSignal}',
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                'To: ${email.toEmail}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (email.sourceQuote != null) ...[
              const SizedBox(height: 10),
              Text(
                '"${email.sourceQuote!}"',
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontStyle: FontStyle.italic,
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => openExternalUrl(context, email.sourceUrl),
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('Verify Original Post'),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _subjectController,
              enabled: isReady && !_busy,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Subject',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _bodyController,
              enabled: isReady && !_busy,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(
                labelText: 'Body',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            if (email.status == 'sent' && email.sentAt != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.check_circle, size: 16, color: Color(0xFF34D399)),
                  const SizedBox(width: 6),
                  Text(
                    'Sent at ${sentFormatter.format(email.sentAt!.toLocal())}',
                    style: const TextStyle(color: Color(0xFF34D399)),
                  ),
                ],
              ),
            ],
            if (email.status == 'failed' && email.errorMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  email.errorMessage!,
                  style: TextStyle(color: scheme.onErrorContainer, fontSize: 12),
                ),
              ),
            ],
            if (isReady) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _saveDraft,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Save Draft'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy ? null : _confirmAndSend,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Send Email'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _skip,
                    child: const Text('Skip'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
