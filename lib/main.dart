import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:vibration/vibration.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.init();
  await SettingsService.load();
  _applyTheme(SettingsService.isDark);
  runApp(const HabitTrackerApp());
}

// ─── Design tokens ────────────────────────────────────────────────────────────

// Light palette
const _kBgL      = Color(0xFFF5F0E8);
const _kCardL    = Color(0xFFFCF9F4);
const _kShellL   = Color(0xFFEDE8DC);
const _kTextL    = Color(0xFF1A1916);
const _kTextSecL = Color(0xFF5C5750);
const _kTextDimL = Color(0xFF9E9A8E);
const _kBorderL  = Color(0xFFD8D2C2);

// Dark palette (warm, parchment-at-night)
const _kBgD      = Color(0xFF1A1816);
const _kCardD    = Color(0xFF2C2926);
const _kShellD   = Color(0xFF373330);
const _kTextD    = Color(0xFFF0EBE0);
const _kTextSecD = Color(0xFFBCB7AE);
const _kTextDimD = Color(0xFF959085);
const _kBorderD  = Color(0xFF504C44);

// Mutable current-theme vars (updated by _applyTheme on every rebuild)
var _kBg      = _kBgL;
var _kCard    = _kCardL;
var _kShell   = _kShellL;
var _kText    = _kTextL;
var _kTextSec = _kTextSecL;
var _kTextDim = _kTextDimL;
var _kBorder  = _kBorderL;

// Theme-invariant accents
const _kGreen   = Color(0xFF2C5F2E);
const _kGreenMd = Color(0xFF3D7040);
const _kGold    = Color(0xFF8B7355);

const _kShadow = [
  BoxShadow(color: Color(0x08000000), blurRadius: 8, offset: Offset(0, 2)),
];

// Theme notifier — listened by HabitTrackerApp to rebuild the whole tree
final _themeNotifier = ValueNotifier<bool>(false);

void _applyTheme(bool isDark) {
  _kBg      = isDark ? _kBgD      : _kBgL;
  _kCard    = isDark ? _kCardD    : _kCardL;
  _kShell   = isDark ? _kShellD   : _kShellL;
  _kText    = isDark ? _kTextD    : _kTextL;
  _kTextSec = isDark ? _kTextSecD : _kTextSecL;
  _kTextDim = isDark ? _kTextDimD : _kTextDimL;
  _kBorder  = isDark ? _kBorderD  : _kBorderL;
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: isDark ? _kBgD : _kBgL,
    systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
  ));
}

const _palette = [
  Color(0xFF4A8C4E), Color(0xFF3D6FA8), Color(0xFF9E6B35),
  Color(0xFF7A50B0), Color(0xFFB54455), Color(0xFF3D8C85),
  Color(0xFF7A8C35), Color(0xFFB5784A),
];

// ─── Monochrome habit icons ───────────────────────────────────────────────────

const _habitIcons = [
  Icons.fitness_center_rounded,
  Icons.directions_run_rounded,
  Icons.menu_book_rounded,
  Icons.self_improvement_rounded,
  Icons.water_drop_rounded,
  Icons.restaurant_rounded,
  Icons.bedtime_rounded,
  Icons.psychology_rounded,
  Icons.music_note_rounded,
  Icons.edit_rounded,
  Icons.pedal_bike_rounded,
  Icons.spa_rounded,
  Icons.wb_sunny_outlined,
  Icons.nightlight_rounded,
  Icons.language_rounded,
  Icons.code_rounded,
  Icons.brush_rounded,
  Icons.favorite_border_rounded,
  Icons.star_border_rounded,
  Icons.local_fire_department_outlined,
];

// ─── Stoic quotes ─────────────────────────────────────────────────────────────

const _quotes = [
  ('Waste no more time arguing what a good man should be. Be one.', 'Marcus Aurelius'),
  ('You have power over your mind, not outside events.', 'Marcus Aurelius'),
  ('Difficulties strengthen the mind, as labor does the body.', 'Seneca'),
  ('Luck is what happens when preparation meets opportunity.', 'Seneca'),
  ('Make the best use of what is in your power, and take the rest as it happens.', 'Epictetus'),
  ('First say to yourself what you would be; and then do what you have to do.', 'Epictetus'),
  ('The happiness of your life depends upon the quality of your thoughts.', 'Marcus Aurelius'),
  ('Be tolerant with others and strict with yourself.', 'Marcus Aurelius'),
  ('He suffers more than necessary, who suffers before it is necessary.', 'Seneca'),
];

(String, String) _todayQuote() => _quotes[DateTime.now().day % _quotes.length];

// ─── Roman numerals ───────────────────────────────────────────────────────────

String _toRoman(int n) {
  if (n <= 0) return '—';
  const vals = [1000,900,500,400,100,90,50,40,10,9,5,4,1];
  const syms = ['M','CM','D','CD','C','XC','L','XL','X','IX','V','IV','I'];
  var res = ''; var num = n;
  for (int i = 0; i < vals.length; i++) {
    while (num >= vals[i]) { res += syms[i]; num -= vals[i]; }
  }
  return res;
}

// ─── Storage ──────────────────────────────────────────────────────────────────

class StorageService {
  static const _key = 'habits_v3';
  static Future<List<Habit>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return [];
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => Habit.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) { return []; }
  }
  static Future<void> save(List<Habit> habits) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(habits.map((h) => h.toJson()).toList()));
  }
}

// ─── Notifications ────────────────────────────────────────────────────────────

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    tz_data.initializeTimeZones();
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    await _plugin.initialize(const InitializationSettings(android: android, iOS: ios));

    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
    await androidImpl?.requestExactAlarmsPermission();
  }

  static const _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'disciplina_daily', 'Daily Practices',
      channelDescription: 'Daily reminders for stoic practice',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
    iOS: DarwinNotificationDetails(),
  );

  static const _messages = [
    'Attend to your practice. The time is now.',
    'Each day is a new beginning. Begin.',
    'The discipline of one day builds the character of a lifetime.',
    'What you do today, you become tomorrow.',
    'The obstacle is the way. Begin.',
  ];

  static int _idFor(String habitId) => habitId.hashCode.abs() % 100000;

  static Future<void> schedule(Habit habit) async {
    if (habit.notificationTime == null) {
      await _plugin.cancel(_idFor(habit.id));
      return;
    }
    final t = habit.notificationTime!;
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, t.hour, t.minute);
    if (scheduled.isBefore(now)) scheduled = scheduled.add(const Duration(days: 1));

    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await androidImpl?.canScheduleExactNotifications() ?? false;

    await _plugin.zonedSchedule(
      _idFor(habit.id),
      habit.name,
      _messages[DateTime.now().day % _messages.length],
      scheduled,
      _notificationDetails,
      androidScheduleMode: canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> cancel(String habitId) => _plugin.cancel(_idFor(habitId));
}

// ─── Settings ─────────────────────────────────────────────────────────────────

class SettingsService {
  static const _kSound   = 'timer_sound';
  static const _kVibrate = 'timer_vibrate';
  static const _kDark    = 'dark_mode';

  static String _sound  = 'chime';
  static bool _vibrate  = true;
  static bool _isDark   = false;

  static String get sound   => _sound;
  static bool   get vibrate => _vibrate;
  static bool   get isDark  => _isDark;

  // (key, display name, description)
  static const List<(String, String, String)> sounds = [
    ('chime',   'Chime',   'Soft system notification'),
    ('alarm',   'Alarm',   'System alarm tone'),
    ('ringtone','Ringtone','Device ringtone melody'),
    ('silent',  'Silent',  'Vibration only, no sound'),
  ];

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _sound   = prefs.getString(_kSound)  ?? 'chime';
    _vibrate = prefs.getBool(_kVibrate)  ?? true;
    _isDark  = prefs.getBool(_kDark)     ?? false;
    _themeNotifier.value = _isDark;
  }

  static Future<void> setDarkMode(bool v) async {
    _isDark = v;
    _themeNotifier.value = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDark, v);
  }

  static Future<void> setSound(String s) async {
    _sound = s;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSound, s);
  }

  static Future<void> setVibrate(bool v) async {
    _vibrate = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kVibrate, v);
  }

  static final _player = FlutterRingtonePlayer();

  static Future<void> playCompletionFeedback() async {
    if (_vibrate) {
      if (await Vibration.hasVibrator()) {
        // loop: 600ms vibrate, 400ms pause — continues until stopCompletionFeedback()
        Vibration.vibrate(pattern: [0, 600, 400], repeat: 0);
      } else {
        HapticFeedback.heavyImpact();
      }
    }
    if (_sound != 'silent') playSound(_sound);
  }

  static void playSound(String key) {
    _player.stop();
    switch (key) {
      case 'chime':
        _player.playNotification(looping: false);
        break;
      case 'alarm':
        _player.playAlarm(looping: false);
        break;
      case 'ringtone':
        _player.playRingtone(looping: false);
        break;
    }
  }

  static void stopSound() => _player.stop();

  static Future<void> stopCompletionFeedback() async {
    stopSound();
    try {
      if (await Vibration.hasVibrator()) Vibration.cancel();
    } catch (_) {}
  }
}

// ─── Model ────────────────────────────────────────────────────────────────────

class Habit {
  final String id;
  String name;
  int iconCode;
  Color color;
  final DateTime createdAt;
  final Set<DateTime> completedDates;

  int? durationMinutes;
  TimeOfDay? notificationTime;

  Habit({required this.id, required this.name,
      int? iconCode, required this.color,
      this.durationMinutes,
      this.notificationTime,
      DateTime? createdAt, Set<DateTime>? completedDates})
      : iconCode = iconCode ?? Icons.star_border_rounded.codePoint,
        createdAt = _normStatic(createdAt ?? DateTime.now()),
        completedDates = completedDates ?? {};

  static DateTime _normStatic(DateTime d) => DateTime(d.year, d.month, d.day);

  IconData get icon => _habitIcons.firstWhere(
      (ic) => ic.codePoint == iconCode,
      orElse: () => _habitIcons.first);

  DateTime _norm(DateTime d) => DateTime(d.year, d.month, d.day);

  // True if this habit existed on the given day (created on or before that day)
  bool existedOn(DateTime day) => !_norm(day).isBefore(createdAt);

  bool isCompletedOn(DateTime d) => completedDates.contains(_norm(d));
  void toggle(DateTime d) {
    final n = _norm(d);
    completedDates.contains(n) ? completedDates.remove(n) : completedDates.add(n);
  }

