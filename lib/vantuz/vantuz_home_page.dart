import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/features/connection/model/connection_status.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/utils/platform_utils.dart';
import 'package:hiddify/vantuz/vantuz_animations.dart';
import 'package:hiddify/vantuz/vantuz_background.dart';
import 'package:hiddify/vantuz/vantuz_config.dart';
import 'package:hiddify/vantuz/vantuz_failover.dart';
import 'package:hiddify/vantuz/vantuz_ping.dart';
import 'package:hiddify/vantuz/vantuz_profile_sync.dart';
import 'package:hiddify/vantuz/vantuz_servers.dart';
import 'package:hiddify/vantuz/vantuz_spain_facts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

enum _Phase { idle, connecting, connected, disconnecting, failed }

_Phase _phaseOf(AsyncValue<ConnectionStatus> status) => switch (status) {
  AsyncError() => _Phase.failed,
  AsyncValue(valueOrNull: Disconnected(connectionFailure: _?)) => _Phase.failed,
  AsyncValue(valueOrNull: Connecting()) => _Phase.connecting,
  AsyncValue(valueOrNull: Connected()) => _Phase.connected,
  AsyncValue(valueOrNull: Disconnecting()) => _Phase.disconnecting,
  _ => _Phase.idle,
};

abstract class _Palette {
  static const base = Color(0xFF07070F);
  static const indigo = Color(0xFF5B5BF7);
  static const green = Color(0xFF34D399);
  static const amber = Color(0xFFFBBF24);
  static const red = Color(0xFFF87171);
  static const telegram = Color(0xFF2AABEE);
}

