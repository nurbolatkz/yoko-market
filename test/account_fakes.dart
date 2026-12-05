// Shared demo data for the account screens (screenshots + tests).
import 'package:yokomarket/models/checkout_estimate.dart';
import 'package:yokomarket/models/user_address.dart';
import 'package:yokomarket/services/address_api.dart';
import 'package:yokomarket/services/checkout_api.dart';
import 'package:yokomarket/services/legal_settings_api.dart';
import 'package:yokomarket/services/referral_api.dart';
import 'package:yokomarket/services/support_api.dart';
import 'package:yokomarket/services/yocoin_legacy_api.dart';

const demoAddresses = [
  UserAddress(
    id: 'a1',
    cityCode: 'almaty',
    cityName: 'Алматы',
    street: 'пр. Абая',
    house: '10',
    aptOffice: 'кв. 25',
    comment: 'Домофон 25, 4 этаж',
    isDefault: true,
  ),
  UserAddress(
    id: 'a2',
    cityCode: 'almaty',
    cityName: 'Алматы',
    street: 'мкр. Самал-2',
    house: '58',
    aptOffice: '',
    comment: '',
    isDefault: false,
  ),
  UserAddress(
    id: 'a3',
    cityCode: 'astana',
    cityName: 'Астана',
    street: 'ул. Кенесары',
    house: '40',
    aptOffice: 'офис 12',
    comment: '',
    isDefault: false,
  ),
];

class FakeAddressApi extends AddressApi {
  FakeAddressApi({this.items = demoAddresses});
  List<UserAddress> items;
  @override
  Future<List<UserAddress>> list(String token) async => items;
  @override
  Future<UserAddress> setDefault(String token, String id) async =>
      items.firstWhere((a) => a.id == id);
  @override
  Future<void> delete(String token, String id) async {
    items = items.where((a) => a.id != id).toList();
  }
}

class FakeCheckoutApi extends CheckoutApi {
  FakeCheckoutApi({this.ordersEnabled = true});
  final bool ordersEnabled;
  @override
  Future<List<BranchCity>> getCities() async => const [
    BranchCity(code: 'almaty', name: 'Алматы'),
    BranchCity(code: 'astana', name: 'Астана'),
  ];
  @override
  Future<Map<String, dynamic>> getDeliverySettings() async => {
    'orders_enabled': ordersEnabled,
    'free_delivery_threshold': 10000,
    'cities': [
      {'code': 'almaty', 'name': 'Алматы'},
      {'code': 'astana', 'name': 'Астана'},
    ],
    'payment_methods': [
      {'code': 'kaspi', 'name': 'Kaspi Pay', 'url': ''},
      {'code': 'cash', 'name': 'Наличными курьеру', 'url': ''},
    ],
  };
}

class FakeSupportApi extends SupportApi {
  FakeSupportApi({this.fail = false});
  final bool fail;
  @override
  Future<List<Map<String, dynamic>>> getTree() async {
    if (fail) throw Exception('offline');
    return [
      {
        'id': 1,
        'parent_id': null,
        'sort_order': 1,
        'button_label': 'Доставка',
        'bot_message': '',
        'action': 'none',
      },
      {
        'id': 2,
        'parent_id': 1,
        'sort_order': 1,
        'button_label': 'Сколько стоит доставка?',
        'bot_message': 'Доставка бесплатна от 10 000 ₸ в зоне доставки. Точная стоимость видна при оформлении.',
        'action': 'none',
      },
      {
        'id': 3,
        'parent_id': 1,
        'sort_order': 2,
        'button_label': 'Когда привезут заказ?',
        'bot_message': 'Менеджер подтвердит время доставки после оформления.',
        'action': 'open_manager',
      },
      {
        'id': 4,
        'parent_id': null,
        'sort_order': 2,
        'button_label': 'Оплата и YoCoin',
        'bot_message': 'Оплатить можно через Kaspi Pay. YoCoin списываются при оформлении заказа: 1 YoCoin = 1 ₸.',
        'action': 'none',
      },
      {
        'id': 5,
        'parent_id': null,
        'sort_order': 3,
        'button_label': 'Возврат и обмен товара',
        'bot_message':
            'Напишите менеджеру — он подскажет, как оформить возврат.',
        'action': 'open_manager',
      },
    ];
  }
}

class FakeLegalApi extends LegalSettingsApi {
  @override
  Future<LegalUrls> getLegalUrls() async => const LegalUrls(
    privacyUrl: 'https://example.kz/privacy',
    termsUrl: 'https://example.kz/terms',
  );
}

class FakeReferralApi extends ReferralApi {
  @override
  Future<ReferralInfo> getOrCreateCode(String token) async =>
      ReferralInfo.fromJson({
        'referral_code': 'AIGE-2026',
        'invite_link': 'https://yomarket.kz/i/AIGE-2026',
        'bonus_referrer': 300,
        'bonus_user': 1000,
      });

  @override
  Future<ReferralStats> getStats(String token) async => ReferralStats.fromJson({
    'referred_count': 2,
    'bonuses_earned': 600,
    'team': [
      {'name': 'Асель', 'orders': 3, 'total': 41200},
      {'name': 'Данияр', 'orders': 1, 'total': 8008},
    ],
  });
}

class FakeLegacyRulesApi extends YoCoinLegacyApi {
  @override
  Future<Map<String, dynamic>> getRulesJson() async => {
    'accrual': {'default_pct': 3, 'min_order_amount': 5000},
    'redemption': {'max_pct_of_order': 100},
    'expiry': {'coins_expire': false},
    'tiers': [
      {
        'key': 'base',
        'label': 'Новичок',
        'min': 0,
        'max': 49999,
        'discount_pct': 0,
        'free_delivery_threshold': 10000,
      },
      {
        'key': 'bronze',
        'label': 'Бронза',
        'min': 50000,
        'max': 99999,
        'discount_pct': 3,
        'free_delivery_threshold': 10000,
      },
      {
        'key': 'silver',
        'label': 'Серебро',
        'min': 100000,
        'max': 199999,
        'discount_pct': 5,
        'free_delivery_threshold': 10000,
      },
      {
        'key': 'gold',
        'label': 'Золото',
        'min': 200000,
        'discount_pct': 10,
        'free_delivery_threshold': 0,
      },
    ],
  };
}

/// `/loyalty/rules` as served since 2026-12: the monthly model in
/// `monthly_tiers` next to the legacy fields.
class FakeMonthlyRulesApi extends FakeLegacyRulesApi {
  @override
  Future<Map<String, dynamic>> getRulesJson() async => {
    ...await super.getRulesJson(),
    'monthly_tiers': [
      {'min_monthly_spend': 50000, 'percent': 3, 'label': 'от 50 000 ₸'},
      {'min_monthly_spend': 100000, 'percent': 5, 'label': 'от 100 000 ₸'},
      {'min_monthly_spend': 200000, 'percent': 10, 'label': 'от 200 000 ₸'},
    ],
    'max_pay_with_bonus_pct': 100,
    'free_delivery_threshold': 10000,
  };
}