  int get currentStreak {
    int s = 0;
    DateTime day = _norm(DateTime.now());
    if (!completedDates.contains(day)) day = day.subtract(const Duration(days: 1));
    while (completedDates.contains(day)) { s++; day = day.subtract(const Duration(days: 1)); }
    return s;
  }

  int get bestStreak {
    if (completedDates.isEmpty) return 0;
    final sorted = completedDates.toList()..sort();
    int best = 1, cur = 1;
    for (int i = 1; i < sorted.length; i++) {
      if (sorted[i].difference(sorted[i - 1]).inDays == 1) { cur++; if (cur > best) best = cur; }
      else { cur = 1; }
    }
    return best;
  }

  int get totalCompletions => completedDates.length;

  // Rate over last [days] days, but only counting days since creation.
  double completionRate(int days) {
    if (days == 0) return 0;
    final now = _norm(DateTime.now());
    int c = 0, total = 0;
    for (int i = 0; i < days; i++) {
      final day = now.subtract(Duration(days: i));
      if (!day.isBefore(createdAt)) {
        total++;
        if (completedDates.contains(day)) c++;
      }
    }
    return total > 0 ? c / total : 0;
  }

  Map<String, dynamic> toJson() {
    final ci = _palette.indexWhere((c) => c == color);
    return {
      'id': id, 'name': name, 'iconCode': iconCode,
      'colorIndex': ci < 0 ? 0 : ci,
      'createdAt': createdAt.toIso8601String().substring(0, 10),
      if (durationMinutes != null) 'durationMinutes': durationMinutes,
      if (notificationTime != null)
        'notificationTime': '${notificationTime!.hour}:${notificationTime!.minute}',
      'completedDates': completedDates
          .map((d) => d.toIso8601String().substring(0, 10)).toList(),
    };
  }

  factory Habit.fromJson(Map<String, dynamic> j) {
    final dates = (j['completedDates'] as List<dynamic>)
        .map((s) => DateTime.parse(s as String)).toSet();
    final ci = (j['colorIndex'] as int? ?? 0).clamp(0, _palette.length - 1);
    final ic = j['iconCode'] as int? ?? Icons.star_border_rounded.codePoint;
    // Backward compat: old habits without createdAt are treated as always existing
    final created = j['createdAt'] != null
        ? DateTime.parse(j['createdAt'] as String)
        : DateTime(2020, 1, 1);
    TimeOfDay? notifTime;
    if (j['notificationTime'] is String) {
      final parts = (j['notificationTime'] as String).split(':');
      notifTime = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    }
    return Habit(id: j['id'] as String, name: j['name'] as String,
        iconCode: ic, color: _palette[ci],
        durationMinutes: j['durationMinutes'] as int?,
        notificationTime: notifTime,
        createdAt: created, completedDates: dates);
  }
}

// ─── Achievement helpers ──────────────────────────────────────────────────────

// Golden Habit: current streak ≥ 30 consecutive days (habit must also be old enough)
int goldenHabitLevel(List<Habit> h) =>
    h.where((x) => x.currentStreak >= 30).length;

// Veteran: total 30-day milestones reached across best streaks
// Uses bestStreak so past achievements are preserved even if streak is broken
int veteranLevel(List<Habit> h) =>
    h.fold(0, (s, x) => s + x.bestStreak ~/ 30);
int perfectDayLevel(List<Habit> h) {
  if (h.isEmpty) return 0;
  final all = <DateTime>{};
  for (final x in h) { all.addAll(x.completedDates); }
  // A "perfect day" is only a day where EVERY habit that existed that day was completed.
  return all.where((d) {
    final existing = h.where((x) => x.existedOn(d)).toList();
    return existing.isNotEmpty &&
        existing.every((x) => x.completedDates.contains(d));
  }).length;
}

// ─── Typography ───────────────────────────────────────────────────────────────

TextStyle _playfair({double size = 16, FontWeight weight = FontWeight.w700,
    Color? color, FontStyle style = FontStyle.normal}) =>
    GoogleFonts.playfairDisplay(fontSize: size, fontWeight: weight,
        color: color ?? _kText, fontStyle: style);

TextStyle _inter({double size = 14, FontWeight weight = FontWeight.w400,
    Color? color, double spacing = 0}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: weight,
        color: color ?? _kText, letterSpacing: spacing);

// ─── App ──────────────────────────────────────────────────────────────────────

class HabitTrackerApp extends StatelessWidget {
  const HabitTrackerApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _themeNotifier,
      builder: (_, isDark, _) {
        _applyTheme(isDark);
        return MaterialApp(
          title: 'Disciplina',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: Brightness.light,
            scaffoldBackgroundColor: _kBgL,
            colorScheme: ColorScheme.fromSeed(seedColor: _kGreen),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            scaffoldBackgroundColor: _kBgD,
            colorScheme: ColorScheme.fromSeed(
                seedColor: _kGreen, brightness: Brightness.dark),
            useMaterial3: true,
          ),
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          home: const AppShell(),
        );
      },
    );
  }
}

// ─── Shell ────────────────────────────────────────────────────────────────────

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  DateTime _selectedDay = DateTime.now();
  bool _loading = true;
  List<Habit> _habits = [];

  @override
  void initState() {
    super.initState();
    _load();
    _themeNotifier.addListener(_onThemeChanged);
  }

  void _onThemeChanged() => setState(() {});

  @override
  void dispose() {
    _themeNotifier.removeListener(_onThemeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    final saved = await StorageService.load();
    setState(() { _habits = saved; _loading = false; });
    for (final h in saved) { unawaited(NotificationService.schedule(h)); }
  }

  void _save() => StorageService.save(_habits);
  Color _nextColor() => _palette[_habits.length % _palette.length];
  void _toggle(Habit h, DateTime d) {
    if (!h.existedOn(d)) return; // cannot toggle before habit was created
    setState(() => h.toggle(d));
    _save();
  }
  void _delete(String id) {
    unawaited(NotificationService.cancel(id));
    setState(() => _habits.removeWhere((h) => h.id == id));
    _save();
  }
  void _add(String name, int iconCode, Color color, DateTime createdAt, int? duration, TimeOfDay? notifTime) {
    if (name.trim().isEmpty) return;
    final h = Habit(id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name.trim(), iconCode: iconCode, color: color,
        durationMinutes: duration, notificationTime: notifTime, createdAt: createdAt);
    setState(() => _habits.add(h));
    _save();
    unawaited(NotificationService.schedule(h));
  }
  void _edit(Habit h, String name, int iconCode, Color color, int? duration, TimeOfDay? notifTime) {
    setState(() {
      h.name = name; h.iconCode = iconCode; h.color = color;
      h.durationMinutes = duration; h.notificationTime = notifTime;
    });
    _save();
    unawaited(NotificationService.schedule(h));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(backgroundColor: _kBg, body: Center(
          child: Text('DISCIPLINA', style: _playfair(size: 22, color: _kGreen))));
    }
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        HabitsPage(habits: _habits, selectedDay: _selectedDay,
            onDayChanged: (d) => setState(() => _selectedDay = d),
            onToggle: _toggle, onAdd: _add, onDelete: _delete, onEdit: _edit,
            nextColor: _nextColor),
        CalendarPage(habits: _habits, onToggle: _toggle),
        ProgressPage(habits: _habits),
      ]),
      bottomNavigationBar: _BottomNav(
          currentIndex: _tab, onTap: (i) => setState(() => _tab = i)),
    );
  }
}

// ─── Bottom nav ───────────────────────────────────────────────────────────────

class _BottomNav extends StatelessWidget {
  final int currentIndex;
  final void Function(int) onTap;
  const _BottomNav({required this.currentIndex, required this.onTap});

  static const _items = [
    (Icons.check_circle_outline_rounded, Icons.check_circle_rounded, 'PRACTICE'),
    (Icons.calendar_month_outlined, Icons.calendar_month, 'CALENDAR'),
    (Icons.insert_chart_outlined_rounded, Icons.insert_chart_rounded, 'PROGRESS'),
  ];

  @override
  Widget build(BuildContext context) {
    final bp = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: BoxDecoration(color: _kCard,
          border: Border(top: BorderSide(color: _kBorder, width: 1))),
      padding: EdgeInsets.only(top: 10, bottom: bp > 0 ? bp : 10),
      child: Row(children: List.generate(_items.length, (i) {
        final (out, sel, label) = _items[i];
        final active = i == currentIndex;
        return Expanded(child: GestureDetector(
          onTap: () => onTap(i),
          behavior: HitTestBehavior.opaque,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(active ? sel : out, color: active ? _kGreen : _kTextDim, size: 22),
            const SizedBox(height: 4),
            Text(label, style: _inter(size: 9,
                weight: active ? FontWeight.w700 : FontWeight.w400,
                color: active ? _kGreen : _kTextDim, spacing: 1.2)),
            const SizedBox(height: 6),
            AnimatedContainer(duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                width: active ? 18 : 0, height: 2,
                decoration: BoxDecoration(color: _kGreen,
                    borderRadius: BorderRadius.circular(1))),
          ]),
        ));
      })),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PAGE 1 — HABITS
// ═══════════════════════════════════════════════════════════════════════════════

class HabitsPage extends StatelessWidget {
  final List<Habit> habits;
  final DateTime selectedDay;
  final void Function(DateTime) onDayChanged;
  final void Function(Habit, DateTime) onToggle;
  final void Function(String, int, Color, DateTime, int?, TimeOfDay?) onAdd;
  final void Function(String) onDelete;
  final void Function(Habit, String, int, Color, int?, TimeOfDay?) onEdit;
  final Color Function() nextColor;

  const HabitsPage({super.key, required this.habits, required this.selectedDay,
      required this.onDayChanged, required this.onToggle, required this.onAdd,
      required this.onDelete, required this.onEdit, required this.nextColor});

  bool _isToday(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  String _formatStartDate(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (d == today) return 'Today';
    const ms = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${ms[d.month - 1]} ${d.day}, ${d.year}';
  }

  String _dateLabel(DateTime d) {
    const ms = ['January','February','March','April','May','June',
        'July','August','September','October','November','December'];
    const ds = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
    if (_isToday(d)) return 'Today, ${ms[d.month-1]} ${d.day}';
    return '${ds[d.weekday-1]}, ${ms[d.month-1]} ${d.day}';
  }

  String _salutation() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Morning practice';
    if (h < 17) return 'Afternoon discipline';
    return 'Evening reflection';
  }

