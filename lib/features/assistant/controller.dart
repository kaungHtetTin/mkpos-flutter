import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/network/api_client.dart';
import '../../core/network/request_id.dart';
import '../offline/offline_store.dart' show accountScope;
import '../workspace/workspace_controller.dart';

typedef AiRow = Map<String, dynamic>;
List<AiRow> rows(dynamic items) =>
    items is List ? items.whereType<AiRow>().toList() : [];
const conversations = '/ai-assistant/conversations';
final validUuid = RegExp(
  r'^[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}$',
);

class AssistantFile {
  final String name, field;
  final Uint8List bytes;
  AssistantFile(this.name, this.field, this.bytes);
  static Future<AssistantFile?> pick() async {
    const extensions = ['jpg', 'jpeg', 'png', 'webp', 'csv'];
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return null;
    final ext = file.extension?.toLowerCase();
    const invalid = ApiException(
      'Choose a JPEG, PNG, WebP image or UTF-8 CSV up to 5 MB.',
    );
    if (!extensions.contains(ext) || (await file.length() ?? 0) > 5242880) {
      throw invalid;
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > 5242880) throw invalid;
    if (ext == 'csv') {
      try {
        utf8.decode(bytes);
      } on FormatException {
        throw invalid;
      }
    }
    return AssistantFile(file.name, ext == 'csv' ? 'csv' : 'image', bytes);
  }
}

class AssistantController extends ChangeNotifier {
  final WorkspaceController w;
  final bool Function(String) can;
  final void Function(AiRow) onApplied;
  AssistantController(this.w, this.can, this.onApplied) {
    w.addListener(_scopeChanged);
    _identity = w.identity;
  }
  ApiClient get api => w.auth.api;
  bool get owner => w.auth.session?.user['role'] == 'owner';
  bool get my => w.auth.myanmar;
  String get name =>
      config[my ? 'name_my' : 'name'] ?? (my ? 'ဝိုင်းဝိုင်း' : 'Wyne Wyne');
  bool get entitled => config['subscription_access']?['allowed'] != false;
  bool get ready =>
      entitled &&
      config['enabled'] == true &&
      config['configured'] == true &&
      config['storage_ready'] == true;
  bool get busy => sending || loading || picking;
  bool get writable => ready && !busy && pending == null;
  int get limit => config['max_message_length'] ?? 4000;
  late String _identity;
  bool aiDisclosureAccepted = false;
  int generation = 0;
  bool _started = false, _visible = false, _disposed = false;
  bool loading = false, sending = false, paging = false, picking = false;
  String? id, error;
  String draft = '';
  bool prepareReport(String prompt) {
    if (busy || draft.trim().isNotEmpty || file != null || _disposed) {
      return false;
    }
    draft = prompt;
    notifyListeners();
    return true;
  }

  AssistantFile? file;
  AiRow config = {}, actions = {};
  List<AiRow> messages = [];
  AiRow? outgoing;
  int? before;
  Timer? _timer;
  int _delay = 2;
  ({String body, AssistantFile? file, String client, String thread})? _attempt;
  String? get pending => messages
      .where((r) => r['role'] == 'user' && r['status'] == 'pending')
      .firstOrNull?['client_id'];
  String get path => '$conversations/$id';
  String get _key => 'mkpos.ai.${accountScope(api, w.auth.session!)}';
  static const _storage = FlutterSecureStorage();
  Future<void> _storageQueue = Future.value();
  Future<AiRow> get(String url) async => await api.request(url) as AiRow;
  void _scopeChanged() {
    if (_identity == w.identity) return;
    _identity = w.identity;
    aiDisclosureAccepted = false;
    _started = false;
    config = {};
    _reset(null);
    notifyListeners();
    if (_visible && w.auth.session != null && !w.auth.offline) {
      unawaited(start());
    }
  }

  void _reset(String? thread) {
    generation++;
    _timer?.cancel();
    _delay = 2;
    id = thread;
    draft = '';
    file = null;
    _attempt = null;
    outgoing = null;
    messages = [];
    actions = {};

    before = null;
    error = null;
    loading = sending = paging = picking = false;
  }

  void _remember(String? thread) {
    id = thread;
    final key = _key;
    // Serialize writes so rapidly switching chats always restores the last choice.
    _storageQueue = _storageQueue.then((_) async {
      try {
        await _storage.write(key: key, value: thread);
      } catch (_) {
        /* Keep the in-memory selection. */
      }
    });
  }

