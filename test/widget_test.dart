import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/main.dart';

// ─── Shared helpers ───────────────────────────────────────────────────────────

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2D7A38)),
        useMaterial3: true,
      ),
      home: child,
    );

List<Habit> _mockHabits({bool withProgress = true}) {
  final habits = [
    Habit(id: '1', name: 'Workout',    emoji: '🏃', color: const Color(0xFF2D7A38)),
    Habit(id: '2', name: 'Reading',    emoji: '📖', color: const Color(0xFF1565C0)),
    Habit(id: '3', name: 'Meditation', emoji: '🧘', color: const Color(0xFFF57C00)),
    Habit(id: '4', name: 'Hydration',  emoji: '💧', color: const Color(0xFF7B1FA2)),
  ];
  if (withProgress) {
    final now = DateTime.now();
    for (int i = 0; i < 10; i++) {
      habits[0].toggle(now.subtract(Duration(days: i)));
    }
    for (int i = 0; i < 35; i++) {
      habits[1].toggle(now.subtract(Duration(days: i)));
    }
    habits[2].toggle(now);
  }
  return habits;
}

// ─── Tests ────────────────────────────────────────────────────────────────────

void main() {
  group('Smoke test', () {
    testWidgets('App launches', (tester) async {
      await tester.pumpWidget(const HabitTrackerApp());
      await tester.pump();
      expect(find.byType(HabitTrackerApp), findsOneWidget);
    });
  });

  group('Habits page', () {
    testWidgets('Empty state', (tester) async {
      await tester.pumpWidget(_wrap(_HabitsPreview(habits: [])));
      await tester.pumpAndSettle();
      expect(find.text('No habits yet'), findsOneWidget);
    });

    testWidgets('With habits', (tester) async {
      await tester.pumpWidget(_wrap(_HabitsPreview(habits: _mockHabits())));
      await tester.pumpAndSettle();
      expect(find.text('Workout'), findsOneWidget);
      expect(find.text('Reading'), findsOneWidget);
    });

    testWidgets('Toggle habit', (tester) async {
      final habits = _mockHabits(withProgress: false);
      await tester.pumpWidget(_wrap(_HabitsPreview(habits: habits)));
      await tester.pumpAndSettle();
      expect(habits.first.isCompletedOn(DateTime.now()), isFalse);
      await tester.tap(find.text('Workout'));
      await tester.pumpAndSettle();
      expect(habits.first.isCompletedOn(DateTime.now()), isTrue);
    });
  });

  group('Calendar page', () {
    testWidgets('Renders with habits', (tester) async {
      await tester.pumpWidget(_wrap(_CalendarPreview(habits: _mockHabits())));
      await tester.pumpAndSettle();
      expect(find.text('Calendar'), findsOneWidget);
    });

    testWidgets('Empty habits', (tester) async {
      await tester.pumpWidget(_wrap(_CalendarPreview(habits: [])));
      await tester.pumpAndSettle();
      expect(find.text('No habits added'), findsOneWidget);
    });
  });

  group('Progress page', () {
    testWidgets('Renders stats', (tester) async {
      await tester.pumpWidget(_wrap(ProgressPage(habits: _mockHabits())));
      await tester.pumpAndSettle();
      expect(find.text('Progress'), findsOneWidget);
      expect(find.text('Achievements'), findsOneWidget);
    });

    testWidgets('Empty habits — zero stats', (tester) async {
      await tester.pumpWidget(_wrap(ProgressPage(habits: [])));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsWidgets);
    });

    testWidgets('Golden Habit achievement unlocked', (tester) async {
      final habits = _mockHabits(withProgress: false);
      final now = DateTime.now();
      for (int i = 0; i < 30; i++) {
        habits[0].toggle(now.subtract(Duration(days: i)));
      }
      await tester.pumpWidget(_wrap(ProgressPage(habits: habits)));
      await tester.pumpAndSettle();
      expect(goldenHabitLevel(habits), equals(1));
    });
  });

  group('Habit model', () {
    test('Streak counts consecutive days', () {
      final h = Habit(id: 'x', name: 'Test', color: Colors.green);
      final now = DateTime.now();
      for (int i = 0; i < 5; i++) {
        h.toggle(now.subtract(Duration(days: i)));
      }
      expect(h.currentStreak, equals(5));
    });

    test('Streak resets after a gap', () {
      final h = Habit(id: 'x', name: 'Test', color: Colors.green);
      final now = DateTime.now();
      h.toggle(now);
      h.toggle(now.subtract(const Duration(days: 2))); // gap on day 1
      expect(h.currentStreak, equals(1));
    });

    test('Best streak is tracked correctly', () {
      final h = Habit(id: 'x', name: 'Test', color: Colors.green);
      final base = DateTime(2026, 1, 10);
      for (int i = 0; i < 7; i++) {
        h.toggle(base.subtract(Duration(days: i)));
      }
      expect(h.bestStreak, equals(7));
    });

    test('Completion rate for 7 days', () {
      final h = Habit(id: 'x', name: 'Test', color: Colors.green);
      final now = DateTime.now();
      for (int i = 0; i < 4; i++) {
        h.toggle(now.subtract(Duration(days: i)));
      }
      expect(h.completionRate(7), closeTo(4 / 7, 0.01));
    });
  });

  group('Achievement helpers', () {
    test('goldenHabitLevel = habits with 30+ day streak', () {
      final habits = _mockHabits(withProgress: false);
      final now = DateTime.now();
      for (int i = 0; i < 30; i++) {
        habits[0].toggle(now.subtract(Duration(days: i)));
      }
      expect(goldenHabitLevel(habits), equals(1));
    });

    test('veteranLevel = total 30-day milestones across all habits', () {
      final h = Habit(id: 'x', name: 'Test', color: Colors.green);
      final now = DateTime.now();
      for (int i = 0; i < 60; i++) {
        h.toggle(now.subtract(Duration(days: i)));
      }
      expect(veteranLevel([h]), equals(2));
    });

    test('perfectDayLevel counts days all habits were done', () {
      final habits = _mockHabits(withProgress: false);
      final now = DateTime.now();
      for (final h in habits) {
        h.toggle(now);
        h.toggle(now.subtract(const Duration(days: 1)));
      }
      expect(perfectDayLevel(habits), equals(2));
    });
  });
}