  void _openDetail(BuildContext ctx, Habit h) =>
      Navigator.push(ctx, MaterialPageRoute(builder: (_) => HabitDetailPage(
        habit: h, onToggle: (d) => onToggle(h, d),
        onEdit: (n, ic, c, dur, notif) => onEdit(h, n, ic, c, dur, notif),
        onDelete: () { onDelete(h.id); Navigator.pop(ctx); },
        onEditPressed: () => _showSheet(ctx, existing: h),
      )));

  void _showSheet(BuildContext ctx, {Habit? existing}) {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    int iconCode = existing?.iconCode ?? _habitIcons.first.codePoint;
    Color color  = existing?.color ?? nextColor();
    // Start date only editable when creating; editing keeps the original date
    DateTime startDate = existing?.createdAt ?? DateTime.now();
    int? durationMinutes = existing?.durationMinutes;
    TimeOfDay? notificationTime = existing?.notificationTime;

    showModalBottomSheet(
      context: ctx, isScrollControlled: true, useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (innerCtx, scrollController) => ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            color: _kCard,
            child: StatefulBuilder(
              builder: (sheetCtx, setM) {
                final kb = MediaQuery.of(sheetCtx).viewInsets.bottom;
                return SingleChildScrollView(
                  controller: scrollController,
                  padding: EdgeInsets.fromLTRB(24, 12, 24, math.max(kb, 24) + 8),
                  child: Column(mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: Container(width: 40, height: 3,
                  margin: const EdgeInsets.only(bottom: 22), color: _kBorder)),
              Text(existing == null ? 'NEW PRACTICE' : 'EDIT PRACTICE',
                  style: _inter(size: 11, weight: FontWeight.w700,
                      color: _kGreen, spacing: 2.2)),
              const SizedBox(height: 5),
              Text(existing == null
                  ? 'Choose an icon and name your discipline.'
                  : 'Adjust this practice.',
                  style: _inter(size: 14, color: _kTextSec)),
              const SizedBox(height: 22),
              Text('ICON', style: _inter(size: 10, weight: FontWeight.w700,
                  color: _kTextDim, spacing: 2.0)),
              const SizedBox(height: 10),
              // Icon grid
              GridView.count(
                crossAxisCount: 5, shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8, mainAxisSpacing: 8,
                children: _habitIcons.map((ic) {
                  final selected = ic.codePoint == iconCode;
                  return GestureDetector(
                    onTap: () => setM(() => iconCode = ic.codePoint),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(
                        color: selected ? color.withAlpha(22) : _kShell,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: selected ? color : Colors.transparent, width: 1.5),
                      ),
                      child: Center(child: Icon(ic,
                          color: selected ? color : _kTextDim, size: 24)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text('COLOR', style: _inter(size: 10, weight: FontWeight.w700,
                  color: _kTextDim, spacing: 2.0)),
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 8, children: _palette.map((c) =>
                GestureDetector(
                  onTap: () => setM(() => color = c),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 30, height: 30,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle,
                        border: color == c
                            ? Border.all(color: _kText, width: 2.5) : null,
                        boxShadow: color == c
                            ? [BoxShadow(color: c.withAlpha(80), blurRadius: 8)] : null),
                  ),
                )).toList()),
              const SizedBox(height: 20),
              Text('NAME', style: _inter(size: 10, weight: FontWeight.w700,
                  color: _kTextDim, spacing: 2.0)),
              const SizedBox(height: 8),
              TextField(
                controller: ctrl, autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                style: _inter(size: 16, color: _kText),
                decoration: InputDecoration(
                  hintText: 'e.g. Morning run, Evening reading…',
                  hintStyle: _inter(size: 15, color: _kTextDim),
                  filled: true, fillColor: _kShell,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: color, width: 1.5)),
                ),
              ),
              // Duration picker — iPhone-style wheel
              const SizedBox(height: 20),
              Row(children: [
                Text('TIMER', style: _inter(size: 10,
                    weight: FontWeight.w700, color: _kTextDim, spacing: 2.0)),
                const Spacer(),
                // Toggle on/off
                GestureDetector(
                  onTap: () => setM(() {
                    if (durationMinutes != null) {
                      durationMinutes = null;
                    } else {
                      durationMinutes = 10; // default
                    }
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 46, height: 26,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: durationMinutes != null ? color : _kBorder,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 200),
                      alignment: durationMinutes != null
                          ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(width: 20, height: 20,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle)),
                    ),
                  ),
                ),
              ]),
              if (durationMinutes != null) ...[
                const SizedBox(height: 12),
                _WheelDurationPicker(
                  initialMinutes: durationMinutes!,
                  accentColor: color,
                  onChanged: (v) => setM(() => durationMinutes = v),
                ),
              ],
              // Reminder
              const SizedBox(height: 20),
              Row(children: [
                Text('REMINDER', style: _inter(size: 10, weight: FontWeight.w700,
                    color: _kTextDim, spacing: 2.0)),
                const Spacer(),
                GestureDetector(
                  onTap: () => setM(() {
                    notificationTime = notificationTime != null
                        ? null
                        : const TimeOfDay(hour: 8, minute: 0);
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 46, height: 26,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: notificationTime != null ? color : _kBorder,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 200),
                      alignment: notificationTime != null
                          ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(width: 20, height: 20,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle)),
                    ),
                  ),
                ),
              ]),
              if (notificationTime != null) ...[
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: sheetCtx,
                      initialTime: notificationTime!,
                      builder: (ctx, child) => Theme(
                        data: Theme.of(ctx).copyWith(
                          colorScheme: ColorScheme.light(primary: color),
                        ),
                        child: child!,
                      ),
                    );
                    if (picked != null) setM(() => notificationTime = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: _kShell,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: color, width: 1.5),
                    ),
                    child: Row(children: [
                      Icon(Icons.access_time_rounded, size: 16, color: _kTextSec),
                      const SizedBox(width: 10),
                      Text(notificationTime!.format(sheetCtx),
                          style: _inter(size: 15, color: _kText)),
                      const Spacer(),
                      Text('TAP TO CHANGE', style: _inter(
                          size: 9, color: _kTextDim, spacing: 1.0)),
                    ]),
                  ),
                ),
              ],
              // Start date picker — only when creating a new habit
              if (existing == null) ...[
                const SizedBox(height: 20),
                Text('START DATE', style: _inter(size: 10, weight: FontWeight.w700,
                    color: _kTextDim, spacing: 2.0)),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: sheetCtx,
                      initialDate: startDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      helpText: 'When did you start this practice?',
                      builder: (ctx, child) => Theme(
                        data: Theme.of(ctx).copyWith(
                          colorScheme: ColorScheme.light(primary: color),
                        ),
                        child: child!,
                      ),
                    );
                    if (picked != null) setM(() => startDate = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: _kShell,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: startDate.isAtSameMomentAs(DateTime(
                          DateTime.now().year, DateTime.now().month, DateTime.now().day))
                          ? Colors.transparent : color, width: 1.5),
                    ),
                    child: Row(children: [
                      Icon(Icons.calendar_today_rounded, size: 16,
                          color: _kTextSec),
                      const SizedBox(width: 10),
                      Text(_formatStartDate(startDate),
                          style: _inter(size: 15, color: _kText)),
                      const Spacer(),
                      Text('TAP TO CHANGE', style: _inter(
                          size: 9, color: _kTextDim, spacing: 1.0)),
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(width: double.infinity, height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: _kGreen,
                      foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  onPressed: () {
                    final name = ctrl.text.trim();
                    if (name.isEmpty) return;
                    existing != null
                        ? onEdit(existing, name, iconCode, color, durationMinutes, notificationTime)
                        : onAdd(name, iconCode, color, startDate, durationMinutes, notificationTime);
                    Navigator.pop(sheetCtx);
                  },
                  child: Text(existing == null ? 'BEGIN PRACTICE' : 'SAVE CHANGES',
                      style: _inter(size: 13, weight: FontWeight.w700,
                          color: Colors.white, spacing: 1.5)),
                )),
            ]),
          );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final activeHabits = habits.where((h) => h.existedOn(selectedDay)).toList();
    final completed = activeHabits.where((h) => h.isCompletedOn(selectedDay)).length;
    final total = activeHabits.length;
    final pct = total > 0 ? completed / total : 0.0;
    final cols = MediaQuery.of(context).size.width >= 600 ? 3 : 2;
    final bp = MediaQuery.of(context).padding.bottom;
    final q = _todayQuote();

    return Scaffold(
      backgroundColor: _kBg,
      body: Column(children: [
        Container(
          color: _kCard,
          padding: EdgeInsets.fromLTRB(22, topPad + 16, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_salutation().toUpperCase(), style: _inter(size: 10,
                    weight: FontWeight.w600, color: _kTextDim, spacing: 2.0)),
                const SizedBox(height: 4),
                Text(_dateLabel(selectedDay), style: _playfair(size: 22, color: _kText)),
              ])),
              const SizedBox(width: 12),
              Row(children: [
                _DayBtn(icon: Icons.chevron_left,
                    onTap: () => onDayChanged(
                        selectedDay.subtract(const Duration(days: 1)))),
                const SizedBox(width: 6),
                _DayBtn(icon: Icons.chevron_right,
                    onTap: _isToday(selectedDay) ? null
                        : () => onDayChanged(
                            selectedDay.add(const Duration(days: 1)))),
              ]),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: pct, minHeight: 3, backgroundColor: _kBorder,
                    valueColor: AlwaysStoppedAnimation<Color>(
                        pct >= 1.0 ? _kGold : _kGreen),
                  ))),
              const SizedBox(width: 14),
              RichText(text: TextSpan(children: [
                TextSpan(text: '$completed', style: _inter(
                    size: 15, weight: FontWeight.w700, color: _kGreen)),
                TextSpan(text: '  of  $total', style: _inter(
                    size: 13, color: _kTextDim)),
              ])),
            ]),
          ]),
        ),
        // Quote card
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          decoration: BoxDecoration(color: _kGreen,
              borderRadius: BorderRadius.circular(12)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 2, height: 40, color: Colors.white.withAlpha(60)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('"${q.$1}"', style: GoogleFonts.playfairDisplay(
                  fontSize: 13, color: Colors.white,
                  fontStyle: FontStyle.italic, height: 1.55)),
              const SizedBox(height: 7),
              Text('— ${q.$2}'.toUpperCase(), style: _inter(
                  size: 9, weight: FontWeight.w600,
                  color: Colors.white60, spacing: 1.5)),
            ])),
          ]),
        ),
        Expanded(
          child: activeHabits.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 64, height: 64,
                      decoration: BoxDecoration(color: _kShell,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _kBorder)),
                      child: Icon(Icons.add_task_rounded, color: _kGreenMd, size: 32)),
                  const SizedBox(height: 16),
                  Text('NO PRACTICES YET', style: _inter(
                      size: 12, weight: FontWeight.w700, color: _kTextDim, spacing: 2.0)),
                  const SizedBox(height: 6),
                  Text('Begin your discipline below.',
                      style: _inter(size: 14, color: _kTextDim)),
                ]))
              : GridView.builder(
                  padding: EdgeInsets.fromLTRB(14, 14, 14, bp + 88),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols, crossAxisSpacing: 12,
                      mainAxisSpacing: 12, childAspectRatio: 0.86),
                  itemCount: activeHabits.length,
                  itemBuilder: (ctx, i) {
                    final h = activeHabits[i];
                    return _HabitCard(
                      habit: h, selectedDay: selectedDay,
                      onTap: () {
                        final isDone = h.isCompletedOn(selectedDay);
                        if (h.durationMinutes != null && !isDone) {
                          Navigator.push(ctx, MaterialPageRoute(
                            builder: (_) => _TimerPage(
                              habit: h,
                              onComplete: () => onToggle(h, selectedDay),
                            ),
                          ));
                        } else {
                          onToggle(h, selectedDay);
                        }
                      },
                      onLongPress: () => _openDetail(ctx, h),
                      onEdit: () => _showSheet(ctx, existing: h),
                    );
                  },
                ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showSheet(context),
        backgroundColor: _kGreen, elevation: 2,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: Text('ADD PRACTICE', style: _inter(size: 12,
            weight: FontWeight.w700, color: Colors.white, spacing: 1.2)),
      ),
    );
  }
}