  void visible(bool value) {
    if (_visible == value) return;
    _visible = value;
    if (!value) {
      _timer?.cancel();
      return;
    }
    if (!_started) {
      unawaited(start());
    } else {
      _schedule();
    }
  }

  Future<void> start() async {
    if (_started || _disposed || w.auth.session == null || w.auth.offline) {
      return;
    }
    _started = true;
    loading = true;
    notifyListeners();
    final g = generation;
    String? saved;
    try {
      await _storageQueue;
      if (g != generation) return;
      saved = await _storage.read(key: _key);
    } catch (_) {}
    if (g != generation) return;
    if (saved != null && validUuid.hasMatch(saved)) id = saved;
    loading = false;
    await refresh();
  }

  Future<void> choose(String? thread) async {
    if (busy || _disposed || thread != null && !validUuid.hasMatch(thread)) {
      return;
    }
    _reset(thread);
    _remember(thread);
    if (thread != null || config.isEmpty) {
      await refresh();
    } else {
      notifyListeners();
    }
  }

  void _merge(AiRow response, {bool replace = false, bool older = false}) {
    final all = {
      if (!replace)
        for (final m in messages) m['id']: m,
      for (final m in rows(response['items'])) m['id']: m,
    };
    messages = all.values.toList()
      ..sort((a, b) => (a['id'] as int).compareTo(b['id']));
    if (older) return;
    if (response['weekly_usage'] != null) {
      config['weekly_usage'] = response['weekly_usage'];
    }
    if (response['actions'] is AiRow) actions = response['actions'];
    if (_attempt != null &&
        messages.any(
          (m) => m['client_id'] == _attempt!.client && m['role'] == 'user',
        )) {
      _attempt = null;
      draft = '';
      file = null;
    }
  }

