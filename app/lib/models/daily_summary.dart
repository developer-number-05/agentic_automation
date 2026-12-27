class DailySummary {
  const DailySummary({
    required this.id,
    required this.runDate,
    required this.passCount,
    required this.holdCount,
    required this.killedCount,
    required this.risingCount,
    required this.emailsReadyCount,
    this.bestQuote,
    this.bestQuoteUrl,
    required this.blockedSources,
    this.summaryText,
    this.sheetUrl,
    this.createdAt,
  });

  final String id;
  final String runDate;
  final int passCount;
  final int holdCount;
  final int killedCount;
  final int risingCount;
  final int emailsReadyCount;
  final String? bestQuote;
  final String? bestQuoteUrl;
  final List<String> blockedSources;
  final String? summaryText;
  final String? sheetUrl;
  final DateTime? createdAt;

  factory DailySummary.fromMap(Map<String, dynamic> map) {
    final rawBlocked = map['blocked_sources'];
    final blocked = rawBlocked is List
        ? rawBlocked.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : <String>[];

    return DailySummary(
      id: map['id']?.toString() ?? '',
      runDate: map['run_date']?.toString() ?? '',
      passCount: _toInt(map['pass_count']),
      holdCount: _toInt(map['hold_count']),
      killedCount: _toInt(map['killed_count']),
      risingCount: _toInt(map['rising_count']),
      emailsReadyCount: _toInt(map['emails_ready_count']),
      bestQuote: _nullableString(map['best_quote']),
      bestQuoteUrl: _nullableString(map['best_quote_url']),
      blockedSources: blocked,
      summaryText: _nullableString(map['summary_text']),
      sheetUrl: _nullableString(map['sheet_url']),
      createdAt: _parseDateTime(map['created_at']),
    );
  }
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String? _nullableString(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