class _DayBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _DayBtn({required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(width: 36, height: 36,
        decoration: BoxDecoration(color: _kShell,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _kBorder)),
        child: Icon(icon,
            color: onTap == null ? _kBorder : _kTextSec, size: 20)),
  );
}

// ─── Habit card with laurel wreath ────────────────────────────────────────────

class _HabitCard extends StatelessWidget {
  final Habit habit;
  final DateTime selectedDay;
  final VoidCallback onTap, onLongPress, onEdit;

  const _HabitCard({required this.habit, required this.selectedDay,
      required this.onTap, required this.onLongPress, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final done   = habit.isCompletedOn(selectedDay);
    final streak = habit.currentStreak;
    final isDark = SettingsService.isDark;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(
          color: done ? habit.color.withAlpha(isDark ? 30 : 10) : _kCard,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: done ? habit.color.withAlpha(isDark ? 180 : 100) : _kBorder,
              width: done ? 1.5 : 1),
          boxShadow: done ? null : _kShadow,
        ),
        child: Column(children: [
          Expanded(
            child: Stack(children: [
              // Wreath painter fills the whole card area
              Positioned.fill(child: CustomPaint(
                  painter: _WreathPainter(done: done, color: habit.color))),
              // Edit button top-right
              Positioned(top: 8, right: 8,
                child: GestureDetector(
                  onTap: onEdit,
                  child: Container(width: 26, height: 26,
                      decoration: BoxDecoration(color: _kCard,
                          shape: BoxShape.circle,
                          border: Border.all(color: _kBorder),
                          boxShadow: const [BoxShadow(
                              color: Color(0x0A000000), blurRadius: 4)]),
                      child: Icon(Icons.edit_rounded,
                          color: _kTextDim, size: 13)),
                ),
              ),
              // Central icon
              Center(child: LayoutBuilder(builder: (_, c) {
                final sz = math.min(c.maxWidth, c.maxHeight);
                final circleR = sz * 0.27;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: circleR * 2,
                  height: circleR * 2,
                  decoration: BoxDecoration(
                    color: isDark
                        ? habit.color.withAlpha(done ? 90 : 65)
                        : (done ? habit.color.withAlpha(16) : _kShell),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: isDark
                            ? habit.color.withAlpha(done ? 200 : 130)
                            : (done ? habit.color.withAlpha(80) : _kBorder)),
                  ),
                  child: done
                      ? Column(mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(habit.icon,
                                color: isDark ? Colors.white : habit.color,
                                size: circleR * 0.70),
                            const SizedBox(height: 3),
                            Text('DONE', style: _inter(
                                size: circleR * 0.22,
                                weight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white.withAlpha(200)
                                    : habit.color,
                                spacing: 1.0)),
                          ])
                      : Icon(habit.icon,
                            color: isDark
                                ? Colors.white.withAlpha(210)
                                : habit.color.withAlpha(220),
                            size: circleR * 1.05),
                );
              })),
            ]),
          ),
          // Name + streak — fixed height so wreath/circle are same size on all cards
          SizedBox(
            height: 76,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(habit.name,
                      style: _inter(size: 13, weight: FontWeight.w700,
                          color: _kText, spacing: 0.8),
                      textAlign: TextAlign.center,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (habit.durationMinutes != null) ...[
                    const SizedBox(height: 3),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.timer_outlined, size: 11, color: _kTextDim),
                      const SizedBox(width: 3),
                      Text('${habit.durationMinutes} MIN',
                          style: _inter(size: 9, color: _kTextDim,
                              weight: FontWeight.w600, spacing: 0.8)),
                    ]),
                  ],
                  if (streak > 0) ...[
                    const SizedBox(height: 3),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(_toRoman(streak),
                          style: _playfair(size: 13, color: habit.color)),
                      const SizedBox(width: 5),
                      Text('DAYS', style: _inter(size: 8,
                          weight: FontWeight.w600, color: _kTextDim, spacing: 1.0)),
                    ]),
                  ],
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ─── Laurel wreath painter ────────────────────────────────────────────────────
// Two cubic Bezier branches, each with N leaves.
// Leaf outward direction = left-hand normal of the branch tangent (left branch)
// or right-hand normal (right branch).
// Rotation formula: canvas.rotate(θ) maps local (0,−1) → (sin θ, −cos θ).
// To point tip in direction (nx,ny): θ = atan2(nx, −ny).

class _WreathPainter extends CustomPainter {
  final bool done;
  final Color color;
  const _WreathPainter({required this.done, required this.color});

  // i=0,1 have no leaves (bare stem bottom touching oval); leaves from i=2.
  static const _lx = [82.0, 73.0, 49.0, 31.0, 21.0, 21.0, 31.0, 49.0];
  static const _ly = [171.0, 170.0, 156.0, 135.0, 109.0, 81.0, 55.0, 34.0];
  static const int _n = 8;
  static const int _leafStart = 2;

  // Leaf A: +30° CCW from branch tangent (left of branch)
  // Leaf B: −30° CW from branch tangent (right of branch)
  static const _c30 = 0.86603; // cos 30°
  static const _s30 = 0.50000; // sin 30°

  // Leaves shifted ±_stagger perpendicular to branch, ±_fwd along branch.
  static const _stagger = 9.0; // perpendicular offset from branch to leaf centre

  @override
  void paint(Canvas canvas, Size size) {
    final s  = math.min(size.width, size.height) * 0.95;
    final cx = size.width  / 2;
    final cy = size.height / 2;
    final lh = s * 0.108;
    final lw = s * 0.034;

    final wreathDone = SettingsService.isDark
        ? const Color(0xFFCDCDCD)   // silver
        : const Color(0xFFB8860B);  // dark gold
    final leafC = done ? wreathDone              : color.withAlpha(55);
    final stemC = done ? wreathDone.withAlpha(210) : color.withAlpha(45);
    final ovalC = leafC;

    // ── Bottom oval ───────────────────────────────────────────────────────
    final ribNy = (_ly[0] - 95.0) / 190.0;
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(cx, cy + ribNy * s - s * 0.001),
            width: s * 0.17, height: s * 0.065),
        Paint()..color = ovalC..style = PaintingStyle.fill);

    // ── Branch stems ──────────────────────────────────────────────────────
    _drawStem(canvas, cx, cy, s, true,  stemC);
    _drawStem(canvas, cx, cy, s, false, stemC);

    // ── Leaves ────────────────────────────────────────────────────────────
    for (int i = _leafStart; i < _n; i++) {
      final c = leafC;

      // Branch tangent at node i
      final i0 = i == 0    ? 0    : i - 1;
      final i1 = i == _n-1 ? _n-1 : i + 1;
      double tx = _lx[i1] - _lx[i0];
      double ty = _ly[i1] - _ly[i0];
      final tl = math.sqrt(tx * tx + ty * ty);
      tx /= tl;  ty /= tl;

      final nx0 = (_lx[i] - 100.0) / 200.0;
      final ny0 = (_ly[i] -  95.0) / 190.0;

      if (i == _n - 1) {
        // Terminal leaf: single leaf parallel to branch (along tangent)
        final rot = math.atan2(tx, -ty);
        _leaf(canvas, cx + nx0*s, cy + ny0*s,  rot, lh, lw, c);
        _leaf(canvas, cx - nx0*s, cy + ny0*s, -rot, lh, lw, c);
        continue;
      }

      // Shift each leaf perpendicularly away from branch centre (branch = axis of symmetry)
      final axV = _lx[i] + 5.7 * ty;   // leaf A: left of branch
      final ayV = _ly[i] - 5.7 * tx;
      final bxV = _lx[i] - _stagger * ty;   // leaf B: right of branch
      final byV = _ly[i] + _stagger * tx;

      // Leaf A: +30° CCW from tangent (left of branch)
      final dxA =  tx*_c30 + ty*_s30;
      final dyA = -tx*_s30 + ty*_c30;
      // Leaf B: −30° CW from tangent (right of branch)
      final dxB =  tx*_c30 - ty*_s30;
      final dyB =  tx*_s30 + ty*_c30;

      final rA = math.atan2(dxA, -dyA);
      final rB = math.atan2(dxB, -dyB);

      final nxA = (axV - 100.0) / 200.0;
      final nyA = (ayV -  95.0) / 190.0;
      final nxB = (bxV - 100.0) / 200.0;
      final nyB = (byV -  95.0) / 190.0;

      // Left branch
      _leaf(canvas, cx + nxA*s, cy + nyA*s, rA, lh, lw, c);
      _leaf(canvas, cx + nxB*s, cy + nyB*s, rB, lh, lw, c);
      // Right branch (horizontal mirror → negate x-offsets and rotations)
      _leaf(canvas, cx - nxA*s, cy + nyA*s, -rA, lh, lw, c);
      _leaf(canvas, cx - nxB*s, cy + nyB*s, -rB, lh, lw, c);
    }
  }

  void _drawStem(Canvas canvas, double cx, double cy, double s,
                 bool isLeft, Color c) {
    final sign = isLeft ? 1.0 : -1.0;
    final stemN = _n - 1; // stem base stops one node before the top leaf
    // Generate all _n points so we can interpolate into the last segment
    final pts = List.generate(_n, (i) => Offset(
      cx + sign * (_lx[i] - 100.0) / 200.0 * s,
      cy         + (_ly[i] -  95.0) / 190.0 * s,
    ));
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    final halfTop = pts[stemN - 1] * 0.4 + pts[stemN] * 0.6;
    for (int i = 1; i < stemN; i++) {
      if (i < stemN - 1) {
        final mid = (pts[i] + pts[i + 1]) / 2;
        path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
      } else {
        // End with a bezier to the midpoint of the last segment — smooth, no kink
        path.quadraticBezierTo(pts[i].dx, pts[i].dy, halfTop.dx, halfTop.dy);
      }
    }
    canvas.drawPath(path, Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.018
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
  }

  void _leaf(Canvas canvas, double x, double y, double rot,
             double lh, double lw, Color c) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(rot);
    final path = Path()
      ..moveTo(0, -lh)
      ..cubicTo( lw*0.85, -lh*0.48,  lw*0.90,  lh*0.12, 0,  lh*0.52)
      ..cubicTo(-lw*0.90,  lh*0.12, -lw*0.85, -lh*0.48, 0, -lh);
    canvas.drawPath(path,
        Paint()..color = c..style = PaintingStyle.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WreathPainter o) =>
      o.done != done || o.color != color;
}

