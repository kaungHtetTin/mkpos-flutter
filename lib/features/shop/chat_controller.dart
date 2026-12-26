import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/request_id.dart';
import 'customer_controller.dart';
import 'order_controller.dart';

const chatPath = '/shop-admin/chat';

class ShopChatController extends ChangeNotifier {
  final ShopOrdersController orders;
  late final inbox = BuyerResults(orders, chatPath, const {'filter': 'all'});
  late int _epoch;
  final _open = <ChatThread>[];
  final _drafts = <String, ChatDraft>{};
  OrderData? config;
  String? error;
  Future<void>? _loading;

  VoidCallback? onUnreadShortcut;
  void showUnread() {
    bulk = false;
    conversationOffset = 0;
    inbox.reset();
    inbox.filters['filter'] = 'unread';
    onUnreadShortcut?.call();
  }

  double conversationOffset = 0;
  bool bulk = false;
  final unread = ValueNotifier<int>(0);
  DateTime? _unreadCheck;
  int _unreadRevision = 0;
  Future<void> checkUnread({bool force = false}) async {
    if (!orders.enabled || config?['enabled'] == false) return;
    final now = DateTime.now();
    if (!force &&
        _unreadCheck != null &&
        now.difference(_unreadCheck!).inSeconds < 30) {
      return;
    }
    _unreadCheck = now;
    final ticket = ++_unreadRevision;
    try {
      final result = await orders.read('$chatPath/unread');
      if (ticket == _unreadRevision && result['unread_count'] is int) {
        unread.value = result['unread_count'];
      }
    } catch (_) {
      /* The inbox remains usable during badge fetch failures. */
    }
  }

  bool get enabled => orders.enabled && config?['enabled'] == true;
  bool get process => orders.can('ecommerce_process');
  bool get canBulk => enabled && process && config?['sales_ai_enabled'] == true;
  ShopChatController(this.orders) {
    orders.prepareChat = (uuid, text) {
      if (!process) return;
      final d = _drafts.putIfAbsent(uuid, ChatDraft.new);
      if (d.empty) d.text = text;
    };
    _epoch = orders.epoch;
    orders.addListener(_sync);
  }
  void _sync() {
    if (_epoch == orders.epoch) return;
    _epoch = orders.epoch;
    config = null;
    error = null;
    _loading = null;
    bulk = false;
    _open.clear();
    _drafts.clear();
    _unreadRevision++;
    _unreadCheck = null;
    unread.value = 0;
    conversationOffset = 0;
    inbox.reset();
    notifyListeners();
  }

  Future<void> configure({bool refresh = false}) {
    if (!refresh && config != null) return Future.value();
    return _loading ??= _load(_epoch);
  }

  Future<void> _load(int epoch) async {
    try {
      config = await orders.read('$chatPath/config');
      if (config?['enabled'] == false) {
        unread.value = 0;
      }
      error = null;
    } catch (e) {
      if (epoch == _epoch) error = e.toString();
    } finally {
      if (epoch == _epoch) {
        _loading = null;
        notifyListeners();
      }
    }
  }

  Future<OrderData> post(
    String path,
    OrderData body, {
    Duration? timeout,
  }) async {
    final ticket = _epoch;
    orders.guard(ticket);
    final value = await orders.w.auth.api.request(
      path,
      method: 'POST',
      body: body,
      requestTimeout: timeout,
    );
    orders.guard(ticket);
    if (value is! OrderData) throw const ApiException('Invalid chat response.');
    return value;
  }

  ChatThread? lookup(String uuid, String? key) =>
      _open.where((e) => e.uuid == uuid && e.customerKey == key).lastOrNull;
  void changed() => notifyListeners();

  // A presence notification already contains the online users. Do not reload
  // message history or the inbox when a route resubscribes on Back.
  void presence(String? id, Map event) {
    if (!enabled) return;
    if (id == null && event['customers'] is List) {
      final active = (event['customers'] as List).toSet();
      inbox.list.replaceItems([
        for (final item in inbox.list.items)
          if (item['sales_ai_channel'] == 'telegram')
            item
          else
            {...item, 'customer_active': active.contains(item['uuid'])},
      ]);
    } else if (id != null && event['customer_active'] is bool) {
      for (final thread in _open) {
        if (thread.uuid == id &&
            thread.row != null &&
            thread.row!['sales_ai_channel'] != 'telegram') {
          thread.row!['customer_active'] = event['customer_active'];
          reconcile(thread.row!);
          thread._emit();
        }
      }
    }
  }