/// The whole app: one button, the current server, and a way to reach Ivan.
class VantuzHomePage extends HookConsumerWidget {
  const VantuzHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectionNotifierProvider);
    final vantuz = ref.watch(vantuzFailoverProvider);
    final pings = ref.watch(vantuzPingProvider);
    final phase = _phaseOf(status);

    // Ping once on open, so the servers show their numbers without a tap.
    useEffect(() {
      Future.microtask(() => ref.read(vantuzPingProvider.notifier).pingIfStale());
      return null;
    }, const []);

    void onTap() => ref.read(connectionNotifierProvider.notifier).toggleConnection();

    final canTap = phase == _Phase.idle || phase == _Phase.failed || phase == _Phase.connected;
    // The Spanish server, whether auto mode chose it or the user did.
    final onPrimary = phase == _Phase.connected && vantuz.current?.kind == VantuzServerKind.primary;
    final onWhitelist = phase == _Phase.connected && vantuz.current?.kind == VantuzServerKind.whitelist;
    final accent = switch (phase) {
      _Phase.connected => onPrimary ? _Palette.green : _Palette.amber,
      _Phase.failed => _Palette.red,
      _ => _Palette.indigo,
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: _Palette.base,
        body: Stack(
          fit: StackFit.expand,
          children: [
            VantuzBackground(
              accent: accent,
              mood: switch (phase) {
                _Phase.connecting => VantuzMood.connecting,
                _Phase.connected when onPrimary => VantuzMood.spain,
                _Phase.connected => VantuzMood.connected,
                _Phase.failed => VantuzMood.failed,
                _ => VantuzMood.idle,
              },
            ),
            SafeArea(
              child: Padding(
                // Room for the macOS traffic lights over the hidden title bar.
                padding: EdgeInsets.fromLTRB(24, PlatformUtils.isMacOS ? 36 : 20, 24, 20),
                child: Column(
                  children: [
                    const _Header(),
                    const Spacer(flex: 3),
                    _PowerButton(
                      phase: phase,
                      accent: accent,
                      showFlag: onPrimary,
                      showRknFight: onWhitelist,
                      onTap: canTap ? onTap : null,
                    ),
                    const SizedBox(height: 28),
                    _StatusText(phase: phase, route: vantuz.route, whitelist: onWhitelist, spain: onPrimary),
                    const SizedBox(height: 18),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: _ServerPill(
                        phase: phase,
                        status: vantuz,
                        pings: pings,
                        accent: accent,
                        onTap: () => _showServerPicker(context, ref),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _PingButton(withLabel: true),
                        SizedBox(width: 10),
                        _RefreshButton(withLabel: true),
                      ],
                    ),
                    const Spacer(flex: 4),
                    const _TelegramButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SvgPicture.asset('assets/images/logo.svg', height: 26),
        const SizedBox(width: 10),
        const Text(
          VantuzConfig.insideTitle,
          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -.2),
        ),
      ],
    );
  }
}

class _PowerButton extends HookWidget {
  const _PowerButton({
    required this.phase,
    required this.accent,
    required this.showFlag,
    required this.showRknFight,
    required this.onTap,
  });

  final _Phase phase;
  final Color accent;
  final bool showFlag;
  final bool showRknFight;
  final VoidCallback? onTap;

  static const _size = 196.0;

  @override
  Widget build(BuildContext context) {
    final spin = useAnimationController(duration: const Duration(milliseconds: 1400));
    final busy = phase == _Phase.connecting || phase == _Phase.disconnecting;
    useEffect(() {
      busy ? spin.repeat() : spin.stop();
      return null;
    }, [busy]);
    final pressed = useState(false);
    final on = phase == _Phase.connected;

    final kind = switch (phase) {
      _Phase.connecting => 'plunger',
      _Phase.connected when showFlag => 'flag',
      _Phase.connected when showRknFight => 'rkn',
      _ => 'power',
    };
    // A fresh key on every change: AnimatedSwitcher asserts on duplicate keys when the
    // state flips back before the previous transition has finished.
    final generation = useRef(0);
    final lastKind = useRef(kind);
    if (lastKind.value != kind) {
      lastKind.value = kind;
      generation.value++;
    }
    final key = ValueKey('$kind#${generation.value}');
    final Widget face = switch (kind) {
      'plunger' => PlungerPump(key: key, size: 132),
      'flag' => WavingSpainFlag(key: key, width: 128),
      'rkn' => PlungerVsRkn(key: key, size: 140),
      _ => Icon(
        key: key,
        Icons.power_settings_new_rounded,
        size: 72,
        color: Colors.white.withValues(alpha: on ? 1 : .85),
        shadows: [Shadow(color: accent.withValues(alpha: .8), blurRadius: on ? 24 : 8)],
      ),
    };

    return GestureDetector(
      onTapDown: onTap == null ? null : (_) => pressed.value = true,
      onTapCancel: () => pressed.value = false,
      onTapUp: (_) => pressed.value = false,
      onTap: onTap,
      child: MouseRegion(
        cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: AnimatedScale(
          scale: pressed.value ? .95 : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: SizedBox.square(
            dimension: _size + 40,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Outer glow
                AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  width: _size + 40,
                  height: _size + 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: on ? .55 : .18),
                        blurRadius: on ? 70 : 40,
                        spreadRadius: on ? 6 : 0,
                      ),
                    ],
                  ),
                ),
                // Progress ring while switching
                AnimatedOpacity(
                  opacity: busy ? 1 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: RotationTransition(
                    turns: spin,
                    child: Container(
                      width: _size + 18,
                      height: _size + 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(colors: [accent.withValues(alpha: 0), accent, accent.withValues(alpha: 0)]),
                      ),
                    ),
                  ),
                ),
                // Frosted glass disc
                ClipOval(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      width: _size,
                      height: _size,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: on
                              ? [accent.withValues(alpha: .55), accent.withValues(alpha: .18)]
                              : [Colors.white.withValues(alpha: .16), Colors.white.withValues(alpha: .04)],
                        ),
                        border: Border.all(color: Colors.white.withValues(alpha: on ? .45 : .22), width: 1.2),
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        transitionBuilder: (child, animation) => ScaleTransition(
                          scale: Tween(begin: .8, end: 1.0).animate(animation),
                          child: FadeTransition(opacity: animation, child: child),
                        ),
                        child: face,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusText extends HookWidget {
  const _StatusText({required this.phase, required this.route, required this.whitelist, required this.spain});

  final _Phase phase;
  final VantuzRoute route;
  final bool whitelist;
  final bool spain;

  static const _pumping = [
    'Прочищаю интернет…',
    'Пробиваю засор в блокировках…',
    'Вжух-вжух…',
    'Ещё пара качков…',
  ];

  @override
  Widget build(BuildContext context) {
    // One counter drives both rotations: the pumping lines and the Spain facts.
    final tick = useState(0);
    final rotating = phase == _Phase.connecting || spain;
    useEffect(() {
      if (!rotating) return null;
      tick.value = 0;
      final period = spain ? const Duration(seconds: 7) : const Duration(milliseconds: 1400);
      final timer = Timer.periodic(period, (_) => tick.value++);
      return timer.cancel;
    }, [rotating, spain]);

    final (title, subtitle) = switch (phase) {
      _Phase.idle => ('Отключено', 'Нажми, чтобы подключиться'),
      _Phase.connecting => ('Подключаюсь', _pumping[tick.value % _pumping.length]),
      _Phase.connected when spain => (
        SpainFacts.titles[tick.value % SpainFacts.titles.length],
        SpainFacts.facts[tick.value % SpainFacts.facts.length],
      ),
      _Phase.connected when whitelist => ('Защищено', 'Белый список? Вантуз уже бьёт РКН'),
      _Phase.connected => switch (route) {
        VantuzRoute.manual => ('Защищено', 'Сервер выбран вручную'),
        _ => ('Защищено', 'Vantuz VPN Испания недоступен — работаю через резервный'),
      },
      _Phase.disconnecting => ('Отключаюсь…', 'Убираю вантуз на место'),
      _Phase.failed => ('Не удалось подключиться', 'Нажми, чтобы попробовать ещё раз'),
    };

    // Unique keys per change: AnimatedSwitcher asserts on a key that comes back mid-fade.
    final generation = useRef(0);
    final last = useRef('');
    if (last.value != '$title|$subtitle') {
      last.value = '$title|$subtitle';
      generation.value++;
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
      child: Column(
        key: ValueKey(generation.value),
        children: [
          Text(
            title,
            style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.6),
          ),
          const SizedBox(height: 6),
          // A fixed box, so a three-line fact does not push the button around.
          SizedBox(
            height: 62,
            width: 340,
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: 15, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.radius = 22, this.padding, this.tint});

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: (tint ?? Colors.white).withValues(alpha: .08),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: .14)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Ping text coloured by quality; a dash for a server that did not answer.
Widget _pingLabel(int delay, {double size = 13}) {
  final ok = ConnectionConst.isValidDelay(delay);
  final color = !ok
      ? _Palette.red
      : delay < 300
      ? _Palette.green
      : delay < 800
      ? _Palette.amber
      : _Palette.red;
  return Text(
    ok ? '$delay мс' : '—',
    style: TextStyle(color: color.withValues(alpha: .9), fontSize: size, fontWeight: FontWeight.w600),
  );
}

class _ServerPill extends StatelessWidget {
  const _ServerPill({
    required this.phase,
    required this.status,
    required this.pings,
    required this.accent,
    required this.onTap,
  });

  final _Phase phase;
  final VantuzStatus status;
  final VantuzPings pings;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = phase == _Phase.connected;
    final pinned = status.servers.where((s) => s.index == status.manualIndex).firstOrNull;
    final primary = status.servers.where((s) => s.kind == VantuzServerKind.primary).firstOrNull;
    final shown = on ? status.current : (pinned ?? primary);
    final flag = shown?.flag ?? '🇪🇸';
    final name = shown?.title ?? (on ? 'Выбираю сервер…' : VantuzConfig.primaryDisplayName);
    final mode = status.manualIndex == null ? VantuzConfig.autoModeName : 'Выбран вручную';
    final ping = shown == null ? null : pings.of(shown.index);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: _Glass(
          padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? accent : Colors.white.withValues(alpha: .35),
                  boxShadow: on ? [BoxShadow(color: accent, blurRadius: 8)] : null,
                ),
              ),
              const SizedBox(width: 10),
              Text(flag, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      mode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (ping != null) ...[const SizedBox(width: 8), _pingLabel(ping)],
              const SizedBox(width: 4),
              Icon(Icons.expand_more_rounded, color: Colors.white.withValues(alpha: .7), size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small frosted button: icon only on the main screen, icon and label in the picker.
class _GlassAction extends StatelessWidget {
  const _GlassAction({
    required this.icon,
    required this.label,
    required this.busyLabel,
    required this.tooltip,
    required this.busy,
    required this.onTap,
    this.withLabel = false,
  });

  final IconData icon;
  final String label;
  final String busyLabel;
  final String tooltip;
  final bool busy;
  final VoidCallback onTap;
  final bool withLabel;

  @override
  Widget build(BuildContext context) {
    final glyph = busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
          )
        : Icon(icon, color: Colors.white.withValues(alpha: .95), size: 22);
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: busy ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: busy
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onTap();
                },
          child: _Glass(
            radius: withLabel ? 16 : 22,
            padding: withLabel ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8) : const EdgeInsets.all(12),
            child: withLabel
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      glyph,
                      const SizedBox(width: 6),
                      Text(
                        busy ? busyLabel : label,
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                    ],
                  )
                : SizedBox.square(dimension: 22, child: Center(child: glyph)),
          ),
        ),
      ),
    );
  }
}