// ─── Wheel duration picker (iPhone-style) ────────────────────────────────────

class _WheelDurationPicker extends StatefulWidget {
  final int initialMinutes;
  final Color accentColor;
  final ValueChanged<int> onChanged;
  const _WheelDurationPicker({
    required this.initialMinutes,
    required this.accentColor,
    required this.onChanged,
  });
  @override
  State<_WheelDurationPicker> createState() => _WheelDurationPickerState();
}

class _WheelDurationPickerState extends State<_WheelDurationPicker> {
  late int _hours;
  late int _mins;
  late FixedExtentScrollController _hCtrl;
  late FixedExtentScrollController _mCtrl;

  @override
  void initState() {
    super.initState();
    _hours = widget.initialMinutes ~/ 60;
    _mins  = widget.initialMinutes  % 60;
    _hCtrl = FixedExtentScrollController(initialItem: _hours);
    _mCtrl = FixedExtentScrollController(initialItem: _mins);
  }

  @override
  void didUpdateWidget(_WheelDurationPicker old) {
    super.didUpdateWidget(old);
    if (old.initialMinutes != widget.initialMinutes) {
      _hours = widget.initialMinutes ~/ 60;
      _mins  = widget.initialMinutes  % 60;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _hCtrl.jumpToItem(_hours);
          _mCtrl.jumpToItem(_mins);
        }
      });
    }
  }

  @override
  void dispose() {
    _hCtrl.dispose();
    _mCtrl.dispose();
    super.dispose();
  }

  void _notify() {
    final total = _hours * 60 + _mins;
    widget.onChanged(total > 0 ? total : 1);
  }

  String _totalLabel() {
    if (_hours == 0) return '$_mins min';
    if (_mins  == 0) return '${_hours}h';
    return '${_hours}h $_mins min';
  }

  @override
  Widget build(BuildContext context) {
    const itemH = 44.0;
    const visibleCount = 3;
    const wheelH = itemH * visibleCount;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Total label
      Center(
        child: Text(_totalLabel(), style: _inter(
            size: 13, weight: FontWeight.w600,
            color: widget.accentColor, spacing: 0.5)),
      ),
      const SizedBox(height: 8),

      // Wheels
      Container(
        height: wheelH,
        decoration: BoxDecoration(
          color: _kShell,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Stack(children: [
          // Center highlight bar
          Center(
            child: Container(
              height: itemH,
              decoration: BoxDecoration(
                color: widget.accentColor.withAlpha(18),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          Row(children: [
            // Hours wheel
            Expanded(child: ListWheelScrollView.useDelegate(
              controller: _hCtrl,
              itemExtent: itemH,
              diameterRatio: 1.6,
              perspective: 0.003,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) {
                setState(() => _hours = i);
                _notify();
              },
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: 24,
                builder: (_, i) => Center(child: Text(
                  '$i h',
                  style: _inter(
                    size: 19,
                    weight: _hours == i ? FontWeight.w700 : FontWeight.w400,
                    color: _hours == i ? _kText : _kTextDim,
                  ),
                )),
              ),
            )),
            // Divider
            Container(width: 1, height: wheelH * 0.6, color: _kBorder),
            // Minutes wheel
            Expanded(child: ListWheelScrollView.useDelegate(
              controller: _mCtrl,
              itemExtent: itemH,
              diameterRatio: 1.6,
              perspective: 0.003,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) {
                setState(() => _mins = i);
                _notify();
              },
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: 60,
                builder: (_, i) => Center(child: Text(
                  '${i.toString().padLeft(2, '0')} min',
                  style: _inter(
                    size: 19,
                    weight: _mins == i ? FontWeight.w700 : FontWeight.w400,
                    color: _mins == i ? _kText : _kTextDim,
                  ),
                )),
              ),
            )),
          ]),
        ]),
      ),
    ]);
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// TIMER PAGE
// ═══════════════════════════════════════════════════════════════════════════════

class _TimerPage extends StatefulWidget {
  final Habit habit;
  final VoidCallback onComplete;
  const _TimerPage({required this.habit, required this.onComplete});

  @override
  State<_TimerPage> createState() => _TimerPageState();
}

class _TimerPageState extends State<_TimerPage> {
  late int _total;
  late int _remaining;
  Timer? _ticker;
  bool _running = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _total = (widget.habit.durationMinutes ?? 1) * 60;
    _remaining = _total;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(SettingsService.stopCompletionFeedback());
    super.dispose();
  }

  void _start() {
    setState(() => _running = true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_remaining <= 1) {
        _ticker?.cancel();
        setState(() { _remaining = 0; _running = false; _finished = true; });
        unawaited(SettingsService.playCompletionFeedback());
      } else {
        setState(() => _remaining--);
      }
    });
  }

  void _pause() {
    _ticker?.cancel();
    setState(() => _running = false);
  }

  void _reset() {
    _ticker?.cancel();
    setState(() { _remaining = _total; _running = false; _finished = false; });
  }

  void _complete() {
    unawaited(SettingsService.stopCompletionFeedback());
    widget.onComplete();
    Navigator.pop(context);
  }

  String _fmt(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final progress = _total > 0 ? (_total - _remaining) / _total : 0.0;
    final c = widget.habit.color;

    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          // App bar
          Padding(
            padding: EdgeInsets.fromLTRB(4, topPad > 0 ? 0 : 8, 12, 0),
            child: Row(children: [
              IconButton(
                icon: Icon(Icons.arrow_back_ios_new_rounded,
                    size: 20, color: _kText),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(child: Text(widget.habit.name,
                  style: _inter(size: 13, weight: FontWeight.w700,
                      color: _kText, spacing: 1.5),
                  textAlign: TextAlign.center)),
              const SizedBox(width: 48),
            ]),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Duration label
                Text('${widget.habit.durationMinutes} MINUTE PRACTICE',
                    style: _inter(size: 11, weight: FontWeight.w600,
                        color: _kTextDim, spacing: 2.0)),
                const SizedBox(height: 40),

                // Timer ring
                SizedBox(
                  width: 240, height: 240,
                  child: Stack(alignment: Alignment.center, children: [
                    CustomPaint(
                      size: const Size(240, 240),
                      painter: _TimerRingPainter(
                          progress: progress, color: c, finished: _finished),
                    ),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_fmt(_remaining),
                          style: _playfair(size: 52, color: _kText)),
                      if (_finished) ...[
                        const SizedBox(height: 6),
                        Text('COMPLETE', style: _inter(size: 11,
                            weight: FontWeight.w700, color: c, spacing: 1.5)),
                      ],
                    ]),
                  ]),
                ),
                const SizedBox(height: 48),

                // Controls
                if (_finished)
                  SizedBox(
                    width: 200, height: 52,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: c, foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14))),
                      onPressed: _complete,
                      icon: const Icon(Icons.check_rounded),
                      label: Text('MARK AS DONE', style: _inter(
                          size: 13, weight: FontWeight.w700,
                          color: Colors.white, spacing: 1.0)),
                    ),
                  )
                else
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    // Reset
                    GestureDetector(
                      onTap: _reset,
                      child: Container(
                        width: 52, height: 52,
                        decoration: BoxDecoration(
                            color: _kCard, shape: BoxShape.circle,
                            border: Border.all(color: _kBorder),
                            boxShadow: _kShadow),
                        child: Icon(Icons.replay_rounded,
                            color: _kTextSec, size: 22),
                      ),
                    ),
                    const SizedBox(width: 20),
                    // Play / Pause
                    GestureDetector(
                      onTap: _running ? _pause : _start,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 72, height: 72,
                        decoration: BoxDecoration(
                            color: c, shape: BoxShape.circle,
                            boxShadow: [BoxShadow(
                                color: c.withAlpha(80),
                                blurRadius: 16, offset: const Offset(0, 4))]),
                        child: Icon(
                          _running
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white, size: 36),
                      ),
                    ),
                    const SizedBox(width: 20),
                    // Skip to done
                    GestureDetector(
                      onTap: _complete,
                      child: Container(
                        width: 52, height: 52,
                        decoration: BoxDecoration(
                            color: _kCard, shape: BoxShape.circle,
                            border: Border.all(color: _kBorder),
                            boxShadow: _kShadow),
                        child: Icon(Icons.check_rounded,
                            color: c, size: 22),
                      ),
                    ),
                  ]),

                const SizedBox(height: 24),
                Text(
                  _finished
                      ? 'Well done. Press the button to record this practice.'
                      : 'Press ✓ to mark done without waiting.',
                  style: _inter(size: 12, color: _kTextDim),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final bool finished;
  const _TimerRingPainter(
      {required this.progress, required this.color, required this.finished});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final stroke = size.width * 0.065;
    final radius = (size.width - stroke) / 2;

    // Background track
    canvas.drawCircle(Offset(cx, cy), radius,
        Paint()
          ..color = color.withAlpha(30)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke);

    // Progress arc
    if (progress > 0.005) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = finished ? color : color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_TimerRingPainter o) =>
      o.progress != progress || o.finished != finished;
}

