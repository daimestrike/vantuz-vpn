import 'dart:async';

import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hiddify/vantuz/vantuz_config.dart';
import 'package:hiddify/vantuz/vantuz_profile_sync.dart';
import 'package:hiddify/vantuz/vantuz_servers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The core's selector and its lowest-delay group (see hiddify-core v2/config/builder.go).
const _selectorTag = 'select';
const _bestBackupTag = 'lowest';

enum VantuzRoute { off, primary, backup, manual }

class VantuzStatus {
  const VantuzStatus({
    this.route = VantuzRoute.off,
    this.current,
    this.servers = const [],
    this.manualIndex,
  });

  final VantuzRoute route;

  /// The server traffic goes through right now (for the backup group: the one it picked).
  final VantuzServer? current;

  /// Every server of the profile, with live tags and pings while connected.
  final List<VantuzServer> servers;

  /// The server the user pinned, or null for automatic mode.
  final int? manualIndex;
}

/// Auto mode keeps traffic on the primary server, moves it to the fastest working backup
/// when the primary stops answering (e.g. mobile whitelists), and moves it back once the
/// primary answers again. A server picked by hand stays until "Авто" is chosen again.
final vantuzFailoverProvider = NotifierProvider<VantuzFailover, VantuzStatus>(VantuzFailover.new);

class VantuzFailover extends Notifier<VantuzStatus> with InfraLogger {
  static const _manualKey = 'vantuz_manual_server';

  StreamSubscription<dynamic>? _groupSub;
  Timer? _probe;
  OutboundGroup? _group;
  bool _applied = false;
  int _failures = 0;
  int _successes = 0;

  @override
  VantuzStatus build() {
    ref.onDispose(_stop);
    ref.listen<bool>(serviceRunningProvider, (_, running) => running ? _start() : _stop());
    return VantuzStatus(servers: _profileServers(), manualIndex: _readManual());
  }

  /// Pins a server, or goes back to automatic mode with null.
  Future<void> choose(int? index) async {
    final prefs = ref.read(sharedPreferencesProvider).requireValue;
    if (index == null) {
      await prefs.remove(_manualKey);
    } else {
      await prefs.setInt(_manualKey, index);
    }
    _failures = 0;
    _successes = 0;
    _applied = false;
    if (_group != null) {
      _apply();
    } else {
      state = VantuzStatus(servers: _profileServers(), manualIndex: index);
    }
  }

  /// Rereads the server list after the profile changed.
  void refreshServers() {
    if (_group == null) state = VantuzStatus(servers: _profileServers(), manualIndex: _readManual());
  }

  int? _readManual() => ref.read(sharedPreferencesProvider).requireValue.getInt(_manualKey);

  List<VantuzServer> _profileServers() {
    final content = ref.read(sharedPreferencesProvider).requireValue.getString(VantuzProfileSync.storedContentKey);
    return VantuzServers.fromProfileContent(content ?? VantuzConfig.primaryLink);
  }

  void _start() {
    _stop();
    loggy.info('tunnel up, watching the servers');
    _groupSub = ref.read(proxyRepositoryProvider).watchProxies().listen((event) {
      event.match((err) => loggy.debug('group stream error', err), _onGroup);
    }, onError: (Object e) => loggy.debug('group stream failed', e));
    _probe = Timer.periodic(VantuzConfig.probeInterval, (_) => _tick());
  }

  void _stop() {
    _groupSub?.cancel();
    _groupSub = null;
    _probe?.cancel();
    _probe = null;
    _group = null;
    _applied = false;
    _failures = 0;
    _successes = 0;
    state = VantuzStatus(servers: _profileServers(), manualIndex: _readManual());
  }

  Iterable<OutboundInfo> get _outbounds => _group?.items.where((i) => !i.isGroup) ?? const [];

  OutboundInfo? _byIndex(int index) => _outbounds.where((i) => VantuzServers.indexOfTag(i.tag) == index).firstOrNull;

  OutboundInfo? get _primary =>
      _outbounds.where((i) => i.tag.contains(VantuzConfig.primaryTagMarker)).firstOrNull ?? _byIndex(0);

  void _onGroup(OutboundGroup? group) {
    if (group == null || group.tag != _selectorTag) return;
    _group = group;
    // The core starts on its round-robin group; put traffic where the mode says, once.
    if (!_applied) _apply();
    _publish();
  }

  /// Selects the pinned server, or the primary one in auto mode.
  void _apply() {
    final manual = _readManual();
    final target = manual != null ? _byIndex(manual) : null;
    final tag = target?.tag ?? _primary?.tag;
    if (tag == null) return;
    _applied = true;
    if (_group?.selected != tag) unawaited(_select(tag));
    _publish();
  }

  void _publish() {
    final group = _group;
    if (group == null) return;
    final manual = _readManual();
    final live = {for (final o in _outbounds) VantuzServers.indexOfTag(o.tag): o};
    final servers = [
      for (final s in _profileServers())
        if (live[s.index] case final o?) s.withLive(o.tag, o.urlTestDelay),
    ];

    VantuzServer? serverFor(String tag) {
      final index = VantuzServers.indexOfTag(tag);
      return servers.where((s) => s.index == index).firstOrNull;
    }

    final selected = group.selected;
    final VantuzRoute route;
    VantuzServer? current;
    if (selected == _bestBackupTag) {
      route = VantuzRoute.backup;
      final picked = group.items.where((i) => i.tag == _bestBackupTag).firstOrNull?.groupSelectedTag ?? '';
      current = serverFor(picked);
    } else {
      current = serverFor(selected);
      route = manual != null
          ? VantuzRoute.manual
          : current?.kind == VantuzServerKind.primary
          ? VantuzRoute.primary
          : VantuzRoute.backup;
    }
    state = VantuzStatus(route: route, current: current, servers: servers, manualIndex: manual);
  }

  Future<void> _tick() async {
    if (_readManual() != null) return; // a pinned server is left alone
    final probed = _primary;
    if (probed == null) return;

    // Probe the primary even while on a backup, so the way back is noticed. The result
    // arrives through the group stream, so the decision uses the latest group it sent.
    await ref.read(proxyRepositoryProvider).urlTest(probed.tag).run();

    final group = _group;
    final primary = _primary;
    if (group == null || primary == null) return;
    // A probe that got no answer leaves the delay at 0, so 0 counts as a failure too.
    final ok = ConnectionConst.isValidDelay(primary.urlTestDelay);
    final onPrimary = group.selected == primary.tag;

    if (onPrimary) {
      _failures = ok ? 0 : _failures + 1;
      if (_failures >= VantuzConfig.failuresBeforeFailover) {
        loggy.warning('primary server is not answering, switching to the best backup');
        _failures = 0;
        _successes = 0;
        await _select(_bestBackupTag);
      }
    } else {
      _successes = ok ? _successes + 1 : 0;
      if (_successes >= VantuzConfig.successesBeforeReturn) {
        loggy.info('primary server answers again, switching back');
        _successes = 0;
        _failures = 0;
        await _select(primary.tag);
      }
    }
  }

  Future<void> _select(String tag) async {
    await ref
        .read(proxyRepositoryProvider)
        .selectProxy(_selectorTag, tag)
        .match((err) => loggy.warning('could not select [$tag]', err), (_) => loggy.info('selected [$tag]'))
        .run();
  }
}
