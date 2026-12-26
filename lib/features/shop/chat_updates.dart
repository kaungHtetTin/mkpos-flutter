import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'chat_controller.dart';

/// Subscribe only while this page is in front. Reauthorize each reconnect
/// because server channel tokens are short-lived.
mixin ChatUpdates<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  ShopChatController get chat;
  String? get threadId;
  Future<void> updateChat();
  io.Socket? _socket;
  Timer? _timer, _typing, _peer, _refresh;
  int _generation = 0, _ticks = 0, _failures = 0;
  bool _active = false, _connecting = false, _resumed = true, typing = false;
  DateTime? _sent;
  bool get visible => mounted && _active && _resumed;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!visible || !chat.enabled) return;
      _ticks++;
      if (_socket?.connected != true) {
        if (_ticks.isEven) unawaited(updateChat());
        if (_ticks % (1 << _failures.clamp(0, 4)) == 0) _connect();
      } else if (_ticks % 12 == 0) {
        unawaited(updateChat());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true;
    if (active != _active) {
      _active = active;
      if (active) {
        _connect();
      } else {
        _close();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (visible) {
      _connect();
      unawaited(updateChat());
    } else {
      _close();
    }
  }

  void ready() {
    if (visible) _connect();
  }

  Future<void> _connect() async {
    final config = chat.config;
    if (!visible ||
        !chat.enabled ||
        _socket != null ||
        _connecting ||
        config == null ||
        config['realtime_enabled'] != true) {
      return;
    }
    final channel = threadId == null
        ? config['channel']
        : 'private-shop.chat.thread.$threadId';
    if (channel == null) return;
    final ticket = ++_generation;
    _connecting = true;
    try {
      final uri = Uri(
        scheme: config['scheme'],
        host: config['host'],
        port: config['port'],
      );
      if (uri.scheme != 'https' || uri.host.isEmpty) {
        return;
      }
      final auth = await chat.post('$chatPath/auth', {'channel_name': channel});
      if (!visible || ticket != _generation || auth['token'] is! String) return;
      final socket = _socket = io.io(uri.toString(), {
        'path': config['path'] ?? '/socket.io',
        'transports': ['websocket'],
        'autoConnect': false,
        'forceNew': true,
        'reconnection': false,
        'auth': {'token': auth['token']},
      });
      void failed(dynamic _) {
        if (ticket != _generation) return;
        _failures++;
        final showTyping = typing;
        _close();
        if (mounted && showTyping) setState(() {});
      }

      socket.onConnect((_) {
        _failures = 0;
        socket.emit('chat.activity', visible);
      });
      socket.onDisconnect(failed);
      socket.onConnectError(failed);
      socket.on('chat.presence', (data) {
        if (visible && data is Map) chat.presence(threadId, data);
      });
      socket.on('chat.changed', (_) {
        if (!visible || _refresh?.isActive == true) return;
        _refresh = Timer(const Duration(milliseconds: 220), () {
          if (visible) updateChat();
        });
      });
      if (threadId != null) {
        socket.on('chat.typing', (data) {
          if (!visible ||
              data is! Map ||
              data['thread'] != threadId ||
              data['sender'] != 'customer') {
            return;
          }
          _peer?.cancel();
          setState(() => typing = data['typing'] == true);
          _peer = Timer(const Duration(seconds: 6), () {
            if (mounted) setState(() => typing = false);
          });
        });
      }
      socket.connect();
    } catch (_) {
      if (ticket == _generation) {
        _failures++;
        _close();
      }
    } finally {
      if (ticket == _generation) _connecting = false;
    }
  }

  void sendTyping(bool value) {
    _typing?.cancel();
    if (_socket?.connected != true) return;
    final now = DateTime.now();
    if (!value || _sent == null || now.difference(_sent!).inSeconds >= 1) {
      _sent = value ? now : null;
      _socket!.emit('chat.typing', value);
    }
    if (value) {
      _typing = Timer(const Duration(seconds: 3), () => sendTyping(false));
    }
  }

  void _close() {
    _generation++;
    _connecting = false;
    _refresh?.cancel();
    _peer?.cancel();
    _typing?.cancel();
    if (_socket?.connected == true) {
      if (threadId != null) _socket!.emit('chat.typing', false);
      _socket!.emit('chat.activity', false);
    }
    _socket?.dispose();
    _socket = null;
    typing = false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _close();
    super.dispose();
  }
}