// ─── Ring painter (used in detail page only) ──────────────────────────────────

class _RingPainter extends CustomPainter {
  final double progress;
  final bool done;
  final Color color;
  const _RingPainter({required this.progress, required this.done, required this.color});
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.07;
    final radius = (size.width - stroke) / 2;
    canvas.drawCircle(center, radius, Paint()
      ..color = color.withAlpha(40)
      ..style = PaintingStyle.stroke..strokeWidth = stroke);
    final eff = (done && progress < 0.05) ? 0.05 : progress;
    if (eff > 0.01) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius),
          -math.pi / 2, 2 * math.pi * eff, false,
          Paint()..color = color..style = PaintingStyle.stroke
            ..strokeWidth = stroke..strokeCap = StrokeCap.round);
    }
  }
  @override
  bool shouldRepaint(_RingPainter o) =>
      o.progress != progress || o.done != done || o.color != color;
}

// ═══════════════════════════════════════════════════════════════════════════════
// HABIT DETAIL PAGE
// ═══════════════════════════════════════════════════════════════════════════════

class HabitDetailPage extends StatefulWidget {
  final Habit habit;
  final void Function(DateTime) onToggle;
  final void Function(String, int, Color, int?, TimeOfDay?) onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onEditPressed;
  const HabitDetailPage({super.key, required this.habit, required this.onToggle,
      required this.onEdit, required this.onDelete, this.onEditPressed});
  @override
  State<HabitDetailPage> createState() => _HabitDetailPageState();
}

class _HabitDetailPageState extends State<HabitDetailPage> {
  CalendarFormat _format = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  List<Object> _events(DateTime d) =>
      widget.habit.isCompletedOn(d) ? <Object>[1] : <Object>[];

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    final rate30 = h.completionRate(30);
    final doneToday = h.isCompletedOn(DateTime.now());
    final topPad = MediaQuery.of(context).padding.top;
    final bp = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: _kBg,
      body: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: bp + 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(color: _kCard,
            padding: EdgeInsets.fromLTRB(4, topPad + 8, 12, 12),
            child: Row(children: [
              IconButton(icon: Icon(Icons.arrow_back_ios_new_rounded,
                  size: 18, color: _kText),
                  onPressed: () => Navigator.pop(context)),
              Expanded(child: Text(h.name,
                  style: _inter(size: 13, weight: FontWeight.w700,
                      color: _kText, spacing: 2.0),
                  textAlign: TextAlign.center)),
              if (widget.onEditPressed != null)
                IconButton(
                  icon: Icon(Icons.edit_rounded, size: 20, color: _kTextDim),
                  onPressed: widget.onEditPressed,
                ),
              IconButton(icon: Icon(Icons.delete_outline_rounded,
                  size: 20, color: _kTextDim),
                  onPressed: () => showDialog(context: context,
                    builder: (ctx) => AlertDialog(backgroundColor: _kCard,
                      title: Text('Delete practice?',
                          style: _playfair(size: 17, color: _kText)),
                      content: Text('«${h.name}» will be permanently removed.',
                          style: _inter(size: 14, color: _kTextSec)),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx),
                            child: Text('CANCEL', style: _inter(size: 12,
                                weight: FontWeight.w600, color: _kTextDim, spacing: 1.0))),
                        TextButton(onPressed: () { Navigator.pop(ctx); widget.onDelete(); },
                            child: Text('DELETE', style: _inter(size: 12,
                                weight: FontWeight.w700, color: Colors.red, spacing: 1.0))),
                      ]),
                  )),
            ])),
          const SizedBox(height: 24),
          Center(child: SizedBox(width: 170, height: 170,
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(size: const Size(170, 170),
                  painter: _RingPainter(
                      progress: rate30, done: doneToday, color: h.color)),
              Container(width: 124, height: 124,
                  decoration: BoxDecoration(color: _kShell, shape: BoxShape.circle,
                      border: Border.all(color: _kBorder)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(h.icon, color: h.color, size: 38),
                    const SizedBox(height: 6),
                    if (doneToday)
                      Icon(Icons.check_rounded, color: h.color, size: 22)
                    else
                      Text('${(rate30 * 100).round()}%',
                          style: _playfair(size: 18, color: h.color)),
                  ])),
            ]))),
          const SizedBox(height: 28),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(color: _kCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder)),
              child: Column(children: [
                _LedgerRow('CURRENT STREAK', _toRoman(h.currentStreak), h.color),
                Divider(height: 1, color: _kBorder),
                _LedgerRow('BEST STREAK', _toRoman(h.bestStreak), _kGold),
                Divider(height: 1, color: _kBorder),
                _LedgerRow('30-DAY RATE', '${(rate30 * 100).round()}%', _kGreenMd),
                Divider(height: 1, color: _kBorder),
                _LedgerRow('TOTAL DONE', '${h.totalCompletions}', _kTextSec),
              ]),
            )),
          const SizedBox(height: 20),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: _kCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LAST 28 DAYS', style: _inter(size: 10,
                    weight: FontWeight.w700, color: _kTextDim, spacing: 2.0)),
                const SizedBox(height: 14),
                _Grid28(habit: h),
              ]))),
          const SizedBox(height: 16),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              decoration: BoxDecoration(color: _kCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder)),
              child: ClipRRect(borderRadius: BorderRadius.circular(12),
                child: TableCalendar<Object>(
                  firstDay: DateTime(2020), lastDay: DateTime(2030),
                  focusedDay: _focusedDay, calendarFormat: _format,
                  eventLoader: _events,
                  onDaySelected: (sel, foc) => setState(() {
                    _focusedDay = foc; widget.onToggle(sel);
                  }),
                  onFormatChanged: (f) => setState(() => _format = f),
                  onPageChanged: (f) => _focusedDay = f,
                  headerStyle: HeaderStyle(titleCentered: true,
                    titleTextStyle: _playfair(size: 15),
                    leftChevronIcon: Icon(Icons.chevron_left_rounded, color: _kTextSec),
                    rightChevronIcon: Icon(Icons.chevron_right_rounded, color: _kTextSec),
                    formatButtonDecoration: BoxDecoration(color: _kGreen,
                        borderRadius: BorderRadius.circular(6)),
                    formatButtonTextStyle: _inter(size: 11, color: Colors.white, spacing: 0.5)),
                  calendarStyle: CalendarStyle(
                    defaultTextStyle: _inter(size: 13, color: _kText),
                    weekendTextStyle: _inter(size: 13, color: _kTextSec),
                    outsideTextStyle: _inter(size: 13, color: _kTextDim),
                    todayDecoration: BoxDecoration(border: Border.all(color: _kGreen, width: 1.5),
                        shape: BoxShape.circle),
                    todayTextStyle: _inter(size: 13, weight: FontWeight.w700, color: _kGreen),
                    selectedDecoration: BoxDecoration(color: h.color, shape: BoxShape.circle),
                    selectedTextStyle: _inter(size: 13, weight: FontWeight.w700, color: Colors.white),
                    markerDecoration: BoxDecoration(color: h.color, shape: BoxShape.circle)),
                )))),
        ]),
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final String label, value;
  final Color valueColor;
  const _LedgerRow(this.label, this.value, this.valueColor);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    child: Row(children: [
      Text(label, style: _inter(size: 11, weight: FontWeight.w600,
          color: _kTextDim, spacing: 1.5)),
      const Spacer(),
      Text(value, style: _playfair(size: 18, color: valueColor)),
    ]),
  );
}

class _Grid28 extends StatelessWidget {
  final Habit habit;
  const _Grid28({required this.habit});
  @override
  Widget build(BuildContext context) {
    final now = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final days = List.generate(28, (i) => now.subtract(Duration(days: 27 - i)));
    const lbl = ['M','T','W','T','F','S','S'];
    final List<DateTime?> padded = [];
    for (int i = 0; i < days.first.weekday - 1; i++) { padded.add(null); }
    padded.addAll(days);
    while (padded.length % 7 != 0) { padded.add(null); }
    return Column(children: [
      Row(children: lbl.map((d) => Expanded(child: Center(child: Text(d,
          style: _inter(size: 10, weight: FontWeight.w600,
              color: _kTextDim, spacing: 0.5))))).toList()),
      const SizedBox(height: 8),
      ...List.generate(padded.length ~/ 7, (row) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(children: List.generate(7, (col) {
          final day = padded[row * 7 + col];
          if (day == null) return const Expanded(child: SizedBox(height: 26));
          final done = habit.isCompletedOn(day);
          return Expanded(child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.5),
            child: AspectRatio(aspectRatio: 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: done ? habit.color : _kShell,
                  borderRadius: BorderRadius.circular(4),
                  border: day == now
                      ? Border.all(color: habit.color, width: 1.5)
                      : Border.all(color: _kBorder)),
                child: done ? const Icon(Icons.check_rounded, color: Colors.white, size: 11) : null,
              )),
          ));
        })))),
    ]);
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PAGE 2 — CALENDAR
// ═══════════════════════════════════════════════════════════════════════════════

class CalendarPage extends StatefulWidget {
  final List<Habit> habits;
  final void Function(Habit, DateTime) onToggle;
  const CalendarPage({super.key, required this.habits, required this.onToggle});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  DateTime _focusedDay  = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  CalendarFormat _format = CalendarFormat.month;

  double _dayRate(DateTime d) {
    final active = widget.habits.where((h) => h.existedOn(d)).toList();
    if (active.isEmpty) return 0;
    return active.where((h) => h.isCompletedOn(d)).length / active.length;
  }

