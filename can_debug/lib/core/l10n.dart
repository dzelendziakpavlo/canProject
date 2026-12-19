import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simple EN/UA switch for the UI.
///
/// The interface is written in English. [tr] returns the Ukrainian text for a
/// known English string when Ukrainian is selected; unknown strings (numbers,
/// IDs, technical terms) are shown unchanged.
class AppLang {
  AppLang._();

  static const _prefsKey = 'app_language';
  static final ValueNotifier<String> code = ValueNotifier<String>('en');

  static bool get isUk => code.value == 'uk';

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved == 'uk' || saved == 'en') code.value = saved!;
    } catch (_) {
      // Keep English if preferences are unavailable.
    }
  }

  static Future<void> set(String value) async {
    if (value != 'uk' && value != 'en') return;
    code.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, value);
    } catch (_) {}
  }
}

/// Translates an English UI string to the selected language.
String tr(String en) {
  if (!AppLang.isUk) return en;
  final direct = _uk[en];
  if (direct != null) return direct;
  final cached = _patternCache[en];
  if (cached != null) return cached;
  // Phrases with numbers or names inside: only text that has words.
  var result = en;
  if (en.length > 6 && _wordLike.hasMatch(en)) {
    for (final rule in _ukPatterns) {
      final m = rule.re.firstMatch(en);
      if (m != null) {
        result = rule.build(m);
        break;
      }
    }
  }
  if (_patternCache.length > 3000) _patternCache.clear();
  _patternCache[en] = result;
  return result;
}

final Map<String, String> _patternCache = <String, String>{};
final RegExp _wordLike = RegExp('[a-z]{3}');

class _Rule {
  const _Rule(this.re, this.build);
  final RegExp re;
  final String Function(RegExpMatch m) build;
}

String _g(RegExpMatch m, int i) => m.group(i) ?? '';

