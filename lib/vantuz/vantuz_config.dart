/// Personal Vantuz VPN setup. These are private keys: keep this repository private.
abstract class VantuzConfig {
  /// The main server. The client always prefers it and comes back to it once it works again.
  static const primaryLink =
      'vless://d1d0c309-68b8-4fb6-8c5e-63afbab39e8b@94.131.48.43:443'
      '?encryption=none&security=reality&sni=ads.x5.ru&fp=chrome'
      '&pbk=HPkZ_pN6MqedZIfFN4uf3-Ug3TSFYFADax4koqA1DUQ&sid=abcd1234'
      '&type=xhttp&path=%2F&mode=auto'
      '#%F0%9F%87%AA%F0%9F%87%B8%20Vantuz-ES-RU-9%20Gazpacho';

  /// Matches the primary server's outbound tag; the core may decorate the tag around it.
  static const primaryTagMarker = 'Vantuz-ES-RU-9';
  static const primaryDisplayName = 'Vantuz VPN Испания';

  /// Backup servers, used automatically when the primary one is blocked (e.g. by whitelists).
  static const subscriptionUrl = 'https://sub.frdmhere.com/sub/JPVx4w6G2fff7VBX';

  static const profileTitle = 'Vantuz VPN';

  /// Name shown inside the app and for the automatic mode.
  static const insideTitle = 'Vantuz VPN PRO MAX';
  static const autoModeName = 'PRO MAX (авто)';

  /// "Написать Ивану" opens a chat with this Telegram account.
  static const telegramUser = 'daimee';

  /// How often the backup list is refreshed while the app runs.
  static const subscriptionRefresh = Duration(hours: 6);

  /// How often the primary server is probed.
  static const probeInterval = Duration(seconds: 10);

  /// Failed probes in a row before switching to a backup server.
  static const failuresBeforeFailover = 2;

  /// Good probes in a row before returning to the primary server.
  static const successesBeforeReturn = 3;
}
