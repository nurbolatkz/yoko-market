import 'package:flutter_test/flutter_test.dart';
import 'package:yokomarket/services/referral_api.dart';
import 'package:yokomarket/models/giveaway.dart';
import 'package:yokomarket/models/wallet.dart';

/// Responses as the Django server sends them (08.12.2026), next to the
/// shapes in API_CONTRACT.md: the app reads both.
void main() {
  group('GET /gift-cards/designs (server shape)', () {
    final designs = GiftDesigns.fromJson({
      'occasions': [
        {
          'id': 'occ_birthday',
          'type': 'occasion',
          'label_ru': 'День рождения',
          'label_kk': 'Туған күн',
          'image_url': null,
          'bg_color': null,
        },
        {'id': 'occ_newborn', 'label_ru': 'Рождение малыша'},
        {'id': 'occ_no_reason', 'label_ru': 'Без повода'},
      ],
      'backgrounds': [
        {
          'id': 'bg_purple',
          'type': 'background',
          'label_ru': 'Фиолетовый',
          'bg_color': '#6D35D4',
        },
        {'id': 'bg_light', 'label_ru': 'Светлый', 'bg_color': '#FCE9DF'},
      ],
    });

    test('labels from label_ru, greeting from the app', () {
      final o = designs.occasions;
      expect(o[0].title, 'День рождения');
      expect(o[0].greeting, 'С днём рождения!');
      expect(o[1].greeting, 'С рождением малыша!');
      expect(o[2].greeting, isNull);
      expect(GiftOccasion.localId('occ_newborn'), 'baby');
      expect(GiftOccasion.localId('birthday'), 'birthday');
    });

    test('one bg_color → a gradient; text colour by brightness', () {
      final purple = designs.backgrounds[0];
      expect(purple.label, 'Фиолетовый');
      expect(purple.start.toARGB32(), 0xFF6D35D4);
      expect(purple.end, isNot(purple.start));
      expect(purple.lightText, isTrue);
      expect(designs.backgrounds[1].lightText, isFalse);
    });
  });

  test('gift card ids are UUID strings', () {
    final p = GiftCardPurchase.fromJson({
      'id': '0b6f4e0c-7a1e-4f53-9d3e-1c2b3a4d5e6f',
      'status': 'pending_payment',
      'amount': 10000,
      'kaspi_payment_url': 'https://pay.kaspi.kz/pay/x',
      'code': null,
      'share_url': null,
    });
    expect(p.id, '0b6f4e0c-7a1e-4f53-9d3e-1c2b3a4d5e6f');
    expect(p.kaspiPaymentUrl, 'https://pay.kaspi.kz/pay/x');
    expect(p.paymentUrl, isNull, reason: 'never opened for a card payment');

    final sent = SentGiftCard.fromJson({
      'id': '0b6f4e0c-7a1e-4f53-9d3e-1c2b3a4d5e6f',
      'amount': 20000,
      'status': 'active',
      'recipient_name': 'Айгерим',
      'recipient_phone': '+77011234567',
      'created_at': '2026-12-08T10:00:00+00:00',
    });
    expect(sent.recipientLabel, 'Айгерим · +7 701 ••• 45 67');
  });

  test('activation: sender_name, server error codes', () {
    final a = GiftCardActivation.fromJson({
      'id': 'x',
      'amount': 5000,
      'remaining_amount': 5000,
      'sender_name': 'Мама',
      'message': 'С праздником',
      'background': {
        'id': 'bg_gold',
        'label_ru': 'Золотой',
        'bg_color': '#D4A335',
      },
      'occasion': null,
    });
    expect(a.fromName, 'Мама');
    expect(a.background?.label, 'Золотой');
    expect(GiftCardError.fromCode('not_found'), GiftCardError.invalidCode);
    expect(
      GiftCardError.fromCode('already_used'),
      GiftCardError.alreadyActivated,
    );
    expect(GiftCardError.fromCode('expired'), GiftCardError.expired);
  });

  group('giveaways (server shape)', () {
    test('list item: my_ticket_count', () {
      final g = Giveaway.fromJson({
        'id': 'bbd01f1c-4076-47d1-8fa1-9157450273f0',
        'title': 'Розыгрыш года',
        'image_url': null,
        'ends_at': '2026-12-31T23:59:00+05:00',
        'draw_at': null,
        'status': 'active',
        'my_ticket_count': 3,
      });
      expect(g.ticketCount, 3);
      expect(g.tickets, isEmpty);
    });

    test('detail: prize_description, ticket objects, winners', () {
      final g = Giveaway.fromJson({
        'id': 'g1',
        'title': 'Розыгрыш года',
        'prize_description': 'Годовой запас подгузников',
        'ends_at': '2026-12-31T23:59:00+05:00',
        'status': 'finished',
        'join_required': true,
        'rules': ['1 билет за каждые 10 000 ₸'],
        'winners': [
          {
            'name': 'Динара С.',
            'phone_mask': '+7 707 ••• 12 90',
            'ticket_number': '004217',
          },
        ],
        'my_tickets': [
          {'number': '004217', 'is_winner': true},
          {'number': '003105', 'is_winner': false},
        ],
        'is_winner': true,
      });
      expect(g.prize, 'Годовой запас подгузников');
      expect(g.tickets, ['004217', '003105']);
      expect(g.ticketCount, 2);
      expect(g.joined, isTrue);
      expect(g.winners.single.ticket, '004217');
      expect(g.winners.single.name, 'Динара С., +7 707 ••• 12 90');
    });

    test('guest: my_tickets null → not joined', () {
      final g = Giveaway.fromJson({
        'id': 'g1',
        'title': 'Р',
        'status': 'active',
        'join_required': true,
        'my_tickets': null,
      });
      expect(g.canJoin, isTrue);
    });
  });

  test('invite link: built on the app domain, never the server\'s', () {
    final info = ReferralInfo.fromJson({
      'referral_code': 'RQKYRG',
      'invite_link': 'https://yoko-sun.kz/invite/RQKYRG',
    });
    expect(info.inviteLink, 'https://app.yoko-sun.kz/invite/RQKYRG');
  });
}
