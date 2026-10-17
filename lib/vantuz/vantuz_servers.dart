import 'package:hiddify/vantuz/vantuz_config.dart';

enum VantuzServerKind { primary, whitelist, regular }

/// One server as the app shows it: a country flag and a plain name instead of the provider's label.
class VantuzServer {
  const VantuzServer({
    required this.index,
    required this.flag,
    required this.title,
    required this.kind,
    this.host,
    this.port,
    this.sni,
    this.tag,
    this.delay = 0,
  });

  /// Position of the link in the Vantuz profile; the core names the outbound `<name> § <index>`.
  final int index;
  final String flag;
  final String title;
  final VantuzServerKind kind;

  /// Where the server listens; the ping connects here directly, without the tunnel.
  final String? host;
  final int? port;

  /// TLS server name for TLS / Reality servers; the ping then times a real handshake.
  final String? sni;

  /// The core's outbound tag, known only while connected.
  final String? tag;
  final int delay;

  VantuzServer withLive(String tag, int delay) =>
      VantuzServer(index: index, flag: flag, title: title, kind: kind, host: host, port: port, sni: sni, tag: tag, delay: delay);
}

abstract class VantuzServers {
  static final _flag = RegExp(r'[\u{1F1E6}-\u{1F1FF}]{2}', unicode: true);
  static final _tagIndex = RegExp(r'§\s*(\d+)\s*$');

  /// The index the core appended to an outbound tag, or null for groups and foreign tags.
  static int? indexOfTag(String tag) => int.tryParse(_tagIndex.firstMatch(tag)?.group(1) ?? '');

  /// Builds the list from the profile content: the primary link first, then the subscription.
  static List<VantuzServer> fromProfileContent(String content) {
    final links = content.split('\n').map((l) => l.trim()).where((l) => l.contains('://')).toList();
    final raw = <({int index, String name, bool usable, String? host, int? port, String? sni})>[];
    for (var i = 0; i < links.length; i++) {
      final uri = Uri.tryParse(links[i]);
      final name = uri == null ? '' : Uri.decodeComponent(uri.fragment);
      // The core skips transports it cannot run (KCP), so they are hidden here too.
      final usable = uri != null && uri.queryParameters['type'] != 'kcp';
      final host = uri == null || uri.host.isEmpty ? null : uri.host;
      final port = uri == null || !uri.hasPort ? null : uri.port;
      final q = uri?.queryParameters ?? const {};
      final tls = q['security'] == 'tls' || q['security'] == 'reality';
      final sni = !tls ? null : (q['sni']?.isNotEmpty ?? false) ? q['sni'] : (q['host']?.isNotEmpty ?? false) ? q['host'] : host;
      raw.add((index: i, name: name, usable: usable, host: host, port: port, sni: sni));
    }
    return _label([
      for (final r in raw)
        if (r.usable) (index: r.index, name: r.name, host: r.host, port: r.port, sni: r.sni),
    ]);
  }

  static List<VantuzServer> _label(List<({int index, String name, String? host, int? port, String? sni})> items) {
    final counts = <String, int>{};
    VantuzServerKind kindOf(int index, String name) => index == 0 || name.contains(VantuzConfig.primaryTagMarker)
        ? VantuzServerKind.primary
        : name.contains('Обход')
        ? VantuzServerKind.whitelist
        : VantuzServerKind.regular;
    String flagOf(String name) => _flag.firstMatch(name)?.group(0) ?? '🌐';
    for (final it in items) {
      final key = '${flagOf(it.name)}${kindOf(it.index, it.name)}';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final seen = <String, int>{};
    return [
      for (final it in items)
        () {
          final kind = kindOf(it.index, it.name);
          final flag = flagOf(it.name);
          final key = '$flag$kind';
          final n = seen[key] = (seen[key] ?? 0) + 1;
          final base = switch (kind) {
            VantuzServerKind.primary => VantuzConfig.primaryDisplayName,
            VantuzServerKind.whitelist => 'Белый список',
            VantuzServerKind.regular => 'Не белый список',
          };
          final title = (counts[key] ?? 1) > 1 && kind != VantuzServerKind.primary ? '$base · $n' : base;
          return VantuzServer(index: it.index, flag: flag, title: title, kind: kind, host: it.host, port: it.port, sni: it.sni);
        }(),
    ];
  }
}
