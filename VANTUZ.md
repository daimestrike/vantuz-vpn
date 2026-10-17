# Vantuz VPN PRO MAX

Личный VPN-клиент для macOS, Windows и Android. Одна кнопка, свой сервер в Испании и
автоматическое переключение на резервные сервера, когда основной блокируют (белые списки).

Сделан на основе [Hiddify](https://github.com/hiddify/hiddify-app) (GPLv3 + доп. условия Hiddify,
см. [LICENSE.md](LICENSE.md)). Только для личного некоммерческого использования. **Репозиторий держать
приватным**: в `lib/vantuz/vantuz_config.dart` лежат ключ и ссылка на подписку.

## Что умеет

- **Одна кнопка.** Никаких настроек: профиль создаётся сам при первом запуске.
- **Vantuz VPN Испания**: основной сервер (ключ 9). Пока трафик идёт через него, на кнопке развевается
  флаг Испании, а в подписи крутятся смешные факты про Испанию.
- **PRO MAX (авто).** Каждые 10 секунд проверяет Испанию. Если две проверки подряд не прошли, сам
  переходит на самый быстрый рабочий сервер из подписки. Если три подряд прошли, возвращается на Испанию.
- **Выбор сервера вручную** по нажатию на плашку сервера: «Белый список» и «Не белый список» с флагами стран.
  Ручной выбор держится, пока снова не выбрать «PRO MAX (авто)».
- **Пинг** работает и без подключения. Время меряется прямо с устройства до каждого сервера (TLS-рукопожатие),
  поэтому подключение не влияет на цифры.
- **Обновить**: заново скачивает подписку. Сама подписка обновляется при запуске и раз в 6 часов. Сервера
  хранятся в профиле, так что если сайт подписки заблокируют, старый список продолжит работать.
- **Анимации**: «аврора»-фон с искрами и летающими вантузами; при подключении вантуз прочищает
  интернет; на сервере из белого списка вантуз лупит по значку «РКН».
- **Написать Ивану** открывает Telegram @daimee.

## Где что менять

| Что | Файл |
|---|---|
| Ключ, подписка, названия, Telegram, интервалы проверок | `lib/vantuz/vantuz_config.dart` |
| Главный экран и выбор сервера | `lib/vantuz/vantuz_home_page.dart` |
| Логика авто-переключения | `lib/vantuz/vantuz_failover.dart` |
| Подписка (скачивание и обновление) | `lib/vantuz/vantuz_profile_sync.dart` |
| Пинг | `lib/vantuz/vantuz_ping.dart` |
| Названия серверов («Белый список» и т.д.) | `lib/vantuz/vantuz_servers.dart` |
| Факты про Испанию | `lib/vantuz/vantuz_spain_facts.dart` |
| Анимации кнопки и фон | `lib/vantuz/vantuz_animations.dart`, `lib/vantuz/vantuz_background.dart` |
| Иконки (исходники SVG + генератор) | `scripts/vantuz_icons/` (`./generate.sh`) |

Внутренние имена Hiddify (Dart-пакет `hiddify`, Kotlin `com.hiddify.hiddify`, ядро `hiddify-core`,
User-Agent `HiddifyNext`) намеренно оставлены: на них завязано нативное ядро, а по User-Agent панели
подписок отдают правильный формат. Пользователь их не видит.

## Сборка

Нужен Flutter **3.38.5**. Он лежит в `../.tools/flutter`, глобальный Flutter не трогается. Для Android нужен
JDK 17 (`../.tools/jdk17`). Ядро: hiddify-core **v5.0.0** (`dependencies.properties`).

```bash
export PATH="$HOME/Desktop/Vantuz_PRO/.tools/flutter/bin:$PATH"
```

### macOS

```bash
make macos-prepare CHANNEL=prod
flutter build macos --release   # → build/macos/Build/Products/Release/Vantuz VPN.app
```

Под Xcode 27 в локальном Flutter пропатчена проверка `lipo -verify_arch`
(`.tools/flutter/packages/flutter_tools/lib/src/build_system/targets/darwin.dart`), а минимальная
версия macOS поднята до 12.0. Без патча сборка падает с «does not contain architectures».

### Android

```bash
make android-prepare CHANNEL=prod
export JAVA_HOME="$HOME/Desktop/Vantuz_PRO/.tools/jdk17/Contents/Home"
flutter config --jdk-dir "$JAVA_HOME"
flutter build apk --release --split-per-abi   # → build/app/outputs/flutter-apk/
flutter config --jdk-dir=""                   # вернуть общую настройку
```

Без `android/key.properties` APK подписан debug-ключом. Для личного использования этого достаточно.

### Windows

Собирается только на Windows (с Mac нельзя):

```bash
make windows-prepare CHANNEL=prod
flutter build windows --release   # → build/windows/x64/runner/Release/VantuzVPN.exe
```

Без Windows-машины собирается через GitHub Actions в приватном репозитории:
`.github/workflows/vantuz-windows.yml` (запуск вручную: `gh workflow run vantuz-windows.yml`). Он выкладывает
два артефакта: zip с папкой Release и установщик Inno Setup (fastforge, конфиг `windows/packaging/exe`).
Остальные workflow апстрима убраны, чтобы не тратить минуты Actions.
