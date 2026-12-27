class OutreachEmail {
  const OutreachEmail({
    required this.id,
    required this.runDate,
    required this.leadName,
    required this.toEmail,
    this.market,
    required this.sourceUrl,
    this.sourceQuote,
    this.budgetSignal,
    required this.subject,
    required this.body,
    required this.status,
    this.errorMessage,
    this.sentAt,
    this.createdAt,
  });

  final String id;
  final String runDate;
  final String leadName;
  final String toEmail;
  final String? market;
  final String sourceUrl;
  final String? sourceQuote;
  final String? budgetSignal;
  final String subject;
  final String body;
  final String status;
  final String? errorMessage;
  final DateTime? sentAt;
  final DateTime? createdAt;

  factory OutreachEmail.fromMap(Map<String, dynamic> map) {
    return OutreachEmail(
      id: map['id']?.toString() ?? '',
      runDate: map['run_date']?.toString() ?? '',
      leadName: map['lead_name']?.toString() ?? 'Lead',
      toEmail: map['to_email']?.toString() ?? '',
      market: _nullableString(map['market']),
      sourceUrl: map['source_url']?.toString() ?? '',
      sourceQuote: _nullableString(map['source_quote']),
      budgetSignal: _nullableString(map['budget_signal']),
      subject: map['subject']?.toString() ?? '',
      body: map['body']?.toString() ?? '',
      status: map['status']?.toString() ?? 'ready',
      errorMessage: _nullableString(map['error_message']),
      sentAt: _parseDateTime(map['sent_at']),
      createdAt: _parseDateTime(map['created_at']),
    );
  }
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
