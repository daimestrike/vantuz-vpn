import 'dart:async';
import 'dart:convert';

import 'package:hiddify/core/http_client/http_client_provider.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/profile/data/profile_data_mapper.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:hiddify/vantuz/vantuz_config.dart';
import 'package:hiddify/vantuz/vantuz_failover.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Keeps one local profile, "Vantuz VPN", holding the primary server first and the
/// subscription's servers after it. The servers are stored in the profile itself, so
/// the backups keep working when the subscription host is unreachable.
enum VantuzRefreshResult { updated, unchanged, failed }

final vantuzProfileSyncProvider = Provider<VantuzProfileSync>((ref) {
  final sync = VantuzProfileSync(ref);
  ref.onDispose(sync.dispose);
  return sync;
});

class VantuzProfileSync with InfraLogger {
  VantuzProfileSync(this._ref);

  final Ref _ref;
  Timer? _timer;

  /// The content last written to the profile; the server picker reads it too.
  static const storedContentKey = 'vantuz_profile_content';
  static const updatedAtKey = 'vantuz_subscription_updated_at';

  /// Makes sure the profile exists right away, then refreshes the backups in the background.
  Future<void> start() async {
    final existing = await _findProfile();
    if (existing == null) {
      loggy.info('creating the Vantuz profile with the primary server only');
      await _write(null, _buildContent(const []));
    } else {
      final repo = await _ref.read(profileRepositoryProvider.future);
      if (!existing.active) await repo.setAsActive(existing.id).run();
    }
    unawaited(refresh());
    _timer ??= Timer.periodic(VantuzConfig.subscriptionRefresh, (_) => refresh());
  }

  /// Downloads the subscription again. Rewriting the active profile reconnects the
  /// tunnel, so the profile is only rewritten when the server list really changed.
  Future<VantuzRefreshResult> refresh() async {
    try {
      final servers = await _fetchSubscription();
      if (servers.isEmpty) {
        loggy.warning('subscription returned no servers, keeping the stored ones');
        return VantuzRefreshResult.failed;
      }
      final prefs = _ref.read(sharedPreferencesProvider).requireValue;
      await prefs.setInt(updatedAtKey, DateTime.now().millisecondsSinceEpoch);
      final content = _buildContent(servers);
      if (content == prefs.getString(storedContentKey)) return VantuzRefreshResult.unchanged;
      if (!await _write(await _findProfile(), content)) return VantuzRefreshResult.failed;
      loggy.info('backup servers updated: ${servers.length}');
      return VantuzRefreshResult.updated;
    } catch (e, st) {
      loggy.warning('subscription refresh failed, keeping the stored servers', e, st);
      return VantuzRefreshResult.failed;
    }
  }

  /// When the subscription was last downloaded successfully.
  DateTime? get updatedAt {
    final ms = _ref.read(sharedPreferencesProvider).requireValue.getInt(updatedAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  void dispose() => _timer?.cancel();

  Future<ProfileEntity?> _findProfile() async {
    final entry = await _ref.read(profileDataSourceProvider).getByName(VantuzConfig.profileTitle);
    return entry?.toEntity();
  }

  Future<List<String>> _fetchSubscription() async {
    final client = _ref.read(httpClientProvider);
    final response = await client.get<String>(VantuzConfig.subscriptionUrl);
    final body = (response.data ?? '').trim();
    var text = body;
    if (!body.contains('://')) {
      final normalized = body.replaceAll(RegExp(r'\s'), '');
      text = utf8.decode(base64.decode(base64.normalize(normalized)), allowMalformed: true);
    }
    return text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.contains('://') && !line.contains(VantuzConfig.primaryTagMarker))
        .toList();
  }

  String _buildContent(List<String> backups) => [
    '#profile-title: ${VantuzConfig.profileTitle}',
    VantuzConfig.primaryLink,
    ...backups,
  ].join('\n');

  Future<bool> _write(ProfileEntity? profile, String content) async {
    final repo = await _ref.read(profileRepositoryProvider.future);
    final result = profile == null
        ? await repo.addLocal(content).run()
        : await repo.offlineUpdate(profile, content).run();
    final ok = result.match((err) {
      loggy.warning('could not save the Vantuz profile', err);
      return false;
    }, (_) => true);
    if (ok) await _ref.read(sharedPreferencesProvider).requireValue.setString(storedContentKey, content);
    if (ok) _ref.read(vantuzFailoverProvider.notifier).refreshServers();
    return ok;
  }
}
