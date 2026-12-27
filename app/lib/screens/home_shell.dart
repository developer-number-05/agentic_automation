import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/daily_summary.dart';
import '../models/idea.dart';
import '../models/outreach_email.dart';
import '../services/push_service.dart';
import '../services/scout_repository.dart';
import 'emails_tab.dart';
import 'ideas_tab.dart';
import 'summary_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});

  final User user;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final ScoutRepository _repository = ScoutRepository();
  late final PushService _pushService;

  int _currentIndex = 0;
  bool _isLoading = false;
  String? _errorMessage;

  DailySummary? _latestSummary;
  List<Idea> _ideas = const [];
  List<OutreachEmail> _emails = const [];

  @override
  void initState() {
    super.initState();
    _pushService = PushService(_repository);
    _refreshAll();
    _pushService.registerAndListen(
      ownerId: widget.user.id,
      onForegroundMessage: (title, body) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$title — $body'),
            action: SnackBarAction(
              label: 'View',
              onPressed: () {
                setState(() => _currentIndex = 0);
                _refreshAll();
              },
            ),
          ),
        );
      },
      onOpenSummaryRequested: () {
        if (!mounted) return;
        setState(() => _currentIndex = 0);
        _refreshAll();
      },
    );
  }

  @override
  void dispose() {
    _pushService.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait<dynamic>([
        _repository.fetchLatestSummary(),
        _repository.fetchIdeas(),
        _repository.fetchOutreachEmails(),
      ]);

      if (!mounted) return;
      setState(() {
        _latestSummary = results[0] as DailySummary?;
        _ideas = results[1] as List<Idea>;
        _emails = results[2] as List<OutreachEmail>;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Failed to load data: $err');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _updateIdeaUserStatus(String ideaId, String newUserStatus) async {
    await _repository.updateIdeaUserStatus(ideaId, newUserStatus);
    if (!mounted) return;
    setState(() {
      _ideas = [
        for (final idea in _ideas)
          if (idea.id == ideaId) idea.copyWith(userStatus: newUserStatus) else idea,
      ];
    });
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Summary', 'Ideas', 'Emails'];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_currentIndex]),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : _refreshAll,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          SummaryTab(
            summary: _latestSummary,
            isLoading: _isLoading,
            errorMessage: _errorMessage,
            onRefresh: _refreshAll,
          ),
          IdeasTab(
            ideas: _ideas,
            isLoading: _isLoading,
            errorMessage: _errorMessage,
            onRefresh: _refreshAll,
            onUpdateUserStatus: _updateIdeaUserStatus,
          ),
          EmailsTab(
            emails: _emails,
            isLoading: _isLoading,
            errorMessage: _errorMessage,
            repository: _repository,
            onRefresh: _refreshAll,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.summarize_outlined),
            selectedIcon: Icon(Icons.summarize),
            label: 'Summary',
          ),
          NavigationDestination(
            icon: Icon(Icons.lightbulb_outline),
            selectedIcon: Icon(Icons.lightbulb),
            label: 'Ideas',
          ),
          NavigationDestination(
            icon: Icon(Icons.mail_outline),
            selectedIcon: Icon(Icons.mail),
            label: 'Emails',
          ),
        ],
      ),
    );
  }
}