  Widget _cell(DateTime day, {bool outside = false, bool isToday = false, bool isSelected = false}) {
    final rate = _dayRate(day);
    Color? bg;
    if (isSelected) {
      bg = _kGreen;
    } else if (rate > 0) {
      bg = _kGreen.withAlpha(outside ? 18 : (28 + (170 * rate)).round());
    }
    return Container(
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4),
          border: isToday && !isSelected ? Border.all(color: _kGreen, width: 1.5) : null),
      child: Center(child: Text('${day.day}', style: _inter(size: 13,
          weight: (isToday || isSelected) ? FontWeight.w700 : FontWeight.w400,
          color: isSelected ? Colors.white : outside ? _kTextDim : _kText))),
    );
  }

  bool _isToday(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final bp = MediaQuery.of(context).padding.bottom;
    final habits = widget.habits;
    final dayHabits = habits.where((h) => h.existedOn(_selectedDay)).toList();
    final done = dayHabits.where((h) => h.isCompletedOn(_selectedDay)).length;
    const ms = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

    return Scaffold(
      backgroundColor: _kBg,
      body: Column(children: [
        Container(color: _kCard,
          padding: EdgeInsets.fromLTRB(22, topPad + 14, 20, 16),
          child: Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('CALENDAR', style: _inter(size: 10, weight: FontWeight.w700,
                  color: _kTextDim, spacing: 2.0)),
              const SizedBox(height: 4),
              Text('Daily record', style: _playfair(size: 20, color: _kText)),
            ]),
            const Spacer(),
            if (habits.isNotEmpty) Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                  color: done == dayHabits.length ? _kGold.withAlpha(20) : _kShell,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: done == dayHabits.length ? _kGold : _kBorder)),
              child: Text('$done / ${dayHabits.length}', style: _inter(
                  size: 13, weight: FontWeight.w700,
                  color: done == dayHabits.length ? _kGold : _kGreen)),
            ),
          ])),
        Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Text('LESS', style: _inter(size: 9, color: _kTextDim, spacing: 1.0)),
            const SizedBox(width: 6),
            ...[18,55,110,165,210].map((a) => Container(
                width: 12, height: 12, margin: const EdgeInsets.only(left: 4),
                decoration: BoxDecoration(color: _kGreen.withAlpha(a),
                    borderRadius: BorderRadius.circular(2)))),
            const SizedBox(width: 6),
            Text('MORE', style: _inter(size: 9, color: _kTextDim, spacing: 1.0)),
          ])),
        const SizedBox(height: 8),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Container(
            decoration: BoxDecoration(color: _kCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _kBorder)),
            child: ClipRRect(borderRadius: BorderRadius.circular(12),
              child: TableCalendar<Object>(
                firstDay: DateTime(2020), lastDay: DateTime(2030),
                focusedDay: _focusedDay, calendarFormat: _format,
                selectedDayPredicate: (d) => isSameDay(d, _selectedDay),
                onDaySelected: (sel, foc) => setState(() {
                  _selectedDay = sel; _focusedDay = foc;
                }),
                onFormatChanged: (f) => setState(() => _format = f),
                onPageChanged: (f) => _focusedDay = f,
                calendarBuilders: CalendarBuilders(
                  defaultBuilder:  (ctx, d, f) => _cell(d),
                  outsideBuilder:  (ctx, d, f) => _cell(d, outside: true),
                  todayBuilder:    (ctx, d, f) => _cell(d, isToday: true),
                  selectedBuilder: (ctx, d, f) => _cell(d, isSelected: true),
                ),
                headerStyle: HeaderStyle(titleCentered: true,
                  titleTextStyle: _playfair(size: 15),
                  leftChevronIcon: Icon(Icons.chevron_left_rounded, color: _kTextSec),
                  rightChevronIcon: Icon(Icons.chevron_right_rounded, color: _kTextSec),
                  formatButtonDecoration: BoxDecoration(color: _kGreen,
                      borderRadius: BorderRadius.circular(6)),
                  formatButtonTextStyle: _inter(size: 11, color: Colors.white, spacing: 0.5)),
                calendarStyle: const CalendarStyle(markerSize: 0),
              )))),
        const SizedBox(height: 12),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Text(_isToday(_selectedDay) ? 'TODAY'
                : '${ms[_selectedDay.month-1].toUpperCase()} ${_selectedDay.day}',
                style: _inter(size: 11, weight: FontWeight.w700,
                    color: _kTextSec, spacing: 1.5)),
            if (done > 0) ...[
              const SizedBox(width: 10),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: _kGreen.withAlpha(15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _kGreen.withAlpha(50))),
                child: Text('$done DONE', style: _inter(size: 10,
                    weight: FontWeight.w700, color: _kGreen, spacing: 1.0))),
            ],
          ])),
        const SizedBox(height: 8),
        Expanded(
          child: habits.isEmpty
              ? Center(child: Text('NO PRACTICES ADDED',
                  style: _inter(size: 11, color: _kTextDim, spacing: 2.0)))
              : ListView.builder(
                  padding: EdgeInsets.fromLTRB(14, 4, 14, bp + 20),
                  itemCount: dayHabits.length,
                  itemBuilder: (ctx, i) {
                    final h = dayHabits[i];
                    final isDone = h.isCompletedOn(_selectedDay);
                    return GestureDetector(
                      onTap: () => setState(() => widget.onToggle(h, _selectedDay)),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                        decoration: BoxDecoration(
                          color: isDone ? h.color.withAlpha(10) : _kCard,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: isDone ? h.color.withAlpha(80) : _kBorder),
                          boxShadow: isDone ? null : _kShadow),
                        child: Row(children: [
                          Container(width: 38, height: 38,
                              decoration: BoxDecoration(
                                  color: h.color.withAlpha(isDone ? 28 : 16),
                                  shape: BoxShape.circle),
                              child: Icon(h.icon,
                                  color: h.color.withAlpha(isDone ? 220 : 160), size: 20)),
                          const SizedBox(width: 12),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(h.name, style: _inter(size: 11,
                                weight: FontWeight.w700, color: _kText, spacing: 1.2)),
                            if (h.currentStreak > 0) ...[
                              const SizedBox(height: 2),
                              Text('${_toRoman(h.currentStreak)} days in sequence',
                                  style: _inter(size: 11, color: _kTextDim)),
                            ],
                          ])),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 26, height: 26,
                            decoration: BoxDecoration(
                              color: isDone ? h.color : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: isDone ? h.color : _kBorder, width: 1.5)),
                            child: isDone ? const Icon(Icons.check_rounded,
                                color: Colors.white, size: 14) : null),
                        ])),
                    );
                  }),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PAGE 3 — PROGRESS
// ═══════════════════════════════════════════════════════════════════════════════

class ProgressPage extends StatelessWidget {
  final List<Habit> habits;
  const ProgressPage({super.key, required this.habits});

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final bp = MediaQuery.of(context).padding.bottom;
    final now = DateTime.now();
    final totalComp = habits.fold(0, (s, h) => s + h.totalCompletions);
    final maxStreak = habits.fold(0, (s, h) => h.currentStreak > s ? h.currentStreak : s);
    final bestEver  = habits.fold(0, (s, h) => h.bestStreak > s ? h.bestStreak : s);
    final rate7 = habits.isEmpty ? 0.0
        : habits.fold(0.0, (s, h) => s + h.completionRate(7)) / habits.length;
    final weekRates = List.generate(7, (i) {
      final day = DateTime(now.year, now.month, now.day - (6 - i));
      final active = habits.where((h) => h.existedOn(day)).toList();
      if (active.isEmpty) return 0.0;
      return active.where((h) => h.isCompletedOn(day)).length / active.length;
    });
    final weekDays = List.generate(7, (i) =>
        DateTime(now.year, now.month, now.day - (6 - i)));
    const dl = ['M','T','W','T','F','S','S'];
    final gLevel = goldenHabitLevel(habits);
    final vLevel = veteranLevel(habits);
    final pLevel = perfectDayLevel(habits);
    final q = _todayQuote();

    return Scaffold(
      backgroundColor: _kBg,
      body: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: bp + 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(color: _kCard,
            padding: EdgeInsets.fromLTRB(22, topPad + 14, 16, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PROGRESS', style: _inter(size: 10, weight: FontWeight.w700,
                      color: _kTextDim, spacing: 2.0)),
                  const SizedBox(height: 4),
                  Text('Virtus et Disciplina', style: _playfair(size: 22,
                      color: _kText, style: FontStyle.italic)),
                ])),
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => const SettingsPage())),
                  child: Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(
                        color: _kShell, borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _kBorder)),
                    child: Icon(Icons.settings_outlined,
                        color: _kTextSec, size: 20),
                  ),
                ),
              ]),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(color: _kBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kBorder)),
                child: Row(children: [
                  _StatCell('STREAK', _toRoman(maxStreak), isFirst: true),
                  Container(width: 1, height: 52, color: _kBorder),
                  _StatCell('BEST', _toRoman(bestEver)),
                  Container(width: 1, height: 52, color: _kBorder),
                  _StatCell('7-DAY', '${(rate7 * 100).round()}%'),
                  Container(width: 1, height: 52, color: _kBorder),
                  _StatCell('TOTAL', '$totalComp', isLast: true),
                ]),
              ),
            ])),
          const SizedBox(height: 22),
          _SectionLabel('ACTIVITY THIS WEEK'),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: BoxDecoration(color: _kCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder)),
              child: SizedBox(height: 140,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end,
                  children: List.generate(7, (i) {
                    final rate = weekRates[i];
                    final isToday = isSameDay(weekDays[i], now);
                    final barColor = rate >= 1.0 ? _kGold
                        : Color.lerp(_kShell, _kGreen, rate.clamp(0.0, 1.0)) ?? _kGreen;
                    return Expanded(child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        if (rate > 0) Text('${(rate * 100).round()}%', style: _inter(
                            size: 9, weight: FontWeight.w600,
                            color: isToday ? _kText : _kTextDim)),
                        const SizedBox(height: 4),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: rate),
                          duration: Duration(milliseconds: 450 + i * 60),
                          curve: Curves.easeOut,
                          builder: (_, v, child) => Container(
                            height: math.max(4.0, 90.0 * v),
                            decoration: BoxDecoration(color: barColor,
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3)),
                              border: isToday
                                  ? Border.all(color: _kGreen.withAlpha(80), width: 1)
                                  : null)),
                        ),
                        const SizedBox(height: 8),
                        Text(dl[weekDays[i].weekday - 1], style: _inter(
                            size: 11,
                            weight: isToday ? FontWeight.w700 : FontWeight.w500,
                            color: isToday ? _kGreen : _kTextDim)),
                      ])));
                  }))))),
          if (habits.isNotEmpty) ...[
            const SizedBox(height: 22),
            _SectionLabel('PRACTICES'),
            const SizedBox(height: 10),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(color: _kCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kBorder)),
                child: Column(children: [
                  ...habits.asMap().entries.map((e) => Column(children: [
                    _PracticeRow(habit: e.value),
                    if (e.key < habits.length - 1)
                      Divider(height: 1, indent: 16, endIndent: 16, color: _kBorder),
                  ])),
                ])))],
          const SizedBox(height: 22),
          _SectionLabel('ACHIEVEMENTS'),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              _AchCard(icon: Icons.workspace_premium_rounded, color: _kGold,
                  title: 'GOLDEN HABIT', roman: _toRoman(gLevel), level: gLevel,
                  description: 'A practice held for 30 consecutive days becomes permanent.',
                  hint: gLevel == 0 ? 'Maintain any practice for 30 days without break'
                      : '$gLevel practice${gLevel > 1 ? 's' : ''} locked in'),
              const SizedBox(height: 10),
              _AchCard(icon: Icons.military_tech_rounded, color: _kGreenMd,
                  title: 'VETERAN', roman: _toRoman(vLevel), level: vLevel,
                  description: 'Every 30 days of unbroken practice elevates the rank.',
                  hint: vLevel == 0 ? 'Complete 30 consecutive days on any practice'
                      : 'Rank rises every 30-day milestone'),
              const SizedBox(height: 10),
              _AchCard(icon: Icons.flash_on_rounded, color: const Color(0xFF5C4A8B),
                  title: 'PERFECT DAY', roman: _toRoman(pLevel), level: pLevel,
                  description: 'Every day all practices are fulfilled adds to this count.',
                  hint: pLevel == 0 ? 'Complete all practices in a single day'
                      : '$pLevel perfect day${pLevel > 1 ? 's' : ''} recorded'),
            ])),
          const SizedBox(height: 22),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: _kGreen,
                  borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('DAILY REFLECTION', style: _inter(size: 9,
                    weight: FontWeight.w700, color: Colors.white60, spacing: 2.0)),
                const SizedBox(height: 10),
                Text('"${q.$1}"', style: GoogleFonts.playfairDisplay(
                    fontSize: 14, color: Colors.white,
                    fontStyle: FontStyle.italic, height: 1.6)),
                const SizedBox(height: 10),
                Text('— ${q.$2}'.toUpperCase(), style: _inter(size: 9,
                    weight: FontWeight.w600, color: Colors.white60, spacing: 1.5)),
              ])),
          ),
        ]),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel(this.label);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Text(label, style: _inter(size: 10, weight: FontWeight.w700,
        color: _kTextDim, spacing: 2.0)));
}

