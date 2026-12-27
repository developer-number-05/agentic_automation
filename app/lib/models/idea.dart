class QuoteItem {
  const QuoteItem({
    required this.quote,
    this.author,
    required this.sourceUrl,
    this.postedAt,
  });

  final String quote;
  final String? author;
  final String sourceUrl;
  final String? postedAt;

  factory QuoteItem.fromMap(Map<String, dynamic> map) {
    return QuoteItem(
      quote: map['quote']?.toString() ?? '',
      author: _nullableString(map['author']),
      sourceUrl: (map['source_url'] ?? map['url'] ?? '').toString(),
      postedAt: _nullableString(map['posted_at']),
    );
  }
}

class CompetitorItem {
  const CompetitorItem({
    required this.name,
    required this.price,
    required this.loveHate,
    required this.gap,
    required this.isEstimate,
  });

  final String name;
  final String price;
  final String loveHate;
  final String gap;
  final bool isEstimate;

  factory CompetitorItem.fromMap(Map<String, dynamic> map) {
    return CompetitorItem(
      name: map['name']?.toString() ?? 'Unknown',
      price: map['price']?.toString() ?? 'Unknown',
      loveHate: map['love_hate']?.toString() ?? '',
      gap: map['gap']?.toString() ?? '',
      isEstimate: map['is_estimate'] == null ? true : map['is_estimate'] == true,
    );
  }
}

class Idea {
  const Idea({
    required this.id,
    required this.runDate,
    required this.problemKey,
    required this.status,
    required this.name,
    this.pitch,
    this.targetBuyer,
    required this.quotes,
    required this.competitors,
    this.gap,
    required this.score,
    required this.scoreBreakdown,
    this.priceIdea,
    this.coreFeature,
    this.skipList,
    this.techStack,
    this.plan14Day,
    this.first10Customers,
    this.outreachTemplate,
    this.biggestRisk,
    this.howItDies,
    this.cheapestTest,
    required this.primarySourceUrl,
    required this.userStatus,
    this.createdAt,
  });

  final String id;
  final String runDate;
  final String problemKey;
  final String status;
  final String name;
  final String? pitch;
  final String? targetBuyer;
  final List<QuoteItem> quotes;
  final List<CompetitorItem> competitors;
  final String? gap;
  final int score;
  final Map<String, int> scoreBreakdown;
  final String? priceIdea;
  final String? coreFeature;
  final String? skipList;
  final String? techStack;
  final String? plan14Day;
  final String? first10Customers;
  final String? outreachTemplate;
  final String? biggestRisk;
  final String? howItDies;
  final String? cheapestTest;
  final String primarySourceUrl;
  final String userStatus;
  final DateTime? createdAt;

  Idea copyWith({String? userStatus}) {
    return Idea(
      id: id,
      runDate: runDate,
      problemKey: problemKey,
      status: status,
      name: name,
      pitch: pitch,
      targetBuyer: targetBuyer,
      quotes: quotes,
      competitors: competitors,
      gap: gap,
      score: score,
      scoreBreakdown: scoreBreakdown,
      priceIdea: priceIdea,
      coreFeature: coreFeature,
      skipList: skipList,
      techStack: techStack,
      plan14Day: plan14Day,
      first10Customers: first10Customers,
      outreachTemplate: outreachTemplate,
      biggestRisk: biggestRisk,
      howItDies: howItDies,
      cheapestTest: cheapestTest,
      primarySourceUrl: primarySourceUrl,
      userStatus: userStatus ?? this.userStatus,
      createdAt: createdAt,
    );
  }

  factory Idea.fromMap(Map<String, dynamic> map) {
    final rawQuotes = map['quotes_json'];
    final quotes = rawQuotes is List
        ? rawQuotes
            .whereType<Map<String, dynamic>>()
            .map(QuoteItem.fromMap)
            .where((q) => q.quote.isNotEmpty)
            .toList()
        : <QuoteItem>[];

    final rawCompetitors = map['competitors_json'];
    final competitors = rawCompetitors is List
        ? rawCompetitors
            .whereType<Map<String, dynamic>>()
            .map(CompetitorItem.fromMap)
            .toList()
        : <CompetitorItem>[];

    final rawBreakdown = map['score_breakdown'];
    final breakdown = <String, int>{};
    if (rawBreakdown is Map) {
      rawBreakdown.forEach((key, value) {
        breakdown[key.toString()] = _toInt(value).clamp(0, 5);
      });
    }

    return Idea(
      id: map['id']?.toString() ?? '',
      runDate: map['run_date']?.toString() ?? '',
      problemKey: map['problem_key']?.toString() ?? '',
      status: map['status']?.toString() ?? 'hold',
      name: map['name']?.toString() ?? 'Untitled Idea',
      pitch: _nullableString(map['pitch']),
      targetBuyer: _nullableString(map['target_buyer']),
      quotes: quotes,
      competitors: competitors,
      gap: _nullableString(map['gap']),
      score: _toInt(map['score']),
      scoreBreakdown: breakdown,
      priceIdea: _nullableString(map['price_idea']),
      coreFeature: _nullableString(map['core_feature']),
      skipList: _nullableString(map['skip_list']),
      techStack: _nullableString(map['tech_stack']),
      plan14Day: _nullableString(map['plan_14_day']),
      first10Customers: _nullableString(map['first_10_customers']),
      outreachTemplate: _nullableString(map['outreach_template']),
      biggestRisk: _nullableString(map['biggest_risk']),
      howItDies: _nullableString(map['how_it_dies']),
      cheapestTest: _nullableString(map['cheapest_test']),
      primarySourceUrl: map['primary_source_url']?.toString() ?? '',
      userStatus: map['user_status']?.toString() ?? 'new',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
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
