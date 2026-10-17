import 'dart:async';
import 'dart:io';

import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hiddify/vantuz/vantuz_failover.dart';
import 'package:hiddify/vantuz/vantuz_servers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class VantuzPings {
  const VantuzPings({this.results = const {}, this.running = false, this.measuredAt});

  /// Server index → connect time in ms; -1 when the server did not answer.
  final Map<int, int> results;
  final bool running;
  final DateTime? measuredAt;

  int? of(int index) => results[index];
}

/// Pings each server straight from the device (TLS handshake, or TCP connect for plain servers). It needs no
/// tunnel, so it works before connecting and is not skewed by the server currently in use
/// (the app's own sockets bypass the VPN on Android and the system proxy on desktop).
final vantuzPingProvider = NotifierProvider<VantuzPinger, VantuzPings>(VantuzPinger.new);

class VantuzPinger extends Notifier<VantuzPings> with InfraLogger {
  static const _timeout = Duration(seconds: 3);
  static const _attempts = 2;
  static const _parallel = 8;

  @override
  VantuzPings build() => const VantuzPings();

  /// Pings again only when the last results are older than [maxAge].
  Future<void> pingIfStale({Duration maxAge = const Duration(minutes: 1)}) async {
    final at = state.measuredAt;
    if (at == null || DateTime.now().difference(at) > maxAge) await pingAll();
  }

  Future<void> pingAll() async {
    if (state.running) return;
    final servers = ref.read(vantuzFailoverProvider).servers.where((s) => s.host != null && s.port != null).toList();
    state = VantuzPings(results: state.results, running: true, measuredAt: state.measuredAt);
    final results = <int, int>{};
    try {
      final queue = [...servers];
      Future<void> worker() async {
        while (queue.isNotEmpty) {
          final server = queue.removeLast();
          results[server.index] = await _ping(server);
          state = VantuzPings(results: {...state.results, ...results}, running: true, measuredAt: state.measuredAt);
        }
      }

      await Future.wait([for (var i = 0; i < _parallel; i++) worker()]);
    } finally {
      state = VantuzPings(results: {...state.results, ...results}, measuredAt: DateTime.now());
    }
  }

  /// Best of a few tries. TLS and Reality servers are timed by their TLS handshake: only the
  /// real server can answer it, so a local TUN of another VPN cannot fake an instant reply
  /// the way it fakes a bare TCP connect. DNS is resolved first and does not count.
  Future<int> _ping(VantuzServer server) async {
    try {
      final addresses = await InternetAddress.lookup(server.host!).timeout(_timeout);
      if (addresses.isEmpty) return -1;
      final address = addresses.firstWhere((a) => a.type == InternetAddressType.IPv4, orElse: () => addresses.first);
      int? best;
      for (var i = 0; i < _attempts; i++) {
        final ms = await _once(address, server.port!, server.sni);
        if (ms != null) best = best == null || ms < best ? ms : best;
      }
      return best ?? -1;
    } catch (e) {
      loggy.debug('ping ${server.title} failed', e);
      return -1;
    }
  }

  Future<int?> _once(InternetAddress address, int port, String? sni) async {
    Socket? socket;
    try {
      final connectWatch = Stopwatch()..start();
      socket = await Socket.connect(address, port, timeout: _timeout);
      connectWatch.stop();
      if (sni == null) return connectWatch.elapsedMilliseconds < 1 ? 1 : connectWatch.elapsedMilliseconds;
      final handshake = Stopwatch()..start();
      final secure = await SecureSocket.secure(
        socket,
        host: sni,
        onBadCertificate: (_) => true, // only the timing matters here
      ).timeout(_timeout);
      handshake.stop();
      secure.destroy();
      socket = null;
      return handshake.elapsedMilliseconds < 1 ? 1 : handshake.elapsedMilliseconds;
    } catch (_) {
      return null;
    } finally {
      socket?.destroy();
    }
  }
}
