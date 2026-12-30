import 'package:flutter_test/flutter_test.dart';
import 'package:maviq/core/utils/dates.dart';
import 'package:maviq/features/walking/step_repository.dart';
import 'package:maviq/features/walking/walk.dart';
import 'package:maviq/features/walking/walk_card.dart';
import 'package:maviq/features/walking/walk_report.dart';
import 'package:maviq/features/walking/walking_provider.dart';
import 'package:maviq/shared/services/place_source.dart';

import 'helpers.dart';

void main() {
  late TestEnv env;
  late FakeSteps steps;
  late FakePlaces places;
  setUp(() async => env = await createEnv(steps: steps = FakeSteps()..allowed = true, places: places = FakePlaces()));
  tearDown(() async {
    env.services.walking.dispose();
    await env.close();
  });

  Future<void> lookups() => Future<void>.delayed(const Duration(milliseconds: 200));

  test('a walk counts its own steps, not the ones while paused', () async {
    final p = env.services.walking;
    await p.start();
    steps.walk(50);
    expect(await p.startWalk(), WalkStart.started);
    steps.walk(100);
    await p.pauseWalk();
    expect((p.walk!.steps, p.walk!.running), (100, false));
    steps.walk(30);
    await p.resumeWalk();
    steps.walk(20);
    expect((await p.endWalk())!.steps, 120);
    expect(p.walk, isNull);
    expect(p.walks.single.steps, 120);
    await p.removeWalk(p.walks.single.id!);
    expect(p.walks, isEmpty);
  });

  test('walked steps are in the daily count once', () async {
    final p = env.services.walking;
    await p.startWalk();
    steps.walk(100);
    await p.endWalk();
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect(p.stepsOn(DateTime.now()), 100);
  });

  test('steps taken while the app was in the background show on its return', () async {
    final w = env.services.walking;
    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 2300));
    await w.start();
    await settle();
    expect(w.stepsOn(DateTime.now()), 0);
    // Android reports none of these to a listener that was already there.
    steps.count = steps.count! + 500;
    await w.start();
    await settle();
    expect(w.stepsOn(DateTime.now()), 500);
    // Coming back right after a step loses nothing and counts nothing twice.
    steps.walk(7);
    await w.start();
    await w.start();
    await settle();
    expect(w.stepsOn(DateTime.now()), 507);
  });

  test('a sensor that is silent until the next step says so', () async {
    steps.count = null;
    final w = env.services.walking;
    await w.start();
    expect(w.status, StepStatus.waiting);
    steps.walk(1);
    await Future<void>.delayed(Duration.zero);
    expect(w.status, StepStatus.counting);
    await w.start();
    expect(w.status, StepStatus.counting);
  });

  test('a walk goes on after the app was closed', () async {
    await env.services.walking.startWalk();
    steps.count = steps.count! + 400; // Walked while nothing was listening.
    final reopened = WalkingProvider(StepRepository(env.services.database), steps, env.services.profile, places);
    await reopened.load();
    await reopened.start();
    await lookups();
    expect(places.tracking, isTrue);
    expect(reopened.walk!.running, isTrue);
    await reopened.endWalk();
    expect(reopened.walks.single.steps, 400);
    reopened.dispose();
  });

  test('with Health Connect a walk is measured but not added to the day', () async {
    final p = env.services.walking;
    await env.services.profile.update({'use_health_connect': 1});
    await p.startWalk();
    steps.walk(100);
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect((p.walk!.steps, p.stepsOn(DateTime.now())), (100, 0));
  });

  test('refused access, no sensor and empty walks', () async {
    final p = env.services.walking;
    steps.allowed = false;
    expect(await p.startWalk(), WalkStart.denied);
    steps
      ..allowed = true
      ..sensor = false;
    expect(await p.startWalk(), WalkStart.noSensor);
    expect(p.walk, isNull);
    steps.sensor = true;
    await p.startWalk();
    expect(await p.endWalk(), isNull);
    expect(p.walks, isEmpty);
  });

  test('a walk keeps where it started and ended; missing names come later', () async {
    final p = env.services.walking;
    await p.startWalk();
    await lookups();
    steps.walk(100);
    await p.pauseWalk();
    await p.resumeWalk();
    places
      ..at = const Spot(17.40, 78.45)
      ..name = null;
    final id = (await p.endWalk())!.id!;
    await lookups();
    var w = p.walks.single;
    expect((w.start!.lat, w.start!.name), (17.4239, 'Necklace Road, Hyderabad'));
    expect((w.end!.lat, w.end!.lng, w.end!.name, p.findingEnd), (17.40, 78.45, null, null));
    places.name = 'Tank Bund';
    await p.nameSpots(id);
    w = p.walks.single;
    expect((w.start!.name, w.end!.name), ('Necklace Road, Hyderabad', 'Tank Bund'));
  });

  test('the route is recorded while walking, in parts, and goes with its walk', () async {
    final p = env.services.walking;
    final t = DateTime(2024, 5, 1, 10);
    DateTime at(int s) => t.add(Duration(seconds: s));
    await p.startWalk();
    await lookups();
    expect(places.tracking, isTrue);
    places
      ..move(17.4239, 78.4738, at(0))
      ..move(17.4240, 78.4738, at(10))
      ..move(17.4300, 78.4738, at(12)) // A jump.
      ..move(17.4242, 78.4738, at(20), accuracy: 80) // Too vague.
      ..move(17.4241, 78.4738, at(20));
    steps.walk(100);
    await p.pauseWalk();
    expect(places.tracking, isFalse);
    await p.resumeWalk();
    await lookups();
    places
      ..move(17.4250, 78.4738, at(300))
      ..move(17.4251, 78.4738, at(310));
    final w = (await p.endWalk())!;
    expect(places.tracking, isFalse);
    final route = await p.routeOf(w);
    expect([for (final part in route) [for (final s in part) s.lat]], [
      [17.4239, 17.4240, 17.4241],
      [17.4250, 17.4251],
    ]);
    final joined = joinEnds(route, const Spot(17.4238, 78.4738), const Spot(17.5, 78.4738));
    expect((joined.first.length, joined.last.length), (4, 2), reason: 'a far end is not joined');
    await lookups();
    await p.removeWalk(w.id!);
    expect(await p.routeOf(w), isEmpty);
  });

  test('without location a walk is still counted', () async {
    final p = env.services.walking;
    places.allowed = false;
    expect(await p.startWalk(), WalkStart.started);
    steps.walk(100);
    await p.endWalk();
    await lookups();
    expect((p.walks.single.steps, p.walks.single.start, p.walks.single.end), (100, null, null));
  });

  test('day, week and month reports', () {
    // Wednesday 15 May 2024; counting began on Friday 3 May.
    final now = DateTime(2024, 5, 15, 18);
    final steps = {'2024-05-03': 1000, '2024-05-06': 3000, '2024-05-12': 4000, '2024-05-13': 6000, '2024-05-14': 9000, '2024-05-15': 3000};
    Walk walk(DateTime at) => Walk(startedAt: at, endedAt: at, active: const Duration(minutes: 10), steps: 900);
    final walks = [walk(DateTime(2024, 5, 14, 23, 59)), walk(DateTime(2024, 5, 13)), walk(DateTime(2024, 5, 12, 23, 59))];
    WalkReport report(ReportSpan span, DateTime day) =>
        WalkReport(span, day, now: now, goal: 6000, stepsOn: (d) => steps[dateKey(d)] ?? 0, firstDay: DateTime(2024, 5, 3), walks: walks);

    final day = report(ReportSpan.day, now);
    expect((day.total, day.days.length, day.walks.length), (3000, 1, 0));
    final week = report(ReportSpan.week, now);
    expect((week.days.first, week.days.length), (DateTime(2024, 5, 13), 7));
    expect((week.total, week.average, week.goalDays, week.best), (18000, 6000, 2, 1));
    expect((week.walks.length, week.walkingTime), (2, const Duration(minutes: 20)));
    final last = report(ReportSpan.week, DateTime(2024, 5, 12));
    expect((last.total, last.average, last.walks.length, week.changeFrom(last)), (7000, 1000, 1, 500));
    final month = report(ReportSpan.month, now);
    expect((month.days.length, month.total, month.average), (31, 26000, 2000));
    expect(month.changeFrom(report(ReportSpan.month, DateTime(2024, 4))), isNull);
    expect(WalkReport.move(ReportSpan.month, DateTime(2024), -1), DateTime(2023, 12));
  });

  test('time leaves out pauses, and a restarted phone keeps the steps', () {
    final t = DateTime(2024, 5, 1, 10);
    DateTime at(int m) => t.add(Duration(minutes: m));
    var w = ActiveWalk(startedAt: t, runningSince: t, counter: 5000).read(5100).read(40);
    expect(w.steps, 140);
    w = w.pause(at(10));
    expect(w.elapsed(at(30)), const Duration(minutes: 10));
    w = ActiveWalk.fromJson(w.resume(at(30), null).toJson());
    expect(w.elapsed(at(35)), const Duration(minutes: 15));
    expect(w.read(900).read(910).steps, 150);
    expect((clock(const Duration(seconds: 65)), clock(const Duration(seconds: 3665))), ('1:05', '1:01:05'));
    expect((pace(const Duration(minutes: 20), 2), pace(Duration.zero, 0)), ('10:00 /km', '–'));
  });
}