/// TCP-pings every server straight from the device; works connected or not.
class _PingButton extends ConsumerWidget {
  const _PingButton({this.withLabel = false});

  final bool withLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(vantuzPingProvider.select((p) => p.running));
    return _GlassAction(
      icon: Icons.speed_rounded,
      label: 'Пинг',
      busyLabel: 'Меряю…',
      tooltip: 'Проверить пинг серверов',
      busy: running,
      withLabel: withLabel,
      onTap: () => ref.read(vantuzPingProvider.notifier).pingAll(),
    );
  }
}

/// Downloads the subscription again and re-pings the servers.
class _RefreshButton extends HookConsumerWidget {
  const _RefreshButton({this.withLabel = false});

  final bool withLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = useState(false);

    Future<void> refresh() async {
      busy.value = true;
      final result = await ref.read(vantuzProfileSyncProvider).refresh();
      busy.value = false;
      if (result != VantuzRefreshResult.failed) unawaited(ref.read(vantuzPingProvider.notifier).pingAll());
      if (!context.mounted) return;
      final count = ref.read(vantuzFailoverProvider).servers.length;
      _toast(context, switch (result) {
        VantuzRefreshResult.updated => 'Подписка обновлена: серверов — $count',
        VantuzRefreshResult.unchanged => 'Подписка актуальна, изменений нет',
        VantuzRefreshResult.failed => 'Не удалось обновить подписку. Старые сервера остались',
      }, error: result == VantuzRefreshResult.failed);
    }