final List<_Rule> _ukPatterns = <_Rule>[
  _Rule(RegExp(r'^TEC (\d+) or REC (\d+) is above (\d+)\.$'),
      (m) => 'TEC ${_g(m, 1)} або REC ${_g(m, 2)} перевищує ${_g(m, 3)}.'),
  _Rule(RegExp(r'^([\d.]+)% of analyzed frames contain errors\.$'),
      (m) => '${_g(m, 1)}% проаналізованих кадрів містять помилки.'),
  _Rule(RegExp(r'^The (.+) source has reconnected (\d+) times during this run\.$'),
      (m) => 'Джерело ${_g(m, 1)} перепідключалося ${_g(m, 2)} разів за цей запуск.'),
  _Rule(RegExp(r'^TWAI reports (\d+) software queue drops and (\d+) hardware RX overruns\.$'),
      (m) => 'TWAI повідомляє про ${_g(m, 1)} скидань програмної черги і ${_g(m, 2)} апаратних переповнень RX.'),
  _Rule(RegExp(r'^The CAN controller lost arbitration (\d+) time\(s\)\.$'),
      (m) => 'Контролер CAN програв арбітраж ${_g(m, 1)} раз(ів).'),
  _Rule(RegExp(r'^(\d+) occurrences of the same error type were recorded\.$'),
      (m) => 'Записано ${_g(m, 1)} випадків помилки того самого типу.'),
  _Rule(RegExp(r'^The observed frame rate reached ([\d.]+) frames per second\.$'),
      (m) => 'Частота кадрів досягла ${_g(m, 1)} кадрів/с.'),
  _Rule(RegExp(r'^No frame arrived for (\d+) ms\.$'),
      (m) => 'Кадри не надходили ${_g(m, 1)} мс.'),
  _Rule(RegExp(r'^The controller completed recovery (\d+) times in one session\.$'),
      (m) => 'Контролер відновлювався ${_g(m, 1)} разів за один сеанс.'),
  _Rule(RegExp(r'^The source entered reconnecting state (\d+) times\.$'),
      (m) => 'Джерело ${_g(m, 1)} разів переходило в стан перепідключення.'),
  _Rule(RegExp(r'^TEC increased by (\d+) and REC increased by (\d+) in one telemetry interval\.$'),
      (m) => 'TEC зріс на ${_g(m, 1)}, а REC на ${_g(m, 2)} за один інтервал телеметрії.'),
  _Rule(RegExp(r'^Saved Sessions \((\d+)\)$'),
      (m) => 'Збережені сеанси (${_g(m, 1)})'),
  _Rule(RegExp(r'^Latest: (.+)$'), (m) => 'Останній: ${_g(m, 1)}'),
  _Rule(RegExp(r'^(.+) • (\S+) frames$'), (m) => '${_g(m, 1)} • ${_g(m, 2)} кадрів'),
  _Rule(RegExp(r'^Bus errors increased by (\d+)$'),
      (m) => 'Помилки шини зросли на ${_g(m, 1)}'),
  _Rule(RegExp(r'^Repeated (\w+)$'),
      (m) => 'Повторювана помилка: ${_g(m, 1)}'),
  _Rule(RegExp(r'^(.+) reconnect storm$'),
      (m) => 'Часті перепідключення: ${_g(m, 1)}'),
  _Rule(RegExp(r'^Transport (\w+); CAN fault not inferred$'),
      (m) => 'Канал зв’язку: ${tr(_g(m, 1))}; несправність CAN не встановлено'),
  _Rule(RegExp(r'^Transport: (.+)$'),
      (m) => 'Канал зв’язку: ${tr(_g(m, 1))}'),
  _Rule(RegExp(r'^Monitoring started from (.+)$'),
      (m) => 'Моніторинг запущено: ${_g(m, 1)}'),
  _Rule(RegExp(r'^Monitoring stopped for (.+)$'),
      (m) => 'Моніторинг зупинено: ${_g(m, 1)}'),
  _Rule(RegExp(r'^Source state changed to (.+)$'),
      (m) => 'Стан джерела змінився: ${_g(m, 1)}'),
  _Rule(RegExp(r'^Error detected in frame (.+)$'),
      (m) => 'Помилка в кадрі ${_g(m, 1)}'),
  _Rule(RegExp(r'^Legacy snapshot: (\d+) stored / (\d+) counted frames\.$'),
      (m) => 'Старий формат знімка: збережено ${_g(m, 1)} з ${_g(m, 2)} кадрів.'),
  _Rule(RegExp(r'^SQLite committed: (\S+) frames, (\S+) stats, (\S+) events\.$'),
      (m) => 'Записано в SQLite: кадрів ${_g(m, 1)}, знімків статистики ${_g(m, 2)}, подій ${_g(m, 3)}.'),
  _Rule(
      RegExp(r'^Time: host receipt/observation UTC\. Frame ID, error type and severity filters affect frames only\. '
          r'Received rate is averaged over (\S+) s buckets; it is not physical bus utilization\.$'),
      (m) => 'Час: момент отримання на комп’ютері, UTC. Фільтри за ID кадру, типом помилки й важливістю діють лише на кадри. '
          'Частота отримання усереднена за інтервали ${_g(m, 1)} с; це не фізичне завантаження шини.'),
];

/// Signal names of the stand's SENDER frames (thesis, table 3.1).
/// Returns null for IDs that the stand does not send.
String? standSignalName(int id, {bool extended = false}) {
  if (extended) return null;
  return _standSignals[id];
}

const Map<int, String> _standSignals = {
  0x0C0: 'Engine RPM',
  0x0C8: 'Vehicle speed',
  0x0D0: 'Throttle position',
  0x0D8: 'Coolant temperature',
  0x1A0: 'Brake pressure',
  0x1A8: 'Steering angle',
  0x2B0: 'Battery voltage',
  0x2B8: 'Oil pressure',
};

/// Drop-in replacement for [Text] that follows the selected language and
/// rebuilds when the language changes.
class LText extends StatelessWidget {
  const LText(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  });

  final String data;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.code,
      builder: (context, _, __) => Text(
        tr(data),
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        selectionColor: selectionColor,
      ),
    );
  }
}

/// EN / UA switch shown on the dashboard. The choice is saved.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.code,
      builder: (context, lang, _) => SegmentedButton<String>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        segments: const [
          ButtonSegment<String>(value: 'en', label: Text('EN')),
          ButtonSegment<String>(value: 'uk', label: Text('UA')),
        ],
        selected: {lang},
        onSelectionChanged: (s) => AppLang.set(s.first),
      ),
    );
  }
}

