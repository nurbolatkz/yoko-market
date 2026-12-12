/// A giveaway («Розыгрыш»): a banner with `promo_type: giveaway` plus the
/// tickets and results from `GET /giveaways/{id}` (same id as the banner).
class Giveaway {
  const Giveaway({
    required this.id,
    required this.title,
    required this.status,
    this.subtitle,
    this.prize,
    this.imageUrl,
    this.description,
    this.endsAt,
    this.drawAt,
    this.joinRequired = false,
    this.ticketPerAmount,
    this.steps = const [],
    this.joined = false,
    this.tickets = const [],
    this.myTicketCount,
    this.rules = const [],
    this.winners = const [],
    this.isWinner = false,
  });

  final String id;
  final String title;

  /// `active` — tickets are being collected; `drawing` — closed, results
  /// pending; `finished` — winners announced.
  final String status;

  /// One line under the title on the landing: «Купите от 10 000 ₸ —
  /// и выиграйте годовой запас подгузников». Banner `subtitle`.
  final String? subtitle;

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

  /// One ticket for every this many ₸ in a paid order (null — orders give
  /// no tickets).
  final int? ticketPerAmount;

  /// «Как участвовать» cards from the server. Empty — the app builds them
  /// from [rules] / [joinRequired] / [ticketPerAmount] ([landingSteps]).
  final List<GiveawayStep> steps;

  /// The signed-in customer's ticket numbers; empty for guests.
  final List<String> tickets;

  /// The list (`GET /giveaways`) sends only a count: `my_ticket_count`.
  final int? myTicketCount;
  int get ticketCount => myTicketCount ?? tickets.length;

  /// «1 билет за каждые 10 000 ₸ в заказе», … — from the server.
  final List<String> rules;
  final List<GiveawayWinner> winners;
  final bool isWinner;

  bool get isActive => status == 'active';
  bool get isFinished => status == 'finished';

  /// Joining is offered while tickets are collected and not yet joined.
  bool get canJoin => isActive && joinRequired && !joined;

  /// The cards of «Как участвовать»: the server's [steps]; else each of
  /// [rules]; else built from [joinRequired] and [ticketPerAmount].
  List<GiveawayStep> get landingSteps {
    if (steps.isNotEmpty) return steps;
    if (rules.isNotEmpty) {
      return [for (final r in rules) GiveawayStep(title: r)];
    }
    return [
      if (joinRequired)
        const GiveawayStep(
          title: 'Нажмите «Участвовать»',
          text: 'Первый билет — сразу',
        ),
      if (ticketPerAmount case final a? when a > 0)
        GiveawayStep(
          title: 'Оформите заказ',
          text: '+1 билет за каждые ${_money(a)} в оплаченном заказе',
        ),
    ];
  }

  factory Giveaway.fromJson(Map<String, dynamic> j) {
    // Tickets come as numbers or as `{number, is_winner}`.
    final tickets = (j['my_tickets'] as List<dynamic>? ?? const [])
        .map((t) => t is Map ? '${t['number'] ?? ''}' : '$t')
        .where((t) => t.isNotEmpty)
        .toList();
    return Giveaway._fromJson(j, tickets);
  }

  factory Giveaway._fromJson(Map<String, dynamic> j, List<String> tickets) =>
      Giveaway(
        id: '${j['id']}',
        title: j['title'] as String? ?? '',
        status: j['status'] as String? ?? 'active',
        prize: j['prize'] as String? ?? j['prize_description'] as String?,
        imageUrl: j['image_url'] as String?,
        description: j['description'] as String?,
        endsAt: _date(j['ends_at']),
        drawAt: _date(j['draw_at']),
        subtitle: _text(j['subtitle']),
        joinRequired: j['join_required'] as bool? ?? false,
        ticketPerAmount: (j['ticket_per_amount'] as num?)?.toInt(),
        steps: (j['steps'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GiveawayStep.fromJson)
            .where((s) => s.title.isNotEmpty)
            .toList(),
        // No `joined` from the server: having tickets means taking part.
        joined: j['joined'] as bool? ?? tickets.isNotEmpty,
        tickets: tickets,
        myTicketCount: (j['my_ticket_count'] as num?)?.toInt(),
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
    subtitle: subtitle,
    prize: prize,
    imageUrl: imageUrl,
    description: description,
    endsAt: endsAt,
    drawAt: drawAt,
    joinRequired: joinRequired,
    ticketPerAmount: ticketPerAmount,
    steps: steps,
    joined: joined ?? this.joined,
    tickets: tickets ?? this.tickets,
    myTicketCount: tickets == null ? myTicketCount : null,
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

  factory GiveawayWinner.fromJson(Map<String, dynamic> j) {
    final name = j['name'] as String? ?? '';
    final phone = j['phone_mask'] as String? ?? '';
    return GiveawayWinner(
      name: [name, phone].where((s) => s.isNotEmpty).join(', '),
      ticket: '${j['ticket'] ?? j['ticket_number'] ?? ''}',
      prize: j['prize'] as String?,
    );
  }
}

/// A «Как участвовать» card: «Шаг 1 · Оформите заказ от 10 000 ₸».
class GiveawayStep {
  const GiveawayStep({required this.title, this.text, this.imageUrl});

  final String title;
  final String? text;

  /// Photo for the card; none — an icon tile.
  final String? imageUrl;

  factory GiveawayStep.fromJson(Map<String, dynamic> j) => GiveawayStep(
    title: _text(j['title']) ?? '',
    text: _text(j['text']),
    imageUrl: _text(j['image_url']),
  );
}

String? _text(Object? v) =>
    v is String && v.trim().isNotEmpty ? v.trim() : null;

/// 10000 → «10 000 ₸».
String _money(int v) {
  final s = '$v';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('\u00A0');
    b.write(s[i]);
  }
  return '$b ₸';
}

DateTime? _date(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;