    return _GlassAction(
      icon: Icons.refresh_rounded,
      label: 'Обновить',
      busyLabel: 'Обновляю…',
      tooltip: 'Обновить подписку',
      busy: busy.value,
      withLabel: withLabel,
      onTap: refresh,
    );
  }
}

void _toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: (error ? const Color(0xFF3A1420) : const Color(0xFF1B1B33)).withValues(alpha: .96),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Text(text, style: const TextStyle(color: Colors.white)),
        duration: const Duration(seconds: 3),
      ),
    );
}

String _ago(DateTime? at) {
  if (at == null) return 'ещё не обновлялась';
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'обновлена только что';
  if (d.inHours < 1) return 'обновлена ${d.inMinutes} мин назад';
  if (d.inDays < 1) return 'обновлена ${d.inHours} ч назад';
  return 'обновлена ${d.inDays} дн назад';
}

void _showServerPicker(BuildContext context, WidgetRef ref) {
  unawaited(ref.read(vantuzPingProvider.notifier).pingIfStale());
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .45),
    builder: (_) => const _ServerPicker(),
  );
}

class _ServerPicker extends ConsumerWidget {
  const _ServerPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(vantuzFailoverProvider);
    final notifier = ref.read(vantuzFailoverProvider.notifier);
    final pings = ref.watch(vantuzPingProvider);
    final updatedAt = ref.read(vantuzProfileSyncProvider).updatedAt;

    void pick(int? index) {
      HapticFeedback.selectionClick();
      notifier.choose(index);
      Navigator.of(context).pop();
    }

    List<Widget> section(String title, VantuzServerKind kind) {
      final items = status.servers.where((s) => s.kind == kind).toList();
      if (items.isEmpty) return const [];
      return [
        _SectionTitle(title),
        for (final s in items)
          _PickerTile(
            leading: Text(s.flag, style: const TextStyle(fontSize: 24)),
            title: s.title,
            trailing: switch (pings.of(s.index)) {
              final ms? => _pingLabel(ms),
              _ => null,
            },
            selected: status.manualIndex == s.index,
            onTap: () => pick(s.index),
          ),
      ];
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .82, maxWidth: 520),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF14142A).withValues(alpha: .82),
              border: Border(top: BorderSide(color: Colors.white.withValues(alpha: .14))),
            ),
            child: SafeArea(
              top: false,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .3),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Сервер',
                              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Подписка ${_ago(updatedAt)}',
                              style: TextStyle(color: Colors.white.withValues(alpha: .5), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const _PingButton(withLabel: true),
                      const SizedBox(width: 8),
                      const _RefreshButton(withLabel: true),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _PickerTile(
                    leading: const Icon(Icons.auto_awesome_rounded, color: _Palette.amber, size: 24),
                    title: VantuzConfig.autoModeName,
                    subtitle: 'Vantuz VPN Испания, а если его заблокируют — лучший резервный',
                    selected: status.manualIndex == null,
                    onTap: () => pick(null),
                  ),
                  ...section('Основной', VantuzServerKind.primary),
                  ...section('Белый список', VantuzServerKind.whitelist),
                  ...section('Не белый список', VantuzServerKind.regular),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        color: Colors.white.withValues(alpha: .5),
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: .8,
      ),
    ),
  );
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.leading,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: Colors.white.withValues(alpha: selected ? .12 : .04),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                SizedBox(width: 30, child: Center(child: leading)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: TextStyle(color: Colors.white.withValues(alpha: .55), fontSize: 13)),
                      ],
                    ],
                  ),
                ),
                ?trailing,
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? _Palette.green : Colors.white.withValues(alpha: .25),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TelegramButton extends StatelessWidget {
  const _TelegramButton();

  Future<void> _open() async {
    final app = Uri.parse('tg://resolve?domain=${VantuzConfig.telegramUser}');
    try {
      if (await launchUrl(app, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // No Telegram app: the web link below opens it in the browser.
    }
    await launchUrl(Uri.parse('https://t.me/${VantuzConfig.telegramUser}'), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _open,
        child: const _Glass(
          radius: 18,
          tint: _Palette.telegram,
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FaIcon(FontAwesomeIcons.telegram, color: _Palette.telegram, size: 20),
              SizedBox(width: 10),
              Text(
                'Написать Ивану',
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