// ─── Preview wrappers ─────────────────────────────────────────────────────────

class _HabitsPreview extends StatefulWidget {
  final List<Habit> habits;
  const _HabitsPreview({required this.habits});
  @override
  State<_HabitsPreview> createState() => _HabitsPreviewState();
}

class _HabitsPreviewState extends State<_HabitsPreview> {
  late List<Habit> _habits;
  DateTime _day = DateTime.now();

  @override
  void initState() {
    super.initState();
    _habits = List.from(widget.habits);
  }

  @override
  Widget build(BuildContext context) => HabitsPage(
        habits: _habits,
        selectedDay: _day,
        onDayChanged: (d) => setState(() => _day = d),
        onToggle: (h, d) => setState(() => h.toggle(d)),
        onAdd: (name, emoji, color) => setState(() => _habits.add(
            Habit(id: name, name: name, emoji: emoji, color: color))),
        onDelete: (id) => setState(() => _habits.removeWhere((h) => h.id == id)),
        onEdit: (h, name, emoji, color) => setState(() {
          h.name = name;
          h.emoji = emoji;
          h.color = color;
        }),
        nextColor: () => const Color(0xFF2D7A38),
      );
}

class _CalendarPreview extends StatefulWidget {
  final List<Habit> habits;
  const _CalendarPreview({required this.habits});
  @override
  State<_CalendarPreview> createState() => _CalendarPreviewState();
}

class _CalendarPreviewState extends State<_CalendarPreview> {
  late List<Habit> _habits;

  @override
  void initState() {
    super.initState();
    _habits = List.from(widget.habits);
  }

  @override
  Widget build(BuildContext context) => CalendarPage(
        habits: _habits,
        onToggle: (h, d) => setState(() => h.toggle(d)),
      );
}