const Map<String, String> _uk = {
  // Navigation, dashboard, auth
  'Dashboard': 'Головна',
  'Welcome back': 'З поверненням',
  'Logout': 'Вийти',
  'System Ready': 'Система готова',
  'All automotive systems are operational': 'Усі автомобільні системи працюють',
  'Simulation': 'Симуляція',
  'Run CAN bus simulation and monitor frames in real time':
      'Симуляція шини CAN і моніторинг кадрів у реальному часі',
  'Classic Monitor': 'Класичний монітор',
  'Pro Monitor': 'Розширений монітор',
  'Real Stand (ESP32)': 'Реальний стенд (ESP32)',
  'Connect to Stand': 'Підключитися до стенда',
  'Analytics Extension': 'Розширена аналітика',
  'Explore saved sessions with extended analytics, charts and insights':
      'Перегляд збережених сеансів з аналітикою та графіками',
  'Go to Monitor': 'До монітора',
  'Open monitor': 'Відкрити монітор',
  'CAN Debug Pro': 'CAN Debug Pro',
  'Professional automotive CAN bus monitoring, analytics and diagnostics — fast, visual, and insightful.':
      'Моніторинг, аналітика й діагностика автомобільної шини CAN: швидко й наочно.',
  'Welcome Back': 'З поверненням',
  'Sign in to your automotive dashboard': 'Увійдіть до свого кабінету',
  'Sign In': 'Увійти',
  'Signing in...': 'Вхід...',
  'Create Account': 'Створити акаунт',
  'Creating account...': 'Створення акаунта...',
  'Join the automotive dashboard community': 'Зареєструйтеся, щоб почати роботу',
  'Already have an account? Sign in': 'Вже маєте акаунт? Увійти',
  'Please enter username and password': 'Введіть ім’я користувача та пароль',
  'Login failed. Please try again.': 'Не вдалося увійти. Спробуйте ще раз.',
  'Registration failed. Please try again.': 'Не вдалося зареєструватися. Спробуйте ще раз.',
  'Username': 'Ім’я користувача',
  'Password': 'Пароль',
  'Next': 'Далі',

  // Connection screens
  'Real Stand — ESP32': 'Реальний стенд — ESP32',
  'Scan for Devices': 'Пошук пристроїв',
  'Stop Scan': 'Зупинити пошук',
  'Ready to scan': 'Готово до пошуку',
  'No devices found': 'Пристроїв не знайдено',
  'Unknown Device': 'Невідомий пристрій',
  'Connect': 'Підключити',
  'Disconnect': 'Відключити',
  'Disconnect & Save': 'Відключити й зберегти',
  'Make sure the ESP32 CAN stand is powered on\nand advertising service UUID FF10.':
      'Переконайтеся, що стенд ESP32 увімкнений\nі транслює сервіс UUID FF10.',
  'CAN Stand not found': 'Стенд CAN не знайдено',
  'Bluetooth adapter': 'Адаптер Bluetooth',
  'Adapter is enabled': 'Адаптер увімкнено',
  'Device connected': 'Пристрій підключено',
  'Service found': 'Сервіс знайдено',
  'Service was not found': 'Сервіс не знайдено',
  'Notification characteristic found': 'Характеристику сповіщень знайдено',
  'Characteristic was not found': 'Характеристику не знайдено',
  'Stand preflight check': 'Перевірка стенда перед запуском',
  'USB Serial — ESP32 RECEIVER': 'USB Serial — ESP32 RECEIVER',
  'COM port': 'COM-порт',
  'UART baud rate (8N1, no flow control)': 'Швидкість UART (8N1, без керування потоком)',
  'No COM ports found': 'COM-порти не знайдено',
  'Refresh ports': 'Оновити список портів',
  'Connect the RECEIVER with a USB data cable. Close Arduino Serial Monitor before connecting.':
      'Підключіть RECEIVER кабелем USB для передачі даних. Перед підключенням закрийте Serial Monitor в Arduino.',
  'CAN bitrate stays at 500 kbit/s. UART baud must match SERIAL_BAUD in RECEIVER firmware.':
      'Швидкість CAN лишається 500 кбіт/с. Швидкість UART має збігатися з SERIAL_BAUD у прошивці RECEIVER.',
  'Selected port is native / RS232. Check the RECEIVER port by unplugging and reconnecting its USB cable; USB adapters are marked USB in this list.':
      'Вибрано вбудований порт RS232. Знайдіть порт RECEIVER, від’єднавши й знову під’єднавши його кабель USB; USB-адаптери позначені в списку як USB.',
  'Connecting / monitor open': 'Підключення / монітор відкрито',
  'Connecting / reconnecting': 'Підключення / перепідключення',
  'Connect / Start': 'Підключити / почати',
  'Disconnected': 'Відключено',

  // Monitor
  'CAN Monitor': 'CAN-монітор',
  'CAN Bus Monitor': 'Монітор шини CAN',
  'Live Monitor': 'Моніторинг',
  'Analytics': 'Аналітика',
  'Network': 'Мережа',
  'Live Data': 'Дані наживо',
  'Start Monitoring': 'Почати моніторинг',
  'Stop Monitoring': 'Зупинити моніторинг',
  'Stop & Save': 'Зупинити й зберегти',
  'Monitoring running': 'Моніторинг триває',
  'Monitoring is still running. Stop to flush the experimental log and save this session.':
      'Моніторинг ще триває. Зупиніть його, щоб дописати журнал і зберегти сеанс.',
  'Leave without saving': 'Вийти без збереження',
  'Start monitoring to see CAN frames': 'Почніть моніторинг, щоб побачити кадри CAN',
  'No frames received yet': 'Кадрів ще не отримано',
  'Waiting for data...': 'Очікування даних...',
  'Settings': 'Налаштування',
  'Settings panel coming soon...': 'Налаштування з’являться згодом...',
  'Close': 'Закрити',
  'Cancel': 'Скасувати',
  'Apply': 'Застосувати',
  'Clear': 'Очистити',
  'Reset': 'Скинути',
  'Restart': 'Перезапустити',
  'Play': 'Відтворити',
  'Pause': 'Пауза',
  'Replay': 'Відтворення',
  'Press Play to start replay': 'Натисніть «Відтворити», щоб почати',
  'Status': 'Стан',
  'Time': 'Час',
  'Data': 'Дані',
  'Speed': 'Швидкість',
  'Active': 'Активний',
  'Online': 'У мережі',
  'Running': 'Працює',
  'Stopped': 'Зупинено',
  'Simulation stopped': 'Симуляцію зупинено',
  'Unknown': 'Невідомо',
  'Not reported': 'Не повідомляється',
  'Not recorded / N/A': 'Не записано / н/д',
  'No data': 'Немає даних',
  'No data available': 'Дані відсутні',
  'Frame Rate': 'Частота кадрів',
  'Last Frame': 'Останній кадр',
  'Health': 'Стан',
  'Health score': 'Оцінка стану',
  'Anomalies': 'Аномалії',
  'Reconnects': 'Перепідключення',
  'Live Performance Metrics': 'Показники наживо',
  'Snapshot Metrics (Paused)': 'Показники (пауза)',
  'Live Error Rate': 'Частка помилок наживо',
  'Live Error Rate (%)': 'Частка помилок наживо (%)',
  'Error Rate Chart': 'Графік частки помилок',
  'Errors Over Time': 'Помилки в часі',
  'Experimental recording': 'Запис експерименту',
  'Experimental recording details': 'Деталі запису експерименту',
  'USB Serial experimental capture': 'Запис експерименту через USB Serial',
  'Every received frame and telemetry packet is recorded to CSV and JSON Lines in Documents/CAN_Debug_Pro/experiments. The monitor shows the recording path and disk errors.':
      'Кожен отриманий кадр і пакет телеметрії записується в CSV та JSON Lines у Documents/CAN_Debug_Pro/experiments. Монітор показує шлях запису й помилки диска.',

  // Diagnostics panel
  'CAN Bus Diagnostics': 'Діагностика шини CAN',
  'Protocol error types': 'Типи помилок протоколу',
  'Recent diagnostic events': 'Останні діагностичні події',
  'No diagnostic transitions recorded': 'Змін стану не зафіксовано',
  'CAN diagnostic events': 'Діагностичні події CAN',
  'CAN traffic lost — no frames received': 'Трафік CAN зник: кадри не надходять',
  'Transport is active; diagnostic telemetry continues. Physical cause unknown.':
      'Канал зв’язку активний, діагностика надходить. Фізична причина невідома.',
  'CAN state is unknown while transport data is unavailable.':
      'Стан CAN невідомий, поки немає даних із каналу зв’язку.',
  'Silent': 'Тиша',
  'Silent CAN bus': 'Тиша на шині CAN',
  'Transport': 'Канал зв’язку',
  'Bus State': 'Стан шини',
  'Bus errors': 'Помилки шини',
  'Bus Errors': 'Помилки шини',
  'RX missed': 'Пропущено RX',
  'RX overrun': 'Переповнення RX',
  'RX overflow': 'Переповнення RX',
  'RX Total': 'Усього RX',
  'Error passive': 'Error-passive',
  'Error warning': 'Попередження про помилки',
  'Bus recovery in progress': 'Триває відновлення шини',
  'Reconnect storm': 'Часті перепідключення',
  'High frame error rate': 'Висока частка помилкових кадрів',
  'TWAI stats snapshot received': 'Отримано знімок статистики TWAI',

  // Analytics
  'Overall Analytics': 'Загальна аналітика',
  'Total Sessions': 'Усього сеансів',
  'Total Frames': 'Усього кадрів',
  'Total frames': 'Усього кадрів',
  'Avg Error Rate': 'Середня частка помилок',
  'Total Duration': 'Загальна тривалість',
  'Loading Analytics...': 'Завантаження аналітики...',
  'No analytics available. Start monitoring to gather data.':
      'Аналітики ще немає. Почніть моніторинг, щоб зібрати дані.',
  'No Sessions Yet': 'Сеансів ще немає',
  'Start monitoring CAN frames to create your first session.\nSessions are automatically saved when you stop the monitor.':
      'Почніть моніторинг кадрів CAN, щоб створити перший сеанс.\nСеанси зберігаються автоматично після зупинки монітора.',
  'Clear All': 'Очистити все',
  'Clear All Sessions': 'Видалити всі сеанси',
  'Are you sure you want to delete all saved sessions? This action cannot be undone.':
      'Видалити всі збережені сеанси? Цю дію не можна скасувати.',
  'All sessions cleared': 'Усі сеанси видалено',
  'Session Summary': 'Підсумок сеансу',
  'Mode': 'Режим',
  'Source': 'Джерело',
  'Events': 'Події',
  'Batches': 'Пакети',
  'Errors': 'Помилки',
  'Diagnostics': 'Діагностика',
  'Stats Snapshots': 'Знімки статистики',
  'Duration': 'Тривалість',
  'Error Rate': 'Частка помилок',
  'Error rate': 'Частка помилок',
  'Err Rate': 'Помилки, %',
  'Frames': 'Кадри',
  'Received': 'Отримано',
  'Hardware': 'Апаратний',
  'Top CAN IDs': 'Найчастіші CAN ID',
  'Top affected CAN IDs': 'CAN ID з найбільшою кількістю помилок',
  'Changed CAN IDs': 'Змінені CAN ID',
  'Filters': 'Фільтри',
  'Export CSV': 'Експорт CSV',
  'Export JSON': 'Експорт JSON',
  'Export PDF': 'Експорт PDF',
  'Export cancelled': 'Експорт скасовано',
  'Import': 'Імпорт',
  'Compare': 'Порівняти',
  'Comparing': 'Порівняння',
  'No other sessions available to compare': 'Немає інших сеансів для порівняння',
  'No valid sessions found in selected files': 'У вибраних файлах немає коректних сеансів',
  'Metric': 'Показник',
  'This': 'Цей',
  'Other': 'Інший',
  'All': 'Усі',
  'Time range': 'Проміжок часу',
  'Select range': 'Вибрати проміжок',
  'CAN ID range': 'Діапазон CAN ID',
  'Min ID': 'Мін. ID',
  'Max ID': 'Макс. ID',
  'Minimum severity': 'Мінімальна важливість',
  'Error types': 'Типи помилок',
  'Diagnostic Events': 'Діагностичні події',
  'Diagnostic markers': 'Діагностичні позначки',
  'No markers for this filter': 'Для цього фільтра позначок немає',
  'Hardware session history': 'Історія апаратного сеансу',
  'Silent / transport timeline': 'Хронологія тиші та каналу зв’язку',
  'No recorded Silent / transport intervals': 'Інтервалів тиші чи втрати зв’язку не записано',
  'Recorded observations; a transport interruption does not prove a CAN fault.':
      'Записані спостереження; перерва в каналі зв’язку ще не означає несправність CAN.',
  'Recent samples': 'Останні вимірювання',
  'CAN bus errors per telemetry interval': 'Помилки шини CAN за інтервал телеметрії',
  'Received frames per second': 'Отримано кадрів за секунду',
  'RX losses per telemetry interval': 'Втрати RX за інтервал телеметрії',
  'Stored Frame Error Ratio': 'Частка помилкових кадрів у записі',
  'Stored frame classifications (separate from controller telemetry)':
      'Класифікація збережених кадрів (окремо від телеметрії контролера)',
  'Stored classifications retain their origin. Legacy labels may be inferred or simulated; aggregate TWAI counters do not confirm protocol error subtypes.':
      'Збережені класифікації зберігають своє походження. Старі мітки можуть бути виведеними або симульованими; загальні лічильники TWAI не підтверджують підтипи помилок протоколу.',
  'Open recording details for the error': 'Відкрити деталі запису для помилки',
  'Recommendations': 'Рекомендації',
  'Recommendations:': 'Рекомендації:',
  'Detected Errors:': 'Виявлені помилки:',
  'Error Breakdown:': 'Розподіл помилок:',
  'Error Distribution': 'Розподіл помилок',
  'Error Statistics': 'Статистика помилок',
  'Detailed Statistics': 'Детальна статистика',
  'No errors detected': 'Помилок не виявлено',
  'Error Frames': 'Помилкові кадри',
  'Error frames': 'Помилкові кадри',
  'CRC Errors': 'Помилки CRC',
  'Format Errors': 'Помилки формату',
  'Form Errors': 'Помилки формату',
  'Bit Stuffing Errors': 'Помилки бітового стафінгу',
  'Bit Stuffing': 'Бітовий стафінг',
  'ACK Errors': 'Помилки ACK',
  'Bus-Off Errors': 'Помилки bus-off',
  'Overload Errors': 'Помилки перевантаження',
  'Overload': 'Перевантаження',
  'Unknown Errors': 'Невідомі помилки',
  'Active Error Flags': 'Активні прапорці помилок',
  'Passive Error Flags': 'Пасивні прапорці помилок',
  'Format': 'Формат',

  // Diagnostic events (messages, explanations, recommendations)
  'CAN traffic restored': 'Трафік CAN відновився',
  'CAN traffic observation interrupted': 'Спостереження за трафіком CAN перервано',
  'Diagnostic telemetry is arriving, but no CAN frames were received within 3 s. Physical cause and error subtype are unknown.':
      'Діагностика надходить, але кадрів CAN не було понад 3 с. Фізична причина й тип помилки невідомі.',
  'New CAN frames were received; the silent interval ended.':
      'Надійшли нові кадри CAN, тиша на шині закінчилася.',
  'Transport/data availability changed; CAN recovery is not confirmed.':
      'Змінився стан каналу зв’язку; відновлення CAN не підтверджено.',
  'TWAI controller fault observed at telemetry baseline':
      'На початку телеметрії контролер TWAI уже був у стані помилки',
  'Receiver counters reset; new telemetry baseline':
      'Лічильники приймача скинуто; нова точка відліку телеметрії',
  'TWAI fault state cleared; historical counters retained':
      'Стан помилки TWAI знято; попередні значення лічильників збережено',
  'TWAI counter/state change (protocol error subtype unavailable)':
      'Зміна лічильників або стану TWAI (тип помилки протоколу невідомий)',
  'Telemetry confirms counters and controller state only. No CAN ID or CRC/ACK/Stuff/Form/Bit subtype is reported.':
      'Телеметрія підтверджує лише лічильники та стан контролера. CAN ID і тип помилки (CRC/ACK/Stuff/Form/Bit) не передаються.',
  'No CAN frames have arrived within the expected interval.':
      'За очікуваний проміжок часу не надійшло жодного кадру CAN.',
  'Check SENDER power, CANH/CANL wiring, termination, and bitrate.':
      'Перевірте живлення SENDER, дроти CANH/CANL, термінатори та швидкість.',
  'The CAN controller reached the transmit error limit.':
      'Контролер CAN досяг межі помилок передачі.',
  'Check wiring, bitrate, termination, and allow controller recovery.':
      'Перевірте дроти, швидкість, термінатори й дайте контролеру відновитися.',
  'The controller is recovering after a bus-off condition.':
      'Контролер відновлюється після стану bus-off.',
  'Wait for recovery and investigate the errors that caused bus-off.':
      'Дочекайтеся відновлення й з’ясуйте, які помилки спричинили bus-off.',
  'Inspect physical wiring and bitrate before the node reaches bus-off.':
      'Перевірте дроти й швидкість, поки вузол не перейшов у bus-off.',
  'Check the bus before the error counters continue to rise.':
      'Перевірте шину, поки лічильники помилок не виросли ще більше.',
  'The receiver reported RX losses; queue/FIFO overflow or enabled controller workarounds may contribute.':
      'Приймач повідомив про втрати RX; причиною може бути переповнення черги/FIFO або обхідні механізми контролера.',
  'Reduce bus load or improve frame processing capacity.':
      'Зменште навантаження на шину або пришвидшіть обробку кадрів.',
  'Check bitrate, CANH/CANL integrity, termination, and transceiver power.':
      'Перевірте швидкість, цілісність CANH/CANL, термінатори та живлення трансивера.',
  'CAN errors detected': 'Виявлено помилки CAN',
  'The monitor has recorded protocol or hardware error events.':
      'Монітор зафіксував помилки протоколу або апаратні помилки.',
  'Review the error types and their timestamps in the session details.':
      'Перегляньте типи помилок і час їх появи в деталях сеансу.',
  'Check receiver power, USB cable, COM port, and competing serial programs.':
      'Перевірте живлення приймача, кабель USB, COM-порт і чи не зайнятий порт іншою програмою.',
  'Check receiver power, BLE signal strength, and Android permissions.':
      'Перевірте живлення приймача, рівень сигналу BLE і дозволи Android.',
  'Packet loss detected': 'Виявлено втрату пакетів',
  'Reduce bus load or improve receiver processing capacity.':
      'Зменште навантаження на шину або пришвидшіть обробку на приймачі.',
  'Arbitration losses detected': 'Виявлено програш арбітражу',
  'Review bus priority, identifier allocation, and competing transmitters.':
      'Перевірте пріоритети, розподіл ідентифікаторів і інших передавачів на шині.',
  'Inspect the error timeline and check the related physical or protocol condition.':
      'Перегляньте хронологію помилок і перевірте пов’язану фізичну чи протокольну причину.',
  'Burst traffic detected': 'Виявлено сплеск трафіку',
  'Check receiver queue capacity and compare the result with overload telemetry.':
      'Перевірте розмір черги приймача й порівняйте з телеметрією перевантаження.',
  'Silent traffic period': 'Період без трафіку',
  'Check sender activity, CAN wiring, termination, and bitrate.':
      'Перевірте роботу передавача, дроти CAN, термінатори та швидкість.',
  'Unstable bus recovery': 'Нестабільне відновлення шини',
  'Investigate the recurring physical or bitrate condition causing Bus-Off.':
      'З’ясуйте, яка фізична причина чи невідповідність швидкості повторно викликає Bus-Off.',
  'Error counter spike': 'Різке зростання лічильників помилок',
  'Silent → traffic restored': 'Тиша → трафік відновився',
  'Silent → observation interrupted': 'Тиша → спостереження перервано',
  'Silent — end unconfirmed': 'Тиша — кінець не підтверджено',
  'USB Serial disconnected': 'USB Serial відключено',
  'Select a COM port': 'Виберіть COM-порт',

  // Severity, cause and evidence names
  'INFO': 'ІНФО',
  'WARNING': 'ПОПЕРЕДЖЕННЯ',
  'ERROR': 'ПОМИЛКА',
  'CRITICAL': 'КРИТИЧНО',
  'cause': 'причина',
  'evidence': 'джерело даних',
  'unknown': 'невідомо',
  'termination': 'термінатори',
  'baudMismatch': 'різні швидкості',
  'busNoise': 'завади на шині',
  'bleLoss': 'втрата BLE',
  'transportLoss': 'втрата каналу зв’язку',
  'rxOverflow': 'переповнення RX',
  'busOff': 'bus-off',
  'arbitrationLost': 'програш арбітражу',
  'silentBus': 'тиша на шині',
  'telemetry': 'телеметрія',
  'inferred': 'виведено аналізом',
  'simulated': 'симуляція',
  'legacyUnknown': 'старий запис, невідомо',
  'none': 'немає',
  'ongoing': 'триває',

  // Session notes
  'Session': 'Сеанс',
  'Hardware charts use stored TWAI telemetry and diagnostic events. Frame charts use stored frame evidence only.':
      'Апаратні графіки побудовано за збереженою телеметрією TWAI і діагностичними подіями. Графіки кадрів — лише за збереженими кадрами.',
  'Legacy snapshots may contain only the last 100 frames or synthetic telemetry markers; missing history cannot be recovered.':
      'Старі знімки можуть містити лише останні 100 кадрів або синтетичні позначки телеметрії; втрачену історію не відновити.',
  'Stored frame classifications': 'Класифікація збережених кадрів',
  'CSV/JSON export includes all persisted records, regardless of chart filters.':
      'Експорт у CSV/JSON містить усі збережені записи незалежно від фільтрів графіків.',
  'INTERRUPTED: final in-memory tail is unknown.':
      'ПЕРЕРВАНО: останні дані, що були лише в пам’яті, невідомі.',
  'CRC / Stuff / Form / ACK / Bit: N/A — no confirmed per-type counters in this capture. buserr is an aggregate observation, not a classification of individual frames.':
      'CRC / Stuff / Form / ACK / Bit: н/д — у цьому записі немає підтверджених лічильників за типами. buserr — загальна кількість помилок, а не класифікація окремих кадрів.',
  'Incomplete frame history: only stored frames are plotted. Missing intervals are unknown, not zero. The full USB recording may contain additional records.':
      'Історія кадрів неповна: на графіках лише збережені кадри. Пропущені інтервали невідомі, а не нульові. Повний запис USB може містити більше даних.',

  'Bus errors (buserr), cumulative': 'Помилки шини (buserr), наростаючим підсумком',
  'in last interval': 'за останній інтервал',
  'No new bus errors': 'Нових помилок шини немає',

  'TWAI controller is bus-off': 'Контролер TWAI у стані bus-off',
  'TWAI controller is recovering from bus-off': 'Контролер TWAI відновлюється після bus-off',
  'Controller entered error-passive (TEC or REC > 127)':
      'Контролер перейшов у error-passive (TEC або REC > 127)',
  'Error counters above warning limit (TEC or REC > 96)':
      'Лічильники помилок перевищили поріг попередження (TEC або REC > 96)',
  'Receiver lost frames (RX missed / overrun)': 'Приймач втратив кадри (RX missed / overrun)',
  'Error counters decreasing; no new bus errors':
      'Лічильники помилок зменшуються, нових помилок шини немає',
  'Incomplete frame history: only stored frames are plotted.':
      'Історія кадрів неповна: на графіках лише збережені кадри.',

  'Normal': 'Норма',
  'Warning': 'Попередження',
  'Critical': 'Критично',

  'Signal': 'Сигнал',
  'Engine RPM': 'Оберти двигуна',
  'Vehicle speed': 'Швидкість авто',
  'Throttle position': 'Дросельна заслінка',
  'Coolant temperature': 'Темп. охолоджувача',
  'Brake pressure': 'Тиск у гальмах',
  'Steering angle': 'Кут керма',
  'Battery voltage': 'Напруга АКБ',
  'Oil pressure': 'Тиск мастила',

  // Network tab
  'CAN Bus Network Topology': 'Топологія мережі CAN',
  'Live CAN topology: dynamic ECU/activity discovery based on recent frames':
      'Топологія CAN наживо: блоки й активність за останніми кадрами',
  'No network topology available': 'Топологія мережі недоступна',
  'Circular Layout': 'Колове розташування',
  'Force Layout': 'Силове розташування',
  'Hierarchical Layout': 'Ієрархічне розташування',
};