class _StatCell extends StatelessWidget {
  final String label, value;
  final bool isFirst, isLast;
  const _StatCell(this.label, this.value, {this.isFirst = false, this.isLast = false});
  @override
  Widget build(BuildContext context) => Expanded(child: Padding(
    padding: EdgeInsets.fromLTRB(isFirst ? 14 : 8, 12, isLast ? 14 : 8, 12),
    child: Column(children: [
      Text(value, style: _playfair(size: 18, color: _kText)),
      const SizedBox(height: 2),
      Text(label, style: _inter(size: 8, weight: FontWeight.w600,
          color: _kTextDim, spacing: 1.2)),
    ])));
}

class _PracticeRow extends StatelessWidget {
  final Habit habit;
  const _PracticeRow({required this.habit});
  @override
  Widget build(BuildContext context) {
    final rate30 = habit.completionRate(30);
    final streak = habit.currentStreak;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Container(width: 40, height: 40,
            decoration: BoxDecoration(color: habit.color.withAlpha(16),
                shape: BoxShape.circle, border: Border.all(color: habit.color.withAlpha(40))),
            child: Icon(habit.icon, color: habit.color, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(habit.name, style: _inter(
                size: 11, weight: FontWeight.w700, color: _kText, spacing: 1.2))),
            if (streak > 0) Text(_toRoman(streak),
                style: _playfair(size: 14, color: habit.color)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(value: rate30, minHeight: 4,
                backgroundColor: habit.color.withAlpha(18),
                valueColor: AlwaysStoppedAnimation<Color>(habit.color)))),
            const SizedBox(width: 10),
            Text('${(rate30 * 100).round()}%', style: _inter(
                size: 12, weight: FontWeight.w700, color: habit.color)),
          ]),
        ])),
      ]));
  }
}

class _AchCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, roman, description, hint;
  final int level;
  const _AchCard({required this.icon, required this.color, required this.title,
      required this.roman, required this.description, required this.hint,
      required this.level});
  @override
  Widget build(BuildContext context) {
    final unlocked = level > 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: unlocked ? color.withAlpha(70) : _kBorder, width: 1.5),
        boxShadow: _kShadow),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 48, height: 48,
            decoration: BoxDecoration(
                color: unlocked ? color.withAlpha(18) : _kShell,
                shape: BoxShape.circle,
                border: Border.all(color: unlocked ? color.withAlpha(50) : _kBorder)),
            child: Icon(icon, color: unlocked ? color : _kTextDim, size: 22)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(title, style: _inter(size: 11, weight: FontWeight.w700,
                color: unlocked ? _kText : _kTextSec, spacing: 1.5)),
            const Spacer(),
            Text(roman, style: _playfair(size: 20,
                color: unlocked ? color : _kBorder)),
          ]),
          const SizedBox(height: 5),
          Text(description, style: _inter(size: 13, color: _kTextSec)),
          const SizedBox(height: 6),
          Row(children: [
            Icon(unlocked ? Icons.check_rounded : Icons.remove_rounded,
                color: unlocked ? color : _kTextDim, size: 13),
            const SizedBox(width: 5),
            Expanded(child: Text(hint, style: _inter(size: 11,
                weight: FontWeight.w500, color: unlocked ? color : _kTextDim))),
          ]),
        ])),
      ]));
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SETTINGS PAGE
// ═══════════════════════════════════════════════════════════════════════════════

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _sound   = SettingsService.sound;
  bool   _vibrate = SettingsService.vibrate;
  bool   _isDark  = SettingsService.isDark;

  @override
  void dispose() {
    SettingsService.stopSound();
    super.dispose();
  }

  Future<void> _selectSound(String key) async {
    setState(() => _sound = key);
    await SettingsService.setSound(key);
    SettingsService.playSound(key);
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final bp     = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: _kBg,
      body: Column(children: [
        // ── Header ──────────────────────────────────────────────────────────
        Container(
          color: _kCard,
          padding: EdgeInsets.fromLTRB(4, topPad + 8, 16, 12),
          child: Row(children: [
            IconButton(
              icon: Icon(Icons.arrow_back_ios_new_rounded,
                  size: 18, color: _kText),
              onPressed: () => Navigator.pop(context),
            ),
            Expanded(child: Text('SETTINGS',
                style: _inter(size: 13, weight: FontWeight.w700,
                    color: _kText, spacing: 2.0),
                textAlign: TextAlign.center)),
            const SizedBox(width: 48),
          ]),
        ),

        Expanded(child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 24, 16, bp + 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            // ── Appearance ──────────────────────────────────────────────────
            _SectionLabel('APPEARANCE'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: _kCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder)),
              child: Row(children: [
                Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Dark mode', style: _inter(size: 14,
                      weight: FontWeight.w600, color: _kText)),
                  const SizedBox(height: 2),
                  Text('Warm dark palette for low-light practice',
                      style: _inter(size: 11, color: _kTextDim)),
                ])),
                GestureDetector(
                  onTap: () async {
                    setState(() => _isDark = !_isDark);
                    await SettingsService.setDarkMode(_isDark);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 46, height: 26, padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _isDark ? _kGreen : _kBorder,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 200),
                      alignment: _isDark
                          ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(width: 20, height: 20,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle)),
                    ),
                  ),
                ),
              ]),
            ),

            // ── Timer sound ─────────────────────────────────────────────────
            const SizedBox(height: 14),
            _SectionLabel('TIMER COMPLETION SOUND'),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(color: _kCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder)),
              child: Column(children: [
                ...SettingsService.sounds.asMap().entries.map((e) {
                  final idx = e.key;
                  final (key, label, desc) = e.value;
                  final selected = _sound == key;
                  final isLast   = idx == SettingsService.sounds.length - 1;
                  return Column(children: [
                    InkWell(
                      onTap: () => _selectSound(key),
                      borderRadius: BorderRadius.vertical(
                        top:    Radius.circular(idx == 0 ? 12 : 0),
                        bottom: Radius.circular(isLast  ? 12 : 0),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 22, height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: selected ? _kGreen : _kBorder,
                                  width: 2),
                              color: selected ? _kGreen : Colors.transparent,
                            ),
                            child: selected
                                ? const Icon(Icons.check_rounded,
                                    color: Colors.white, size: 13)
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(label, style: _inter(size: 14,
                                weight: FontWeight.w600, color: _kText)),
                            const SizedBox(height: 2),
                            Text(desc, style: _inter(size: 11,
                                color: _kTextDim)),
                          ])),
                          if (key != 'silent')
                            GestureDetector(
                              onTap: () => SettingsService.playSound(key),
                              child: Container(
                                width: 32, height: 32,
                                decoration: BoxDecoration(
                                    color: _kShell, shape: BoxShape.circle,
                                    border: Border.all(color: _kBorder)),
                                child: Icon(Icons.play_arrow_rounded,
                                    color: _kTextSec, size: 18),
                              ),
                            ),
                        ]),
                      ),
                    ),
                    if (!isLast) Divider(height: 1, color: _kBorder),
                  ]);
                }),
              ]),
            ),

            // ── Vibration ───────────────────────────────────────────────────
            const SizedBox(height: 24),
            _SectionLabel('VIBRATION'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: _kCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder)),
              child: Row(children: [
                Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Vibrate on completion', style: _inter(size: 14,
                      weight: FontWeight.w600, color: _kText)),
                  const SizedBox(height: 2),
                  Text('Phone vibrates when timer ends',
                      style: _inter(size: 11, color: _kTextDim)),
                ])),
                GestureDetector(
                  onTap: () async {
                    setState(() => _vibrate = !_vibrate);
                    await SettingsService.setVibrate(_vibrate);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 46, height: 26, padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _vibrate ? _kGreen : _kBorder,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 200),
                      alignment: _vibrate
                          ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(width: 20, height: 20,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle)),
                    ),
                  ),
                ),
              ]),
            ),

          ]),
        )),
      ]),
    );
  }
}
