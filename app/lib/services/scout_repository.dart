import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/daily_summary.dart';
import '../models/idea.dart';
import '../models/outreach_email.dart';

class SendEmailResult {
  const SendEmailResult({
    required this.ok,
    this.provider,
    this.error,
  });

  final bool ok;
  final String? provider;
  final String? error;
}

class ScoutRepository {
  ScoutRepository([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<DailySummary?> fetchLatestSummary() async {
    final row = await _client
        .from('daily_summaries')
        .select()
        .order('run_date', ascending: false)
        .limit(1)
        .maybeSingle();

    if (row == null) return null;
    return DailySummary.fromMap(row);
  }

  Future<List<Idea>> fetchIdeas() async {
    final rows = await _client
        .from('ideas')
        .select()
        .order('run_date', ascending: false)
        .order('score', ascending: false);

    return rows.map<Idea>((row) => Idea.fromMap(row)).toList();
  }

  /// Clients are strictly allowed to update ONLY `ideas.user_status`.
  Future<void> updateIdeaUserStatus(String ideaId, String userStatus) async {
    await _client
        .from('ideas')
        .update({'user_status': userStatus})
        .eq('id', ideaId);
  }

  Future<List<OutreachEmail>> fetchOutreachEmails() async {
    final rows = await _client
        .from('outreach_emails')
        .select()
        .order('run_date', ascending: false)
        .order('created_at', ascending: false);

    return rows
        .map<OutreachEmail>((row) => OutreachEmail.fromMap(row))
        .toList();
  }

  /// Updates ONLY `subject` and `body` on a `ready` email draft.
  Future<void> saveEmailDraft({
    required String emailId,
    required String subject,
    required String body,
  }) async {
    await _client
        .from('outreach_emails')
        .update({
          'subject': subject.trim(),
          'body': body.trim(),
        })
        .eq('id', emailId)
        .eq('status', 'ready');
  }

  Future<void> skipEmail(String emailId) async {
    await _client
        .from('outreach_emails')
        .update({'status': 'skipped'})
        .eq('id', emailId)
        .eq('status', 'ready');
  }

  /// Calls the `send-email` Edge Function (never sends from client directly).
  Future<SendEmailResult> sendApprovedEmail({
    required String emailId,
    required String subject,
    required String body,
  }) async {
    final response = await _client.functions.invoke(
      'send-email',
      body: {
        'email_id': emailId,
        'subject': subject.trim(),
        'body': body.trim(),
      },
    );

    final data = response.data;
    if (data is Map) {
      final ok = data['ok'] == true;
      return SendEmailResult(
        ok: ok,
        provider: data['provider']?.toString(),
        error: data['error']?.toString(),
      );
    }

    if (response.status >= 200 && response.status < 300) {
      return const SendEmailResult(ok: true);
    }
    return SendEmailResult(
      ok: false,
      error: 'Unexpected response (HTTP ${response.status})',
    );
  }

  Future<void> upsertDeviceToken({
    required String ownerId,
    required String fcmToken,
    required String platform,
  }) async {
    await _client.from('device_tokens').upsert(
      {
        'owner_id': ownerId,
        'fcm_token': fcmToken,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'fcm_token',
    );
  }
}
