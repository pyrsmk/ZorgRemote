import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'protocol.dart';

abstract interface class ZorgConnection {
  Stream<Frame> get frames;

  void send(Frame frame);

  Future<void> close();
}

typedef Connect = Future<ZorgConnection> Function(Pairing pairing);

class WebSocketConnection implements ZorgConnection {
  WebSocketConnection._(this._socket);

  static Future<ZorgConnection> connect(Pairing pairing) async {
    final socket = await WebSocket.connect(pairing.uri.toString())
        .timeout(const Duration(seconds: 10));
    return WebSocketConnection._(socket);
  }

  final WebSocket _socket;

  @override
  late final Stream<Frame> frames = _socket.expand(_decode);

  @override
  void send(Frame frame) => _socket.add(jsonEncode(frame));

  @override
  Future<void> close() => _socket.close();

  static Iterable<Frame> _decode(Object? message) sync* {
    if (message is! String) return;
    try {
      if (jsonDecode(message) case final Frame frame) yield frame;
    } on FormatException {
      return;
    }
  }
}

const _pairingKey = 'pairing';

Future<Pairing?> loadPairing() async {
  final saved = (await SharedPreferences.getInstance()).getString(_pairingKey);
  return saved == null ? null : Pairing.fromJson(jsonDecode(saved));
}

Future<void> savePairing(Pairing? pairing) async {
  final preferences = await SharedPreferences.getInstance();
  if (pairing == null) {
    await preferences.remove(_pairingKey);
  } else {
    await preferences.setString(_pairingKey, jsonEncode(pairing.toJson()));
  }
}