  void detach(ChatThread thread) {
    if (!_open.remove(thread)) return;
    final draft = thread.draft;
    _drafts.remove(thread.uuid);
    if (!draft.empty && process) {
      if (_drafts.length >= 12) _drafts.remove(_drafts.keys.first);
      _drafts[thread.uuid] = draft;
    }
  }

  void reconcile(OrderData data, {OrderData? message, bool read = false}) {
    final list = inbox.list;
    final i = list.items.indexWhere((e) => e['uuid'] == data['uuid']);
    if (i < 0) return;
    final before = list.items[i];
    final row = {...before, ...data};
    if (message != null &&
        (message['id'] ?? 0) >= (before['last_message']?['id'] ?? 0)) {
      row['last_message'] = message;
    }
    if (read) row['unread'] = 0;
    final next = [...list.items];
    if (read && inbox.filters['filter'] == 'unread') {
      next.removeAt(i);
      if (list.offset > 0) list.offset--;
      if (list.total != null && list.total! > 0) list.total = list.total! - 1;
    } else {
      next[i] = row;
    }
    list.replaceItems(next);
  }

  Future<int> handoverAll() async {
    if (!canBulk || bulk) return 0;
    final epoch = _epoch;
    bulk = true;
    notifyListeners();
    try {
      final result = await post(
        '$chatPath/handoff-all',
        {},
        timeout: const Duration(minutes: 1),
      );
      await inbox.refresh();
      return result['updated_count'] ?? 0;
    } finally {
      if (epoch == _epoch) {
        bulk = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _epoch++;
    orders.removeListener(_sync);
    _unreadRevision++;
    unread.dispose();
    inbox.list.dispose();
    _open.clear();
    _drafts.clear();
    super.dispose();
  }
}

class ChatDraft {
  String text = '';
  OrderData? product;
  Uint8List? image;
  String? name, clientId;
  (String, int?, Uint8List?)? _attempt;
  bool get empty => text.trim().isEmpty && product == null && image == null;
  String get requestId {
    final attempt = (text.trim(), product?['id'] as int?, image);
    if (_attempt != attempt) {
      _attempt = attempt;
      clientId = newRequestId();
    }
    return clientId!;
  }
}

class ChatThread extends ChangeNotifier {
  final ShopChatController owner;
  final String uuid;
  final String? customerKey;
  final int epoch;
  ChatThread(this.owner, this.uuid, this.customerKey)
    : epoch = owner.orders.epoch {
    owner._open.add(this);
    draft = owner._drafts.remove(uuid) ?? ChatDraft();
  }
  late ChatDraft draft;
  final messages = <int, OrderData>{};
  OrderData? row;
  String? error, sendError;
  bool reading = false,
      working = false,
      more = false,
      failedOlder = false,
      _disposed = false,
      _pending = false;
  int _read = 0, _revision = 0;
  int? _latest;
  bool Function() visible = () => false;
  bool get active =>
      !_disposed &&
      owner.orders.epoch == epoch &&
      owner.orders.enabled &&
      (customerKey == null || owner.process);
  bool get writable => active && owner.enabled && row != null && owner.process;
  String get path => '$chatPath/$uuid';
  void _emit() {
    if (active) {
      notifyListeners();
      owner.changed();
    }
  }

  void _setThread(dynamic value) {
    if (value is! OrderData ||
        value['uuid'] != null && value['uuid'] != uuid ||
        customerKey != null && value['customer_key'] != customerKey) {
      throw const ApiException('Conversation unavailable.');
    }
    row = {...value, 'uuid': uuid};
  }

  Future<void> fetch({bool older = false}) async {
    if (!active || !owner.enabled) return;
    if (reading || working) {
      if (!older) _pending = true;
      return;
    }
    reading = true;
    final rev = _revision;
    final ids = messages.keys.toList()..sort();
    final deliveries = [
      for (final m in messages.values)
        if (m['telegram_delivery'] != null &&
            m['telegram_delivery']['status'] != 'sent')
          m['id'],
    ].take(50);
    final query = {
      if (older && ids.isNotEmpty)
        'before_id': '${ids.first}'
      else if (_latest != null)
        'after_id': '$_latest',
      if (deliveries.isNotEmpty) 'delivery_ids': deliveries.join(','),
    };
    try {
      final result = await owner.orders.read(
        '$path/messages${query.isEmpty ? '' : '?${Uri(queryParameters: query).query}'}',
      );
      if (!active) return;
      if (rev != _revision) {
        _pending = true;
        return;
      }
      _setThread(result['thread']);
      final rows = orderRows(result['items']);
      for (final r in rows) {
        messages[r['id']] = r;
      }
      for (final update in orderRows(result['delivery_updates'])) {
        final id = update['id'];
        if (messages.containsKey(id) &&
            messages[id]?['telegram_delivery']?['status'] != 'sent') {
          messages[id] = {...messages[id]!, ...update};
        }
      }
      if (older || _latest == null) {
        more =
            result['has_more'] == true &&
            rows.isNotEmpty &&
            (ids.isEmpty || rows.first['id'] < ids.first);
      } else if (result['has_more'] == true &&
          rows.isNotEmpty &&
          rows.last['id'] > _latest!) {
        _pending = true;
      }
      if (!older && rows.isNotEmpty) _latest = rows.last['id'];
      error = null;
      if (!older) {
        owner.reconcile(row!, message: rows.lastOrNull);
        unawaited(markRead());
      }
    } catch (e) {
      if (active) {
        error = e.toString();
        failedOlder = older;
      }
    } finally {
      reading = false;
      _emit();
      _drain();
    }
  }

  void _drain() {
    if (_pending && active && !working && !reading && error == null) {
      _pending = false;
      unawaited(fetch());
    }
  }

  Future<void> markRead() async {
    if (!active || row == null || !visible()) return;
    final last = messages.values
        .where((v) => v['sender'] == 'customer')
        .fold<int>(0, (id, r) => r['id'] > id ? r['id'] : id);
    if (last == 0 || last <= _read || last <= (row!['owner_read_id'] ?? 0)) {
      return;
    }
    _read = last;
    try {
      await owner.post('$path/read', {'message_id': last});
      if (active && _read == last) {
        owner.reconcile(row!, read: true);
        unawaited(owner.checkUnread(force: true));
      }
    } catch (_) {
      if (_read == last) _read = 0;
    }
  }

  Future<void> action(String command, {int? id}) async {
    if (!writable || working) return;
    final ai = row?['sales_ai'];
    if (command == 'handoff' && ai?['enabled'] != true) return;
    if (command == 'retry' &&
        messages[id]?['telegram_delivery']?['can_retry'] != true) {
      return;
    }
    working = true;
    _revision++;
    _emit();
    try {
      final result = await owner.post(
        command == 'retry'
            ? '$path/messages/$id/retry-telegram'
            : '$path/handoff',
        command == 'retry'
            ? {}
            : {
                'mode': ai['mode'] == 'ai' ? 'human' : 'ai',
                'version': ai['version'],
              },
      );
      if (!active) return;
      if (command == 'retry') {
        messages[id!] = result['message'];
      } else {
        _setThread(result['thread']);
      }
      owner.reconcile(row!, message: messages[id]);
    } finally {
      working = false;
      _emit();
      _drain();
    }
  }

  Future<bool> send() async {
    if (!writable || draft.empty || working) return false;
    working = true;
    sendError = null;
    _revision++;
    _emit();
    final body = {
      'client_id': draft.requestId,
      'body': draft.text.trim(),
      'language': owner.orders.w.auth.myanmar ? 'my' : 'en',
      if (draft.product != null) 'product_id': draft.product!['id'],
    };
    try {
      final response = draft.image == null
          ? await owner.post('$path/messages', body)
          : await owner.orders.w.auth.api.sendChatImage(
              uuid,
              draft.name!,
              draft.image!,
              body.map((k, v) => MapEntry(k, v.toString())),
            );
      if (!active) return false;
      final msg = response is OrderData ? response['message'] : null;
      if (msg is! OrderData || msg['id'] is! int) {
        throw const ApiException('Message delivery was not confirmed.');
      }
      if (response is OrderData && response['thread'] != null) {
        _setThread(response['thread']);
      }
      messages[msg['id']] = msg;
      owner.reconcile(row!, message: msg);
      draft = ChatDraft();
      return true;
    } catch (e) {
      if (active) sendError = e.toString();
      return false;
    } finally {
      working = false;
      _emit();
      _drain();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    owner.detach(this);
    super.dispose();
  }
}
