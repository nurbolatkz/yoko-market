/// A giveaway («Розыгрыш»): a banner with `promo_type: giveaway` plus the
/// tickets and results from `GET /giveaways/{id}` (same id as the banner).
class Giveaway {
  const Giveaway({
    required this.id,
    required this.title,
    required this.status,
    this.prize,
    this.imageUrl,
    this.description,
    this.endsAt,
    this.drawAt,
    this.joinRequired = false,
    this.joined = false,
    this.tickets = const [],
    this.rules = const [],
    this.winners = const [],
    this.isWinner = false,
  });

  final String id;
  final String title;

  /// `active` — tickets are being collected; `drawing` — closed, results
  /// pending; `finished` — winners announced.
  final String status;

  /// «Годовой запас подгузников».
  final String? prize;
  final String? imageUrl;
  final String? description;

  /// Tickets are collected until this moment.
  final DateTime? endsAt;

  /// Results are announced at this moment.
  final DateTime? drawAt;

  /// The customer has to tap «Участвовать» once; purchases then add
  /// tickets. False — every qualifying order takes part automatically.
  final bool joinRequired;
  final bool joined;

  /// The signed-in customer's ticket numbers; empty for guests.
  final List<String> tickets;

  /// «1 билет за каждые 10 000 ₸ в заказе», … — from the server.
  final List<String> rules;
  final List<GiveawayWinner> winners;
  final bool isWinner;

  bool get isActive => status == 'active';
  bool get isFinished => status == 'finished';

  /// Joining is offered while tickets are collected and not yet joined.
  bool get canJoin => isActive && joinRequired && !joined;

  factory Giveaway.fromJson(Map<String, dynamic> j) => Giveaway(
    id: '${j['id']}',
    title: j['title'] as String? ?? '',
    status: j['status'] as String? ?? 'active',
    prize: j['prize'] as String?,
    imageUrl: j['image_url'] as String?,
    description: j['description'] as String?,
    endsAt: _date(j['ends_at']),
    drawAt: _date(j['draw_at']),
    joinRequired: j['join_required'] as bool? ?? false,
    joined: j['joined'] as bool? ?? false,
    tickets: (j['my_tickets'] as List<dynamic>? ?? const [])
        .map((t) => '$t')
        .toList(),
    rules: (j['rules'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList(),
    winners: (j['winners'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(GiveawayWinner.fromJson)
        .toList(),
    isWinner: j['is_winner'] as bool? ?? false,
  );

  Giveaway copyWith({bool? joined, List<String>? tickets}) => Giveaway(
    id: id,
    title: title,
    status: status,
    prize: prize,
    imageUrl: imageUrl,
    description: description,
    endsAt: endsAt,
    drawAt: drawAt,
    joinRequired: joinRequired,
    joined: joined ?? this.joined,
    tickets: tickets ?? this.tickets,
    rules: rules,
    winners: winners,
    isWinner: isWinner,
  );
}

class GiveawayWinner {
  const GiveawayWinner({required this.name, required this.ticket, this.prize});

  /// Masked by the server: «Асель К., +7 701 ••• 45 67».
  final String name;
  final String ticket;
  final String? prize;

  factory GiveawayWinner.fromJson(Map<String, dynamic> j) => GiveawayWinner(
    name: j['name'] as String? ?? '',
    ticket: '${j['ticket'] ?? ''}',
    prize: j['prize'] as String?,
  );
}

DateTime? _date(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;
