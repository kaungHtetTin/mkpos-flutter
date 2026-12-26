import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import 'customer_controller.dart';
import 'order_controller.dart';
import 'shop_section.dart';

const publications = '/shop-admin/publications';
const promotions = '/shop-admin/promotions';
const publicContacts = '/shop-admin/contacts';
const publicationDefaults = {
  'category': '',
  'stock_status': 'all',
  'publication_status': 'all',
  'price_status': 'all',
  'sort': 'name_asc',
};
const promotionDefaults = {
  'type': '',
  'status': 'all',
  'date_from': '',
  'date_to': '',
  'preset': 'all',
  'sort': 'newest',
};
const productFilters = {
  'stock_status': (
    'Stock status',
    {
      'all': 'All stock levels',
      'in_stock': 'Healthy stock',
      'low_stock': 'Low stock',
      'out_of_stock': 'Out of stock',
    },
  ),
  'publication_status': (
    'Publication status',
    {
      'all': 'All publications',
      'published': 'Published',
      'unpublished': 'Unpublished',
    },
  ),
  'price_status': (
    'Online price',
    {
      'all': 'All prices',
      'priced': 'Price set',
      'missing': 'Missing or zero price',
    },
  ),
  'sort': (
    'Sort products',
    {
      'name_asc': 'Name: A to Z',
      'name_desc': 'Name: Z to A',
      'low_stock_first': 'Low stock first',
      'stock_asc': 'Stock: lowest first',
      'stock_desc': 'Stock: highest first',
      'price_asc': 'Price: lowest first',
      'price_desc': 'Price: highest first',
      'newest': 'Newest first',
      'oldest': 'Oldest first',
    },
  ),
};
const platforms = {
  'phone': 'Phone',
  'email': 'Email',
  'facebook': 'Facebook',
  'tiktok': 'TikTok',
  'youtube': 'YouTube',
  'telegram': 'Telegram',
  'viber': 'Viber',
  'instagram': 'Instagram',
  'whatsapp': 'WhatsApp',
};
bool shopFlag(dynamic v) => v == true || v == 1 || v == '1';
String? contactValidation(String platform, String input) {
  final value = input.trim(), digits = value.replaceAll(RegExp(r'[ ()-]'), '');
  if (value.isEmpty) return 'This field is required.';
  if (platform == 'phone') {
    return RegExp(r'^\+?[0-9]{3,20}$').hasMatch(digits)
        ? null
        : 'Enter a valid phone number.';
  }
  if (platform == 'email') {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)
        ? null
        : 'Enter a valid email address.';
  }
  final url = Uri.tryParse(value);
  if (url != null &&
      ['http', 'https'].contains(url.scheme) &&
      url.host.isNotEmpty &&
      !value.contains(RegExp(r'\s'))) {
    return null;
  }
  if (['viber', 'whatsapp'].contains(platform)) {
    return RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(digits)
        ? null
        : 'Use an international phone number starting with +, or a full HTTP/HTTPS contact link.';
  }
  return 'Enter a full HTTP/HTTPS contact link.';
}

// Catalog permissions are independent of order processing and order access.
class CatalogResource extends ChangeNotifier {
  final ShopOrdersController c;
  final ShopSection section;
  final String path;
  CatalogResource(this.c, this.section, this.path) {
    _identity = c.w.identity;
    c.w.addListener(sync);
  }
  bool get catalog => section == ShopSection.catalog;
  bool get contacts => section == ShopSection.contacts;
  bool get promo => section == ShopSection.promotions;
  late final results = BuyerResults(
    c,
    path,
    catalog
        ? publicationDefaults
        : promo
        ? promotionDefaults
        : const {},
    fetchPage: fetchPage,
  );
  late String _identity;
  int epoch = 0, _page = 0;
  int? published;
  List<OrderData>? contactsCache;
  String? timezone;
  String get currency => c.w.auth.session?.business['currency'] ?? 'Ks';
  final _images = <String, Future<Uint8List>>{};
  final editTitle = ValueNotifier<String>('');
  VoidCallback? discountSettings;
  bool get active =>
      c.w.ready && c.w.allowed(section.path) && c.w.identity == _identity;
  bool can(String operation) {
    if (!active) return false;
    final w = c.w;
    if (w.auth.session?.user['role'] == 'owner') return true;
    final actions =
        w.config['action_permissions'] ??
        w.auth.session?.data['action_permissions'];
    final key = '${section.permission.split('.').first}.$operation';
    return actions is List
        ? actions.contains(key)
        : w.permissions.contains(key) ||
              w.permissions.contains(
                contacts ? 'ecommerce_settings' : 'ecommerce_catalog',
              );
  }

  void sync() {
    if (_identity == c.w.identity && active) return;
    _identity = c.w.identity;
    epoch++;
    _page++;
    _images.clear();
    contactsCache = null;
    published = null;
    timezone = null;
    if (results.started) results.reset();
    notifyListeners();
  }

  void check(int ticket) {
    if (!active || ticket != epoch) {
      throw const ApiException('Shop access changed.');
    }
  }

  Future<OrderData> request(
    String url, {
    String method = 'GET',
    String? action,
    OrderData? body,
  }) async {
    final ticket = epoch;
    check(ticket);
    if (method != 'GET' && (action == null || !can(action))) {
      throw const ApiException('This action is unavailable for your account.');
    }
    final value = await c.w.auth.api.request(url, method: method, body: body);
    check(ticket);
    if (value is! OrderData) throw const ApiException('Invalid shop response.');
    return value;
  }

  Future<OrderData> fetchPage(Map<String, String> query) async {
    final revision = ++_page;
    if (contacts) {
      final offset = int.parse(query['offset']!),
          limit = int.parse(query['limit']!);
      var rows = contactsCache;
      if (offset == 0 || rows == null) {
        rows = orderRows((await request(path))['items']);
        if (revision == _page) contactsCache = rows;
      }
      return {
        'items': rows.skip(offset).take(limit).toList(),
        'total': rows.length,
      };
    }
    final r = await request('$path?${Uri(queryParameters: query).query}');
    if (revision == _page) {
      published = r['published_count'];
      timezone = r['timezone'];
    }
    return r;
  }

  Future<List<String>> categories() async {
    final data = await request('$publications/filters');
    return (data['categories'] as List).whereType<String>().toSet().toList();
  }

  Future<Uint8List> photo(String path) {
    if (_images.length >= 32 && !_images.containsKey(path)) {
      _images.remove(_images.keys.first);
    }
    return _images.putIfAbsent(path, () async {
      final ticket = epoch;
      try {
        check(ticket);
        final bytes = await c.w.auth.api.request(path, image: true);
        check(ticket);
        return bytes as Uint8List;
      } catch (_) {
        if (ticket == epoch) _images.remove(path);
        rethrow;
      }
    });
  }

  @override
  void dispose() {
    epoch++;
    c.w.removeListener(sync);
    results.list.dispose();
    editTitle.dispose();
    super.dispose();
  }
}