  Future<void> refresh() async {
    if (busy || _disposed) return;
    final g = ++generation;
    _timer?.cancel();
    paging = false;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final next = await get('/ai-assistant/config');
      if (g != generation) return;
      config = next;
      if (id != null && next['storage_ready'] == true) {
        final response = await get('$path/messages?limit=30');
        if (g != generation) return;
        _merge(response, replace: true);
        before = response['has_more'] == true ? response['next_before'] : null;
      }
    } catch (e) {
      if (g != generation) return;
      if (e is ApiException && e.status == 404 && id != null) {
        _remember(null);
        messages = [];

        actions = {};
        before = null;
      }
      error = e.toString();
    } finally {
      if (g == generation) {
        loading = false;
        _schedule();
        notifyListeners();
      }
    }
  }

  Future<void> older({bool proposals = false}) async {
    final offset = proposals ? actions['next_offset'] : before;
    if (offset == null || paging || busy || id == null) return;
    final g = generation;
    paging = true;
    error = null;
    notifyListeners();
    try {
      final data = await get(
        proposals
            ? '$path/actions?offset=$offset'
            : '$path/messages?limit=30&before=$offset',
      );
      if (g != generation) return;
      if (proposals) {
        actions = {
          ...data,
          'items': {
            for (final m in [...rows(actions['items']), ...rows(data['items'])])
              m['id']: m,
          }.values.toList(),
        };
      } else {
        _merge(data, older: true);
        before = data['has_more'] == true && data['next_before'] != offset
            ? data['next_before']
            : null;
      }
    } catch (e) {
      if (g == generation) error = e.toString();
    } finally {
      if (g == generation) {
        paging = false;
        notifyListeners();
      }
    }
  }

  Future<void> attach() async {
    if (!writable) return;
    final g = generation;
    picking = true;
    error = null;
    notifyListeners();
    try {
      final selected = await AssistantFile.pick();
      if (g == generation && selected != null) file = selected;
    } catch (e) {
      if (g == generation) error = e.toString();
    } finally {
      if (g == generation) {
        picking = false;
        notifyListeners();
      }
    }
  }

  void removeFile() {
    file = null;
    notifyListeners();
  }

  Future<void> send([AiRow? retry]) async {
    if (!writable || paging || _disposed) return;
    final body = (retry == null ? draft : retry['body'] ?? '')
        .toString()
        .trim();
    final upload = retry == null ? file : null;
    if (body.isEmpty && upload == null && retry?['attachment'] == null ||
        body.runes.length > limit) {
      return;
    }
    if (retry == null &&
        (_attempt == null ||
            _attempt!.body != body ||
            _attempt!.file != upload)) {
      _attempt = (
        body: body,
        file: upload,
        client: newRequestId(),
        thread: id ?? newRequestId(),
      );
    }
    final String client = retry?['client_id'] ?? _attempt!.client;
    final thread = id ?? _attempt!.thread;
    final g = generation;
    sending = true;
    if (retry == null) {
      draft = '';
      file = null;
    }
    error = null;
    outgoing = {
      'role': 'user',
      'body': body,
      'client_id': client,
      'created_at': DateTime.now().toIso8601String(),
      'attachment':
          retry?['attachment'] ??
          (upload == null
              ? null
              : {
                  'name': upload.name,
                  'type': upload.field,
                  'bytes': upload.bytes,
                }),
    };
    notifyListeners();
    try {
      if (id == null) {
        await api.request(conversations, method: 'POST', body: {'id': thread});
        if (g != generation) return;
        _remember(thread);
      }
      final fields = {
        'client_id': client,
        'body': body,
        'language': my ? 'my' : 'en',
        'app': 'business_mobile',
        'client_variant': 'mkpos_plus',
      };
      final url = '$path/messages';
      final result = upload == null
          ? await api.request(
              url,
              method: 'POST',
              body: fields,
              requestTimeout: const Duration(seconds: 30),
            )
          : await api.sendAssistantFile(
              url,
              upload.field,
              upload.name,
              upload.bytes,
              fields,
            );
      if (g != generation) return;
      _merge(result as AiRow);
      if (retry == null) {
        draft = '';
        file = null;
        _attempt = null;
      }
    } catch (e) {
      if (g != generation) return;
      error = e.toString();
      if (e is ApiException) {
        for (final key in ['subscription_access', 'weekly_usage']) {
          if (e.payload?[key] != null) config[key] = e.payload![key];
        }
      }
      if (retry == null) {
        draft = body;
        file = upload;
      }
      // A dropped response may still represent a saved user message.
      if (id != null &&
          (e is! ApiException ||
              e.status == null ||
              e.status! >= 500 ||
              e.status == 409)) {
        try {
          final receipt = await get('$path/messages/$client/delivery');
          if (g != generation) return;
          _merge(receipt);
          if (messages.any((m) => m['client_id'] == client)) error = null;
        } catch (_) {
          /* Retain the draft and original IDs for a deliberate retry. */
        }
      }
    } finally {
      if (g == generation) {
        outgoing = null;
        sending = false;
        _delay = 2;
        _schedule();
        notifyListeners();
      }
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!_visible ||
        pending == null ||
        loading ||
        sending ||
        _disposed ||
        !entitled) {
      return;
    }
    final client = pending!, g = generation;
    _timer = Timer(Duration(seconds: _delay), () async {
      try {
        final data = await get('$path/messages/$client/delivery');
        if (g != generation || client != pending) return;
        if (data['sent'] == false) {
          await refresh();
          return;
        }
        _merge(data);
        _delay = 2;
        error = null;
        if (data['status'] == 'failed') {
          error =
              'Wyne Wyne could not finish this reply. Retry the saved message.';
        }
      } catch (e) {
        if (g != generation) return;
        if (e is ApiException && [401, 403, 404].contains(e.status)) {
          error = e.message;
          notifyListeners();
          return;
        }
        _delay = e is ApiException && e.status == 429
            ? 60
            : (_delay * 2).clamp(2, 60);
        error = e.toString();
      }
      notifyListeners();
      _schedule();
    });
  }

  void updateReview(String kind, String oldId, AiRow result) {
    if (_disposed) return;
    if (kind == 'error-report-requests') {
      for (final m in messages) {
        final r = m['error_report_request'];
        if (r != null && r['id'].toString() == oldId) {
          r['report_id'] = result['id'];
        }
      }
    } else if (kind == 'actions') {
      actions = {
        ...actions,
        'items': [
          if (oldId != result['id']) result,
          for (final a in rows(actions['items']))
            if (a['id'] != oldId)
              a
            else if (oldId != result['id'])
              {...a, 'status': 'cancelled'}
            else
              result,
        ],
      };
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    generation++;
    _timer?.cancel();
    w.removeListener(_scopeChanged);
    super.dispose();
  }
}
