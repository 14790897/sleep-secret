import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../helpers/fake_recording_controller.dart';
import '../helpers/pump_app.dart';
import 'package:sleep_secret/data/models/sleep_class_map.dart';
import 'package:sleep_secret/domain/analysis/night_grouping.dart';
import 'package:sleep_secret/domain/analysis/sleep_score.dart';
import 'package:sleep_secret/domain/models/recording_session.dart';
import 'package:sleep_secret/domain/models/sleep_category.dart';
import 'package:sleep_secret/domain/models/sound_event.dart';
import 'package:sleep_secret/ui/core/widgets/score_gauge.dart';
import 'package:sleep_secret/ui/core/widgets/sound_timeline.dart';
import 'package:sleep_secret/ui/features/report/view_models/report_view_model.dart';
import 'package:sleep_secret/ui/features/report/views/clip_player_sheet.dart';
import 'package:sleep_secret/ui/features/report/views/report_view.dart';

import '../helpers/fake_clip_services.dart';

SoundEvent event({
  int? id,
  required SleepCategory label,
  required double start,
  required double duration,
  double? active,
  double confidence = 0.7,
  double snore = 0.0,
  String? clipPath,
  double? peakRms,
  String? signal,
  EventUserLabel? userLabel,
}) =>
    SoundEvent(
      id: id,
      label: label,
      startSeconds: start,
      durationSeconds: duration,
      activeSeconds: active,
      confidence: confidence,
      snoreProbability: snore,
      windowCount: (duration / 3).round(),
      clipPath: clipPath,
      peakRms: peakRms,
      signal: signal,
      userLabel: userLabel,
    );

RecordingSession buildSession({
  List<SoundEvent>? events,
  SessionStats? stats,
}) =>
    RecordingSession(
      id: 1,
      startedAt: DateTime(2026, 10, 6, 23, 30),
      endedAt: DateTime(2026, 10, 7, 7, 30),
      events: events ??
          [
            event(label: SleepCategory.snore, start: 3600, duration: 180, snore: 0.82),
            event(label: SleepCategory.snore, start: 9000, duration: 60, snore: 0.71),
            event(label: SleepCategory.cough, start: 7200, duration: 12),
            event(label: SleepCategory.vocal, start: 14400, duration: 24),
            event(label: SleepCategory.breathing, start: 2000, duration: 300),
          ],
      stats: stats ??
          const SessionStats(
            analyzedSeconds: 28800,
            windowsTotal: 9600,
            windowsInferred: 3200,
            windowsVadSkipped: 6000,
            windowsLowConfidence: 2900,
            eventCount: 5,
            snoreEventCount: 2,
            snoreSeconds: 240,
            categoryDistribution: {},
          ),
    );

void main() {
  late FakeAudioClipStore clipStore;
  late FakeEventPlayer player;

  setUp(() {
    clipStore = FakeAudioClipStore();
    player = FakeEventPlayer();
  });

  ReportViewModel buildVm(RecordingSession session,
          {SleepClassMap? classMap,
          FakeRecordingController? settings,
          List<SessionGap> gaps = const []}) =>
      ReportViewModel(
        session: session,
        gaps: gaps,
        clipStore: clipStore,
        settings: settings ?? FakeRecordingController(),
        player: player,
        classMap: classMap,
      );

  Widget wrap(RecordingSession session,
          {SleepClassMap? classMap, Locale locale = const Locale('zh')}) =>
      localizedApp(
        home: ReportView(viewModel: buildVm(session, classMap: classMap)),
        locale: locale,
      );

  /// 报告页很长，默认 800x600 的测试视口装不下；ListView 只构建可见区域，
  /// 屏幕外的分区根本不在 widget 树里，断言会找不到。把视口调高即可。
  Future<void> pumpReport(
    WidgetTester tester,
    RecordingSession session, {
    SleepClassMap? classMap,
  }) async {
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(session, classMap: classMap));
    await tester.pumpAndSettle();
  }

  /// 把查找限定在某一张卡里。
  ///
  /// 用 **key** 而不是卡片标题。同一段片段现在两处各有一行，全局找会数出
  /// 双份，得说清楚在哪儿数；而按标题文字找的话，改一次文案所有断言就散架，
  /// 失败信息还看不出是"文案改了"还是"卡片真没了"。
  ///
  /// 见 `ReportKeys` 里「定位用 key、文案用 text」那段。
  Finder inCard(ValueKey<String> card, Finder matching) =>
      find.descendant(of: find.byKey(card), matching: matching);

  testWidgets('头部展示评分与关键数字', (tester) async {
    final session = buildSession();
    await pumpReport(tester, session);
    final score = scoreSession(session)!.total;

    expect(find.byType(ScoreGauge), findsOneWidget);
    expect(find.text('$score'), findsOneWidget);
    expect(find.text('睡眠声音评分'), findsWidgets);
    // 统一用评分这一个指标：鼾声指数不再单独显示
    expect(find.text('鼾声指数'), findsNothing);
    expect(find.text('鼾声总时长'), findsOneWidget);
    expect(find.text('4m'), findsWidgets);
    expect(find.text('声音事件'), findsOneWidget);
  });

  testWidgets('合并夜在头部标出中间醒过几次、共多久', (tester) async {
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final vm = buildVm(
      buildSession(),
      gaps: [
        SessionGap(
          start: DateTime(2026, 10, 7, 1),
          end: DateTime(2026, 10, 7, 1, 12),
        ),
      ],
    );
    await tester.pumpWidget(localizedApp(home: ReportView(viewModel: vm)));
    await tester.pumpAndSettle();

    expect(find.textContaining('中间醒过 1 次 · 12m'), findsOneWidget,
        reason: '总时长包含醒着的空档，必须标出来');
  });

  testWidgets('事件明细显示实际有声时长，鼾声录音卡显示音频长度', (tester) async {
    // 同一段事件（跨度 12 秒、实际有声 6 秒）在两处显示不同的数，
    // 因为这两处的「时长」语义不同：一个是有声多久，一个是能听多长。
    final session = buildSession(
      events: [
        event(
          label: SleepCategory.snore,
          start: 0,
          duration: 12,
          active: 6,
          snore: 0.9,
          clipPath: 'clips/a.wav',
        ),
      ],
      stats: const SessionStats(
        analyzedSeconds: 28800,
        windowsTotal: 9600,
        windowsInferred: 3200,
        windowsVadSkipped: 6000,
        windowsLowConfidence: 2900,
        eventCount: 1,
        snoreEventCount: 1,
        snoreSeconds: 6,
        categoryDistribution: {},
      ),
    );
    await pumpReport(tester, session);

    expect(
      find.descendant(
        of: find.byKey(ReportKeys.eventRow(0)),
        matching: find.text('6s'),
      ),
      findsOneWidget,
      reason: '事件明细：实际有声 6 秒',
    );
    expect(
      find.descendant(
        of: find.byKey(ReportKeys.clipRow(0)),
        matching: find.text('12s'),
      ),
      findsOneWidget,
      reason: '鼾声录音：能听到的是整段 12 秒',
    );
  });

  testWidgets('删除片段只删音频，报告数据保留', (tester) async {
    final settings = FakeRecordingController();
    final session = buildSession(
      events: [
        event(
          label: SleepCategory.snore,
          start: 100,
          duration: 30,
          snore: 0.9,
          clipPath: 'clips/a.wav',
        ),
      ],
      stats: const SessionStats(
        analyzedSeconds: 28800,
        windowsTotal: 9600,
        windowsInferred: 9600,
        windowsVadSkipped: 0,
        windowsLowConfidence: 0,
        eventCount: 1,
        snoreEventCount: 1,
        snoreSeconds: 30,
        categoryDistribution: {},
      ),
    );
    final vm = buildVm(session, settings: settings);
    tester.view.physicalSize = const Size(900, 4200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(localizedApp(home: ReportView(viewModel: vm)));
    await tester.pumpAndSettle();

    expect(find.text('删除这些片段（保留报告）'), findsOneWidget);
    await tester.tap(find.text('删除这些片段（保留报告）'));
    await tester.pumpAndSettle();
    // 对话框里的确认键和卡片按钮文案相同，按类型限定
    await tester.tap(
      find.widgetWithText(FilledButton, '删除这些片段（保留报告）'),
    );
    await tester.pumpAndSettle();

    expect(settings.deletedClipIds, [1]);
    expect(find.text('这一晚的录音片段已删除；报告数据仍然保留。'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_outline), findsNothing,
        reason: '片段文件删了，就不该再有播放入口');
    // 事件本身还在：事件明细里仍有这一条
    expect(find.text('鼾声'), findsWidgets);
  });

  test('合并夜删片段会删掉每一段', () async {
    final settings = FakeRecordingController();
    final vm = buildVm(
      buildSession(
        events: [
          event(
            label: SleepCategory.snore,
            start: 100,
            duration: 30,
            snore: 0.9,
            clipPath: 'clips/a.wav',
          ),
        ],
      ),
      settings: settings,
    );
    vm.segmentIds = [1, 2];

    await vm.deleteClips();

    expect(settings.deletedClipIds, [1, 2],
        reason: '合并夜的每一段都要删，不能只删第一段');
  });

  testWidgets('渲染整夜声音时间线', (tester) async {
    await pumpReport(tester, buildSession());

    expect(find.text('整夜声音'), findsOneWidget);
    expect(find.byType(SoundTimeline), findsOneWidget);
    // 出现的大类应当都有图例
    expect(find.text('鼾声'), findsWidgets);
    expect(find.text('其他声音'), findsWidgets);
    expect(find.text('呼吸/环境'), findsWidgets);
  });

  testWidgets('类别分布按总时长排序并直接标注', (tester) async {
    await pumpReport(tester, buildSession());

    expect(find.text('类别分布'), findsOneWidget);
    // 呼吸声 300s 最长，鼾声 240s 次之。
    // 类别名在分布图和下方事件明细里都会出现，所以是多个。
    expect(find.text('呼吸声'), findsWidgets);
    expect(find.text('5m'), findsWidgets); // 300s
  });

  testWidgets('端侧分析卡片展示推理比例', (tester) async {
    await pumpReport(tester, buildSession());

    expect(find.text('端侧分析'), findsOneWidget);
    expect(find.text('9600'), findsOneWidget); // 处理窗口
    expect(find.text('3200'), findsOneWidget); // 送进模型
    expect(find.text('6000'), findsOneWidget); // 跳过
    // 33% 在两处出现：指标块的小字提示，和进度条右侧的标签
    expect(find.text('33%'), findsWidgets); // 3200/9600
    // 去掉置信度门控之后，这些窗口**也会产生事件**，所以文案必须说清楚，
    // 不能再写"不计入事件"
    expect(find.textContaining('2900 个窗口模型把握不大'), findsOneWidget);
    expect(find.textContaining('照常计入事件'), findsOneWidget);
  });

  testWidgets('事件明细列出每个事件', (tester) async {
    await pumpReport(tester, buildSession());

    expect(find.text('事件明细'), findsOneWidget);
    expect(find.text('共 5 条'), findsOneWidget);
    // 睡眠开始 23:30，事件在 3600s 后 -> 00:30
    expect(find.text('00:30'), findsOneWidget);
  });

  testWidgets('事件明细露出把握程度，而不是只写类别', (tester) async {
    // 去掉置信度门控之后，「0.93 的鼾声」和「0.21 的鼾声」会同时出现在列表里。
    // 不显示把握程度的话两者长得一模一样——而后者其实是模型在两个
    // 几乎相同的分数里挑了一个。这正是"把门槛换成展示"的核心。
    //
    // 标记线（0.25）刻意等于旧门槛，所以**被标出来的条目，
    // 正好就是旧门槛当年会直接丢掉的那些**——一眼能看出它藏掉了什么。
    await pumpReport(tester, buildSession(events: [
      event(
          label: SleepCategory.snore,
          start: 3600,
          duration: 180,
          confidence: 0.93,
          snore: 0.93),
      event(
          label: SleepCategory.snore,
          start: 9000,
          duration: 60,
          confidence: 0.21,
          snore: 0.21),
    ]));

    expect(find.text('93%'), findsOneWidget);
    expect(find.text('21%'), findsOneWidget);

    // 把握不大的那个要用警示色标出来，不能和确定的长得一样
    final low = tester.widget<Text>(find.text('21%'));
    final high = tester.widget<Text>(find.text('93%'));
    expect(low.style?.color, isNot(high.style?.color),
        reason: '「没把握」和「确定」必须在视觉上分得开，'
            '否则用户没法判断哪条能信');
  });

  testWidgets('没有事件时给出空态而不是崩掉', (tester) async {
    await pumpReport(tester, buildSession(
      events: const [],
      stats: const SessionStats.empty(),
    ));

    expect(find.text('这一晚没有检出声音事件'), findsOneWidget);
    expect(find.text('没有检出声音事件'), findsOneWidget);
    expect(find.byType(SoundTimeline), findsOneWidget);
  });

  group('事件片段试听', () {
    RecordingSession withClips({String? missing}) {
      final s = buildSession(events: [
        event(
          label: SleepCategory.snore,
          start: 100,
          duration: 30,
          snore: 0.8,
          clipPath: 'sess/100000.wav',
        ),
        event(
          label: SleepCategory.snore,
          start: 200,
          duration: 20,
          snore: 0.7,
          clipPath: 'sess/200000.wav',
        ),
        // 没有片段的事件（比如老记录，或用户关掉了片段开关）
        event(label: SleepCategory.cough, start: 300, duration: 12),
      ]);
      clipStore.saved['sess/100000.wav'] = Float32List(10);
      clipStore.saved['sess/200000.wav'] = Float32List(10);
      if (missing != null) {
        clipStore.missingFiles.add(missing);
        clipStore.saved.remove(missing);
      }
      return s;
    }

    testWidgets('只有带片段的事件才显示播放按钮', (tester) async {
      await pumpReport(tester, withClips());

      // 3 个事件里 2 个有片段
      expect(inCard(ReportKeys.eventDetail, find.byIcon(Icons.play_circle_outline)),
          findsNWidgets(2));
      expect(find.textContaining('其中 2 条可以试听'), findsOneWidget);
    });

    testWidgets('没有片段时不显示播放按钮，也不说能试听', (tester) async {
      await pumpReport(tester, buildSession());

      expect(find.byIcon(Icons.play_circle_outline), findsNothing);
      expect(find.textContaining('可以试听'), findsNothing);
    });

    testWidgets('点击播放会解析路径并交给播放器', (tester) async {
      await pumpReport(tester, withClips());

      await tester.tap(find.byIcon(Icons.play_circle_outline).first);
      await tester.pumpAndSettle();

      expect(player.playCount, 1);
      expect(player.currentPath, '/fake/clips/sess/100000.wav');
    });

    testWidgets('播放中按钮变成停止', (tester) async {
      await pumpReport(tester, withClips());

      await tester.tap(find.byIcon(Icons.play_circle_outline).first);
      await tester.pumpAndSettle();

      expect(inCard(ReportKeys.eventDetail, find.byIcon(Icons.stop_circle_outlined)),
          findsOneWidget);
    });

    testWidgets('点下去立刻进入播放态，不会一直转圈', (tester) async {
      await pumpReport(tester, withClips());

      await tester.tap(find.byIcon(Icons.play_circle_outline).first);
      await tester.pumpAndSettle();

      // just_audio 的 play() 要等播放结束才 resolve。实现里一旦 await 它，
      // 「正在播放」就永远设不上，界面会一直停在加载态——这个断言就是防它。
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(inCard(ReportKeys.eventDetail, find.byIcon(Icons.stop_circle_outlined)),
          findsOneWidget);
    });

    testWidgets('再点同一个事件会停止播放', (tester) async {
      await pumpReport(tester, withClips());

      await tester.tap(find.byIcon(Icons.play_circle_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(inCard(ReportKeys.eventDetail, find.byIcon(Icons.stop_circle_outlined)));
      await tester.pumpAndSettle();

      expect(player.stopCount, greaterThanOrEqualTo(1));
      expect(inCard(ReportKeys.eventDetail, find.byIcon(Icons.play_circle_outline)),
          findsNWidgets(2));
    });

    testWidgets('点播放会打开播放面板，并且只放这一条', (tester) async {
      await pumpReport(tester, withClips());

      await tester.tap(find.byIcon(Icons.play_circle_outline).last);
      await tester.pumpAndSettle();

      // 面板出来了——波形和可拖的进度都在它里面
      expect(find.byType(ClipPlayerSheet), findsOneWidget);

      // 而且放的是点中那一条
      expect(player.playCount, 1);
      expect(player.currentPath, '/fake/clips/sess/200000.wav');
    });

    testWidgets('关掉面板会把声音停掉，不留在后台继续响', (tester) async {
      await pumpReport(tester, withClips());

      await tester.tap(find.byIcon(Icons.play_circle_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(ClipPlayerSheet), findsNothing);
      expect(player.stopCount, greaterThan(0));
    });

    testWidgets('播放自然结束后按钮回到可播放态', (tester) async {
      await pumpReport(tester, withClips());

      await tester.tap(find.byIcon(Icons.play_circle_outline).first);
      await tester.pumpAndSettle();
      expect(inCard(ReportKeys.eventDetail, find.byIcon(Icons.stop_circle_outlined)),
          findsOneWidget);

      player.finishNaturally();
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
      expect(inCard(ReportKeys.eventDetail, find.byIcon(Icons.play_circle_outline)),
          findsNWidgets(2));
    });

    testWidgets('文件已丢失时明确提示，而不是点了没反应', (tester) async {
      await pumpReport(tester, withClips(missing: 'sess/100000.wav'));

      await tester.tap(find.byIcon(Icons.play_circle_outline).first);
      await tester.pumpAndSettle();

      // 两张卡都会显示这条——播放状态是共用的，点播放的地方不能"没反应"
      expect(find.text('这段音频已经不在了'), findsNWidgets(2));
      expect(player.playCount, 0, reason: '拿不到路径就不该交给播放器');
    });
  });

  group('鼾声录音卡', () {
    /// 一晚：2 段带录音的鼾声，夹在呼吸声、咳嗽、环境噪音中间。
    /// 这就是真实的样子——81 条事件里只有 9 条有音频。
    RecordingSession mixed() {
      clipStore.saved['sess/100000.wav'] = Float32List(10);
      clipStore.saved['sess/200000.wav'] = Float32List(10);
      return buildSession(events: [
        event(
            label: SleepCategory.snore,
            start: 100,
            duration: 30,
            snore: 0.8,
            clipPath: 'sess/100000.wav'),
        event(label: SleepCategory.breathing, start: 150, duration: 300),
        event(label: SleepCategory.cough, start: 300, duration: 12),
        event(
            label: SleepCategory.snore,
            start: 200,
            duration: 20,
            snore: 0.7,
            clipPath: 'sess/200000.wav'),
        event(label: SleepCategory.ambient, start: 500, duration: 40),
      ]);
    }

    testWidgets('带录音的片段集中在一张卡里，没有录音的类别不在里面', (tester) async {
      await pumpReport(tester, mixed());

      expect(inCard(ReportKeys.snoreClips, find.byIcon(Icons.play_circle_outline)),
          findsNWidgets(2),
          reason: '呼吸声、咳嗽、环境噪音都不该出现——它们没有录音，'
              '而这张卡存在的理由就是播放键夹在它们中间找不到');
    });

    testWidgets('段数和总时长直接写出来——现在这个数是真能听到的', (tester) async {
      await pumpReport(tester, mixed());

      // 30 + 20 = 50 秒。整句精确比——「共 2 段」这几个字在
      // 「鼾声段时长」卡里也有，containing 会撞上。
      //
      // ⚠️ 这个断言经历过一次反转：片段被截成 20 秒那阵子，这里报的是
      // **事件总和**（能听 50 秒？不，是两段各 20 秒），所以当时改成只报
      // 段数和上限。现在片段录的是整段事件，这个和就是真能听到的总长。
      expect(find.text('共 2 段 · 50 秒，点一下试听'), findsOneWidget);
    });

    testWidgets('超过 20 分钟的段按上限算，并明说只保留了开头', (tester) async {
      // 真实数据里出现过一段 1947 秒的鼾声；片段上限是 20 分钟（1200 秒）。
      // 旧实现把事件跨度直接相加，副标题会写成「32 分」，比能听的多出 12 分。
      clipStore.saved['sess/long.wav'] = Float32List(10);
      final session = buildSession(events: [
        event(
            label: SleepCategory.snore,
            start: 1750,
            duration: 1947,
            snore: 0.95,
            clipPath: 'sess/long.wav'),
      ]);
      await pumpReport(tester, session);

      expect(find.text('共 1 段 · 20 分，点一下试听'), findsOneWidget,
          reason: '1947 秒的段实际只能听到 1200 秒');
      expect(find.text('超过 20 分钟的段落只保留开头 20 分钟（共 1 段）。'),
          findsOneWidget,
          reason: '截断必须明说，否则用户以为 1947 秒整段都在');
      expect(inCard(ReportKeys.snoreClips, find.text('1947s')), findsNothing,
          reason: '行里显示的也该是能听到的长度');
      expect(inCard(ReportKeys.snoreClips, find.text('1200s')), findsOneWidget);
    });

    testWidgets('排在「事件明细」前面', (tester) async {
      // 这张卡存在的意义就是**不用翻**。放到最后一张等于没做。
      await pumpReport(tester, mixed());

      // 比的是卡片本身的位置，不是标题文字的位置——顺序是结构问题
      final clips = tester.getTopLeft(find.byKey(ReportKeys.snoreClips)).dy;
      final details = tester.getTopLeft(find.byKey(ReportKeys.eventDetail)).dy;
      expect(clips, lessThan(details),
          reason: '鼾声录音排在 y=$clips，事件明细排在 y=$details');
    });

    testWidgets('和「事件明细」共享播放状态', (tester) async {
      await pumpReport(tester, mixed());

      await tester.tap(
          inCard(ReportKeys.snoreClips, find.byIcon(Icons.play_circle_outline)).first);
      await tester.pumpAndSettle();

      // 两处认的是**同一个事件下标**，所以在任一处点了播，
      // 另一处也要跟着变——不然会出现两个播放键同时亮着
      expect(inCard(ReportKeys.snoreClips, find.byIcon(Icons.stop_circle_outlined)),
          findsOneWidget);
      expect(inCard(ReportKeys.eventDetail, find.byIcon(Icons.stop_circle_outlined)),
          findsOneWidget);
    });

    testWidgets('没打鼾的一晚，整张卡不出现', (tester) async {
      await pumpReport(tester, buildSession(events: [
        event(label: SleepCategory.breathing, start: 100, duration: 300),
      ]));

      // 断的是「卡不在」，所以用 key；标题文字在不在是另一回事
      expect(find.byKey(ReportKeys.snoreClips), findsNothing,
          reason: '不打鼾还占一张卡，就是往报告里塞噪音');
    });

    testWidgets('诊断片段只进事件明细，不混进「录音片段」卡', (tester) async {
      // 诊断片段的长度由用户设置决定，按事件时长汇总「可听」会失真。
      await pumpReport(tester, buildSession(events: [
        event(
          label: SleepCategory.ambient,
          start: 100,
          duration: 600,
          clipPath: 'sess/a.wav',
        ),
      ]));

      expect(find.byKey(ReportKeys.snoreClips), findsNothing);
      expect(
        inCard(
          ReportKeys.eventDetail,
          find.byIcon(Icons.play_circle_outline),
        ),
        findsOneWidget,
        reason: '事件明细里仍然可以试听',
      );
    });

    testWidgets('打了鼾却一段录音都没有 —— 说清楚为什么', (tester) async {
      // 用户把「保留鼾声片段」关了，或者那是关闭之前的记录。
      // 不给理由的话，「怎么没有」会变成一个谜。
      await pumpReport(tester, buildSession(events: [
        event(label: SleepCategory.snore, start: 100, duration: 30, snore: 0.8),
      ]));

      expect(find.byKey(ReportKeys.snoreClips), findsOneWidget);
      expect(find.text('录音片段'), findsOneWidget,
          reason: '标题该是用户看得懂的话，这条是**文案**断言');
      expect(find.textContaining('没有留下录音'), findsOneWidget);
      expect(find.byIcon(Icons.play_circle_outline), findsNothing);
    });
  });

  group('每条鼾声的分贝', () {
    testWidgets('有电平的显示「约」多少分贝', (tester) async {
      await pumpReport(tester, buildSession(events: [
        event(
          label: SleepCategory.snore,
          start: 100,
          duration: 12,
          snore: 0.8,
          peakRms: 0.3, // 约 84 分贝
        ),
      ]));

      expect(find.text('~84dB'), findsOneWidget,
          reason: '**必须带波浪号**：那是「约」的意思，不带会读成测量值。'
              '手机麦克风没有校准，这个数误差有 ±10 分贝');
    });

    testWidgets('老记录没有电平 —— 什么都不显示，也不显示 ~0dB', (tester) async {
      // ⚠️ 这条是重点。0 分贝是「极其安静」，而真相是「那时候没记电平」。
      // 用 0 顶上去比不显示更糟——它会让人以为那一夜安静得不正常。
      await pumpReport(tester, buildSession(events: [
        event(label: SleepCategory.snore, start: 100, duration: 12, snore: 0.8),
      ]));

      expect(find.textContaining('dB'), findsNothing);
    });
  });

  group('睡眠声音评分', () {
    testWidgets('仪表显示的是评分，且方向是"越高越好"', (tester) async {
      final session = buildSession();
      await pumpReport(tester, session);

      final gauge = tester.widget<ScoreGauge>(find.byType(ScoreGauge));
      final expected = scoreSession(session)!;

      expect(gauge.value, expected.total.toDouble());
      expect(gauge.higherIsBetter, isTrue,
          reason: '鼾声指数越高越差，评分越高越好——方向反了颜色就骗人了');
      expect(find.text('睡眠声音评分'), findsOneWidget);
    });

    testWidgets('展示逐项扣分，用户能自己验算', (tester) async {
      final session = buildSession();
      await pumpReport(tester, session);

      expect(find.text('评分构成'), findsOneWidget);
      expect(find.text('满分 100，逐项扣分'), findsOneWidget);
      for (final label in ['鼾声占比', '鼾声连续性', '干扰频次', '环境噪音']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // 验算行
      expect(find.text('100 分逐项扣完'), findsOneWidget);
      expect(find.text('= ${scoreSession(session)!.total}'), findsOneWidget);
    });

    testWidgets('原样展示"这不是睡眠质量"的说明', (tester) async {
      await pumpReport(tester, buildSession());

      expect(find.textContaining('不反映你的睡眠分期'), findsOneWidget);
      expect(find.textContaining('整夜安静但没睡好的人'), findsOneWidget);
    });

    testWidgets('录音太短时不给分，并说明原因', (tester) async {
      final short = buildSession(
        stats: const SessionStats(
          analyzedSeconds: 600, // 10 分钟
          windowsTotal: 200,
          windowsInferred: 0,
          windowsVadSkipped: 200,
          windowsLowConfidence: 0,
          eventCount: 0,
          snoreEventCount: 0,
          snoreSeconds: 0,
          categoryDistribution: {},
        ),
      );
      await pumpReport(tester, short);

      expect(scoreSession(short), isNull);
      expect(find.textContaining('不给出评分'), findsOneWidget);
      // 统一用评分：拿不到分时圆环显示「—」，不再退回鼾声指数
      expect(find.text('—'), findsOneWidget);
      expect(find.text('鼾声指数'), findsNothing);
      expect(find.textContaining('录音太短'), findsOneWidget);
    });

    testWidgets('安静的一夜拿到高分', (tester) async {
      final quiet = buildSession(
        events: const [],
        stats: const SessionStats(
          analyzedSeconds: 28800,
          windowsTotal: 9600,
          windowsInferred: 0,
          windowsVadSkipped: 9600,
          windowsLowConfidence: 0,
          eventCount: 0,
          snoreEventCount: 0,
          snoreSeconds: 0,
          categoryDistribution: {},
        ),
      );
      await pumpReport(tester, quiet);

      final gauge = tester.widget<ScoreGauge>(find.byType(ScoreGauge));
      expect(gauge.value, 100);
      expect(find.text('很安静'), findsOneWidget);
    });
  });

  group('录音质量诊断', () {
    testWidgets('一切正常时不出这张卡，免得凭空制造焦虑', (tester) async {
      await pumpReport(tester, buildSession());
      expect(find.text('录音质量'), findsNothing);
    });

    testWidgets('整晚没触发分析时，明确说这不是"我没打鼾"', (tester) async {
      await pumpReport(
        tester,
        buildSession(
          events: const [],
          stats: const SessionStats(
            analyzedSeconds: 28800,
            windowsTotal: 9600,
            windowsInferred: 0,
            windowsVadSkipped: 9600,
            windowsLowConfidence: 0,
            eventCount: 0,
            snoreEventCount: 0,
            snoreSeconds: 0,
            categoryDistribution: {},
          ),
        ),
      );

      expect(find.text('录音质量'), findsOneWidget);
      expect(find.text('整晚几乎没有触发分析'), findsOneWidget);
      // 光说"没触发"没用，得告诉用户去查什么
      expect(find.textContaining('挡住'), findsWidgets);
    });

    testWidgets('鼾声占比异常高时给出最可能的原因', (tester) async {
      await pumpReport(
        tester,
        buildSession(
          stats: const SessionStats(
            analyzedSeconds: 28800,
            windowsTotal: 9600,
            windowsInferred: 9000,
            windowsVadSkipped: 600,
            windowsLowConfidence: 200,
            eventCount: 3,
            snoreEventCount: 3,
            snoreSeconds: 18720, // 65%
            categoryDistribution: {},
          ),
        ),
      );

      expect(find.textContaining('鼾声占比异常高'), findsOneWidget);
      expect(find.textContaining('风扇'), findsWidgets);
    });
  });


  group('疑似呼吸暂停的信号卡', () {
    /// 造一晚：普通鼾声 + 指定的几个高危信号。
    RecordingSession signalsSession(
      List<({String signal, double start})> signals, {
      bool collected = true,
    }) {
      // 片段要真的"存在"于假存储里，否则 resolve 返回 null，播放键点了没反应
      clipStore.saved['sess/3600000.wav'] = Float32List(10);
      for (final s in signals) {
        clipStore.saved['sess/${s.start.round()}000.wav'] = Float32List(10);
      }
      return buildSession(
          events: [
            event(
              label: SleepCategory.snore,
              start: 3600,
              duration: 180,
              snore: 0.8,
              clipPath: 'sess/3600000.wav',
            ),
            for (final s in signals)
              event(
                label: SleepCategory.breathing,
                start: s.start,
                duration: 3,
                confidence: 0.9,
                signal: s.signal,
                clipPath: 'sess/${s.start.round()}000.wav',
              ),
          ],
          stats: SessionStats(
            analyzedSeconds: 28800,
            windowsTotal: 9600,
            windowsInferred: 9600,
            windowsVadSkipped: 0,
            windowsLowConfidence: 0,
            eventCount: 1 + signals.length,
            snoreEventCount: 1,
            snoreSeconds: 180,
            categoryDistribution: const {},
            signalsCollected: collected,
          ),
        );
    }

    testWidgets('认出来了就一条一条列出来，名字写的是具体那一声', (tester) async {
      await pumpReport(tester, signalsSession([
        (signal: 'Gasp', start: 1000),
        (signal: 'Gasp', start: 2000),
        (signal: 'Gasp', start: 3000),
      ]));

      final card = ReportKeys.apneaSignals;
      expect(inCard(card, find.text('疑似呼吸暂停的信号')), findsOneWidget);
      expect(inCard(card, find.textContaining('整夜共 3 次')), findsOneWidget);
      // 显示的是「倒吸气」「哮鸣」，不是大类名「呼吸声」
      expect(inCard(card, find.text('倒吸气')), findsNWidgets(3));
      expect(inCard(card, find.text('呼吸声')), findsNothing);
    });

    testWidgets('每一条都有播放键', (tester) async {
      await pumpReport(tester, signalsSession([
        (signal: 'Gasp', start: 1000),
        (signal: 'Gasp', start: 2000),
      ]));

      // 信号事件的第 1、2 条（第 0 条是默认的鼾声）
      expect(find.byKey(ReportKeys.signalRow(1)), findsOneWidget);
      expect(find.byKey(ReportKeys.signalRow(2)), findsOneWidget);

      final play = find.descendant(
        of: find.byKey(ReportKeys.signalRow(1)),
        matching: find.byIcon(Icons.play_circle_outline),
      );
      expect(play, findsOneWidget);

      await tester.tap(play);
      await tester.pumpAndSettle();
      // 点下去真的要放那一段——而且放的是**这一条**的那一段
      expect(player.playCount, 1);
      expect(player.currentPath, '/fake/clips/sess/1000000.wav');
    });

    testWidgets('一条都没认出来时，说清楚在盯着哪几样', (tester) async {
      await pumpReport(tester, signalsSession(const []));

      final card = ReportKeys.apneaSignals;
      expect(inCard(card, find.textContaining('整夜没有认出')), findsOneWidget);
      // 「这几样」必须写明白，否则用户拿这份东西当「查过了，没问题」
      // 断言整句而不是只找「倒吸气」——底下那段说明里也有这个词
      expect(
        inCard(card, find.textContaining('整夜没有认出这些声音：倒吸气')),
        findsOneWidget,
      );
    });

    testWidgets('老记录说「没收集」，不说「没有」', (tester) async {
      await pumpReport(tester, signalsSession(const [], collected: false));

      final card = ReportKeys.apneaSignals;
      expect(inCard(card, find.textContaining('没有收集这类信号')), findsOneWidget);
      expect(inCard(card, find.textContaining('整夜没有认出')), findsNothing,
          reason: '没查过就不能说查了没有');
    });

    testWidgets('信号事件不进「鼾声录音」卡——那张卡说的不是这件事', (tester) async {
      await pumpReport(tester, signalsSession([
        (signal: 'Gasp', start: 1000),
      ]));

      // 鼾声那一张仍然只有默认的那一段鼾声
      expect(find.byKey(ReportKeys.clipRow(0)), findsOneWidget);
      final snoreCard = find.byKey(ReportKeys.snoreClips);
      expect(
        find.descendant(of: snoreCard, matching: find.text('倒吸气')),
        findsNothing,
      );
    });

    testWidgets('没有分析的记录不出这张卡', (tester) async {
      await pumpReport(
        tester,
        buildSession(
          events: const [],
          stats: const SessionStats(
            analyzedSeconds: 0,
            windowsTotal: 0,
            windowsInferred: 0,
            windowsVadSkipped: 0,
            windowsLowConfidence: 0,
            eventCount: 0,
            snoreEventCount: 0,
            snoreSeconds: 0,
            categoryDistribution: {},
          ),
        ),
      );

      expect(find.text('疑似呼吸暂停的信号'), findsNothing);
    });
  });


  group('详细视图（原始 AudioSet 标签）', () {
    /// 一张刻意留了两个**没映射**索引的映射表。
    SleepClassMap tinyMap() => SleepClassMap.fromJson({
          'model': 'test-model',
          'num_classes': 11,
          'categories': {
            'snore': [0],
            'breathing': [1],
            'cough': [2],
            'sneeze': [3],
            'vocal': [4],
            'movement': [5],
            'ambient': [6],
            'deviceNoise': [7],
            'silence': [10],
          },
          'core_snore': [0],
          'id2label': {
            '0': 'Snoring',
            '1': 'Gasp',
            '2': 'Cough',
            '3': 'Sneeze',
            '4': 'Speech',
            '5': 'Rustle',
            '6': 'Rain',
            '7': 'Mechanical fan',
            '8': 'Thunder', // 未映射
            '9': 'Alarm', // 未映射
            '10': 'Silence',
          },
        });

    RecordingSession labelled(Map<String, int> counts) => buildSession(
          stats: SessionStats(
            analyzedSeconds: 28800,
            windowsTotal: 9600,
            windowsInferred: 9600,
            windowsVadSkipped: 0,
            windowsLowConfidence: 0,
            eventCount: 1,
            snoreEventCount: 1,
            snoreSeconds: 180,
            categoryDistribution: const {},
            signalsCollected: true,
            rawLabelCounts: counts,
          ),
        );

    /// 点入口，进那一页。
    Future<void> openDetail(WidgetTester tester) async {
      await tester.tap(find.byKey(ReportKeys.rawLabels));
      await tester.pumpAndSettle();
    }

    testWidgets('报告里只留一个入口：摘要和「未映射」在外面，表不铺出来', (tester) async {
      await pumpReport(
        tester,
        labelled({'Snoring': 100, 'Thunder': 30}),
        classMap: tinyMap(),
      );

      final card = ReportKeys.rawLabels;
      expect(inCard(card, find.text('详细视图')), findsOneWidget);
      // ⚠️ 这两句是**扫一眼就该看见的**，所以留在报告里，不藏进二级页
      expect(inCard(card, find.textContaining('共 2 种标签')), findsOneWidget);
      expect(inCard(card, find.textContaining('没有归进任何大类')), findsOneWidget);
      // 但表本身不在这儿
      expect(find.text('Snoring'), findsNothing);
      expect(find.text('Male speech, man speaking'), findsNothing);
    });

    testWidgets('点入口进那一页，中文对照跟着出来', (tester) async {
      await pumpReport(
        tester,
        labelled({'Mechanical fan': 75, 'Thunder': 25}),
        classMap: tinyMap(),
      );
      await openDetail(tester);

      // 到那一页了：标题还在，而且能看见表
      expect(find.text('详细视图'), findsWidgets);
      // ⚠️ 挑的这两个标签**中文和大类名不重名**——用 Snoring 的话，
      // 它的中文是「鼾声」，而它归的大类也叫「鼾声」，一行里出现两次，
      // findsOneWidget 会红，而那不是 bug 是断言写得不严谨。
      expect(find.text('Mechanical fan'), findsOneWidget);
      expect(find.text('机械风扇'), findsOneWidget);
      expect(find.text('雷声'), findsOneWidget);
      // 百分比和大类对照也在这儿
      expect(find.text('75.0%'), findsOneWidget);
      expect(find.text('设备噪音'), findsOneWidget);
      // 页脚那句说明
      expect(find.textContaining('模型的原话，不是结论'), findsOneWidget);
    });

    testWidgets('那一页能返回', (tester) async {
      await pumpReport(
        tester,
        labelled({'Snoring': 100}),
        classMap: tinyMap(),
      );
      await openDetail(tester);
      expect(find.text('Snoring'), findsOneWidget);

      // ⚠️ **不要用 `tester.pageBack()`**：它找的是英文的 `tooltip: "Back"`，
      // 而测试跑在中文下（tooltip 是「返回」），于是找不到按钮直接失败。
      // 按**图标**点才是与语言无关的——这就是「平台语言让测试红而本机绿」那个
      // 老坑换了个地方冒出来。
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // 回到报告：入口在，表不在
      expect(find.byKey(ReportKeys.rawLabels), findsOneWidget);
      expect(find.text('Snoring'), findsNothing);
    });

    testWidgets('未映射的标签标出来，并且说清有几样', (tester) async {
      await pumpReport(
        tester,
        labelled({'Snoring': 100, 'Thunder': 30, 'Alarm': 20}),
        classMap: tinyMap(),
      );
      await openDetail(tester);

      // Thunder / Alarm 都不在映射表里
      expect(find.text('未映射'), findsNWidgets(2));
      expect(find.textContaining('其中 2 种没有归进任何大类'), findsOneWidget);
    });

    testWidgets('拿不到映射表时列标签，但**不标「未映射」**', (tester) async {
      // ⚠️ 这几条是重点。第一版把「没有映射表」和「未映射」画成了同一个样子：
      // 拿不到表时整个列表全标成「未映射」，顶上还说「其中 N 种没有归进任何
      // 大类」——那是**假消息**。刚装好的 App 就是这样（映射表原来跟着模型
      // 懒加载，没录过音就还没读）。
      await pumpReport(tester, labelled({'Snoring': 100, 'Thunder': 30}));
      await openDetail(tester);

      expect(find.text('Snoring'), findsOneWidget);
      expect(find.text('Thunder'), findsOneWidget);
      expect(find.text('未映射'), findsNothing);
      expect(find.textContaining('没有归进任何大类'), findsNothing);
    });

    testWidgets('英文界面下不显示中文对照', (tester) async {
      tester.view.physicalSize = const Size(900, 4200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(
        labelled({'Mechanical fan': 100}),
        classMap: tinyMap(),
        locale: const Locale('en'),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ReportKeys.rawLabels));
      await tester.pumpAndSettle();

      expect(find.text('Mechanical fan'), findsOneWidget);
      expect(find.text('机械风扇'), findsNothing);
    });

    testWidgets('老记录（没有原始标签）连入口都不出现', (tester) async {
      // 给一个点进去空空如也的入口，比不出现更让人困惑。
      await pumpReport(tester, buildSession());

      expect(find.text('详细视图'), findsNothing);
    });

    testWidgets('入口压在统计后面、但在「事件明细」之前', (tester) async {
      await pumpReport(tester, labelled({'Snoring': 100}), classMap: tinyMap());

      final raw = tester.getTopLeft(find.byKey(ReportKeys.rawLabels)).dy;
      final detail = tester.getTopLeft(find.byKey(ReportKeys.eventDetail)).dy;
      expect(raw, greaterThan(0));
      expect(raw, lessThan(detail), reason: '入口应当排在「事件明细」之前');
    });
  });

  group('formatSpan', () {
    test('小于一小时只显示分钟', () {
      expect(formatSpan(0), '0m');
      expect(formatSpan(90), '1m');
      expect(formatSpan(300), '5m');
    });

    test('超过一小时显示 h 和 m', () {
      expect(formatSpan(3600), '1h 0m');
      expect(formatSpan(5460), '1h 31m');
      expect(formatSpan(28800), '8h 0m');
    });
  });

  group('鼾声展示门槛（只影响显示，不动录音）', () {
    // 用本组自己构造的事件，不用共享 fixture：那边 `confidence` 和
    // `snore` 是两个独立的参数（默认 0.7 / 0.0），而**过滤看的是
    // 界面上显示的那个 `confidence`**——真实模型里 dominant 是鼾声时
    // 两者本来就是同一个数，这里显式写成一致，免得测出一个假行为。
    RecordingSession sessionOf(List<SoundEvent> events, {int snores = 2}) =>
        buildSession(
          events: events,
          stats: SessionStats(
            analyzedSeconds: 28800,
            windowsTotal: 9600,
            windowsInferred: 3200,
            windowsVadSkipped: 6000,
            windowsLowConfidence: 2900,
            eventCount: events.length,
            snoreEventCount: snores,
            snoreSeconds: events
                .where((e) => e.isSnore)
                .fold(0.0, (sum, e) => sum + e.durationSeconds),
            categoryDistribution: const {},
          ),
        );

    RecordingSession twoSnores() => sessionOf([
          event(
              label: SleepCategory.snore,
              start: 3600,
              duration: 180,
              confidence: 0.82,
              clipPath: 'sess/100000.wav'),
          event(
              label: SleepCategory.snore,
              start: 9000,
              duration: 60,
              confidence: 0.71,
              clipPath: 'sess/200000.wav'),
          event(label: SleepCategory.cough, start: 7200, duration: 12,
              confidence: 0.40),
          event(label: SleepCategory.vocal, start: 14400, duration: 24,
              confidence: 0.50),
          event(label: SleepCategory.breathing, start: 2000, duration: 300,
              confidence: 0.60),
        ]);

    test('默认 0：全部显示', () {
      final vm = buildVm(twoSnores());
      expect(vm.snoreThresholdPercent, 0);
      expect(vm.session.events.length, 5);
      expect(vm.session.stats.snoreEventCount, 2);
    });

    test('筛掉低把握的鼾声，别的类别一个都不少', () async {
      final vm = buildVm(twoSnores());
      await vm.setSnoreThresholdPercent(80);

      final labels =
          vm.session.events.map((e) => e.label).toList(growable: false);
      expect(labels.where((l) => l == SleepCategory.snore).length, 1,
          reason: '0.82 那段留下，0.71 那段被筛掉');
      expect(labels, contains(SleepCategory.cough),
          reason: '只筛鼾声——咳嗽再没把握也不该消失');
      expect(labels, contains(SleepCategory.vocal));
      expect(labels, contains(SleepCategory.breathing));
    });

    test('事件派生的统计跟着重算', () async {
      final vm = buildVm(twoSnores());
      await vm.setSnoreThresholdPercent(80);

      expect(vm.session.stats.snoreEventCount, 1);
      expect(vm.session.stats.snoreSeconds, 180, reason: '只剩那段 180 秒的');
      expect(vm.session.stats.eventCount, 4);
    });

    test('录音侧的事实一个都不动', () async {
      final before = twoSnores().stats;
      final vm = buildVm(twoSnores());
      await vm.setSnoreThresholdPercent(80);
      final after = vm.session.stats;

      // 这几个不是从事件推出来的。改了它们就是在编造「这一夜录到了什么」，
      // 而那正是报告里最不该撒谎的部分。
      expect(after.analyzedSeconds, before.analyzedSeconds);
      expect(after.windowsTotal, before.windowsTotal);
      expect(after.windowsInferred, before.windowsInferred);
      expect(after.windowsVadSkipped, before.windowsVadSkipped);
      expect(after.windowsLowConfidence, before.windowsLowConfidence);
    });

    test('「还有几段没显示」数得出来', () async {
      final vm = buildVm(twoSnores());
      expect(vm.allSnoreCount, 2, reason: '这一夜原本有两段鼾声');
      expect(vm.session.stats.snoreEventCount, 2);

      await vm.setSnoreThresholdPercent(80);
      expect(vm.allSnoreCount, 2, reason: '总数不受筛选影响');
      expect(vm.session.stats.snoreEventCount, 1);
      expect(vm.allSnoreCount - vm.session.stats.snoreEventCount, 1,
          reason: '界面靠这个差值说「还有 1 段没有显示」');
    });

    test('拨回 0，全部回来', () async {
      final vm = buildVm(twoSnores());
      await vm.setSnoreThresholdPercent(80);
      expect(vm.session.events.length, 4);

      await vm.setSnoreThresholdPercent(0);
      expect(vm.session.events.length, 5, reason: '数据一直都在，只是刚才没显示');
      expect(vm.session.stats.snoreEventCount, 2);
    });

    test('改门槛会停掉正在播的片段', () async {
      // 过滤一变，列表下标就指到别的事件上了——不停的话面板还在响，
      // 而它对应的已经不是同一段声音。
      clipStore.saved['sess/100000.wav'] = Float32List(16000);
      final vm = buildVm(twoSnores());
      await vm.openClip(0);
      expect(vm.playingIndex, 0);

      await vm.setSnoreThresholdPercent(80);
      expect(vm.playingIndex, -1);
    });

    test('筛过之后，下标仍然指对事件', () async {
      // 界面用的下标和 ViewModel 用的必须是同一个空间，
      // 否则点第 2 条听到的是第 3 条。
      final vm = buildVm(sessionOf([
        event(
            label: SleepCategory.snore,
            start: 100,
            duration: 60,
            confidence: 0.20,
            clipPath: 'sess/100000.wav'),
        event(
            label: SleepCategory.snore,
            start: 200,
            duration: 90,
            confidence: 0.90,
            clipPath: 'sess/200000.wav'),
      ]));
      await vm.setSnoreThresholdPercent(80);

      clipStore.saved['sess/200000.wav'] = Float32List(16000);
      expect(vm.session.events.length, 1);
      final opened = await vm.openClip(0);
      expect(opened, isNotNull);
      expect(opened!.eventSeconds, 90);
    });
  });

  group('环境声展示门槛', () {
    RecordingSession nightWithAmbient() => buildSession(
          events: [
            event(
                label: SleepCategory.ambient,
                start: 100,
                duration: 30,
                confidence: 0.70),
            event(
                label: SleepCategory.ambient,
                start: 300,
                duration: 30,
                confidence: 0.20),
            event(
                label: SleepCategory.ambient,
                start: 600,
                duration: 30,
                confidence: 0.45),
            event(
                label: SleepCategory.snore,
                start: 1000,
                duration: 60,
                confidence: 0.30,
                snore: 0.30),
            event(label: SleepCategory.cough, start: 2000, duration: 12,
                confidence: 0.10),
          ],
        );

    test('默认 0：全部显示，环境声一条不少', () {
      final vm = buildVm(nightWithAmbient());
      expect(vm.ambientThresholdPercent, 0);
      expect(vm.session.events.length, 5);
      expect(vm.allAmbientCount, 3);
      expect(vm.visibleAmbientCount, 3);
    });

    test('只筛低把握的环境声，鼾声和咳嗽不受影响', () async {
      final vm = buildVm(nightWithAmbient());
      await vm.setAmbientThresholdPercent(50);

      final labels = vm.session.events.map((e) => e.label).toList();
      expect(labels.where((l) => l == SleepCategory.ambient).length, 1,
          reason: '0.70 那条留下，0.20 / 0.45 被筛掉');
      expect(labels, contains(SleepCategory.snore),
          reason: '环境声门槛不该带走鼾声——哪怕它只有 0.30');
      expect(labels, contains(SleepCategory.cough),
          reason: '别的类别同样不受影响');
      expect(vm.session.stats.eventCount, 3);
      expect(vm.session.stats.snoreEventCount, 1);
    });

    test('「还有几条没显示」数得出来', () async {
      final vm = buildVm(nightWithAmbient());
      await vm.setAmbientThresholdPercent(50);

      expect(vm.allAmbientCount, 3, reason: '总数不受筛选影响');
      expect(vm.visibleAmbientCount, 1);
      expect(vm.allAmbientCount - vm.visibleAmbientCount, 2);
    });

    test('设置会写进仓库', () async {
      final settings = FakeRecordingController();
      final vm = buildVm(nightWithAmbient(), settings: settings);
      await vm.setAmbientThresholdPercent(60);
      expect(settings.ambientPercent, 60);
    });

    test('解析路径期间改了门槛，这条不再起播', () async {
      // 点播放 → 路径还没解析出来 → 改了门槛（筛后下标已经指到别的
      // 事件上）。没有这道守卫的话，面板会播出另一段声音。
      clipStore.saved['sess/100000.wav'] = Float32List(16000);
      clipStore.blockResolve = Completer<void>();
      final vm = buildVm(buildSession(events: [
        event(
            label: SleepCategory.ambient,
            start: 100,
            duration: 30,
            confidence: 0.60,
            clipPath: 'sess/100000.wav'),
      ]));

      final opening = vm.openClip(0);
      expect(vm.loadingIndex, 0, reason: '已经进入解析阶段');

      await vm.setAmbientThresholdPercent(50); // 改门槛会先停播
      clipStore.blockResolve!.complete();

      expect(await opening, isNull, reason: '停过播了，这条不该再响');
      expect(vm.playingIndex, -1);
    });

    test('解析路径期间页面销毁，这条不再起播', () async {
      clipStore.saved['sess/100000.wav'] = Float32List(16000);
      clipStore.blockResolve = Completer<void>();
      final vm = buildVm(buildSession(events: [
        event(
            label: SleepCategory.snore,
            start: 100,
            duration: 30,
            clipPath: 'sess/100000.wav'),
      ]));

      final opening = vm.openClip(0);
      vm.dispose();
      clipStore.blockResolve!.complete();

      expect(await opening, isNull);
    });

    test('写门槛期间点播的片段，落定后会被停掉', () async {
      // 写库是异步的。这期间界面还拿着旧会话，用户可能点播了马上要
      // 被筛掉的片段；落定后必须再停一次，否则它会一直响。
      clipStore.saved['sess/100000.wav'] = Float32List(16000);
      final settings = FakeRecordingController();
      settings.blockAmbientSave = Completer<void>();
      final vm = buildVm(
        buildSession(events: [
          event(
              label: SleepCategory.ambient,
              start: 100,
              duration: 30,
              confidence: 0.20,
              clipPath: 'sess/100000.wav'),
        ]),
        settings: settings,
      );

      final saving = vm.setAmbientThresholdPercent(50); // 卡在写库
      final opened = await vm.openClip(0);
      expect(opened, isNotNull, reason: '旧会话里这条还在，能播');
      expect(vm.playingIndex, 0);

      settings.blockAmbientSave!.complete();
      await saving;

      expect(vm.playingIndex, -1, reason: '这条马上被筛掉，不能继续响');
      expect(vm.session.events, isEmpty);
    });

    test('拨回 0，全部回来', () async {
      final vm = buildVm(nightWithAmbient());
      await vm.setAmbientThresholdPercent(50);
      expect(vm.session.events.length, 3);

      await vm.setAmbientThresholdPercent(0);
      expect(vm.session.events.length, 5, reason: '数据一直都在，只是刚才没显示');
    });

    testWidgets('有环境声时显示这张卡，滑块能改门槛并说出隐藏了多少条', (tester) async {
      final settings = FakeRecordingController();
      final vm = buildVm(nightWithAmbient(), settings: settings);
      tester.view.physicalSize = const Size(900, 4200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(localizedApp(home: ReportView(viewModel: vm)));
      await tester.pumpAndSettle();

      expect(find.text('显示哪些环境声'), findsOneWidget);
      final slider = find.descendant(
        of: find.byKey(ReportKeys.ambientFilter),
        matching: find.byType(Slider),
      );
      expect(slider, findsOneWidget);

      await tester.drag(slider, const Offset(250, 0));
      await tester.pumpAndSettle();

      expect(settings.ambientPercent, greaterThan(0));
      expect(find.textContaining('环境声没有显示'), findsOneWidget,
          reason: '筛掉了多少必须说出来，不能只给一份「变干净了」的报告');
    });

    testWidgets('一条环境声都没有的夜晚不显示这张卡', (tester) async {
      // 默认 fixture 是鼾声/咳嗽/梦话/呼吸，没有环境声。
      await pumpReport(tester, buildSession());
      expect(find.byKey(ReportKeys.ambientFilter), findsNothing);
    });
  });

  group('用户撤销鼾声判决', () {
    testWidgets('被撤销的鼾声显示标记和计分说明', (tester) async {
      await pumpReport(
        tester,
        buildSession(events: [
          event(
            id: 42,
            label: SleepCategory.snore,
            start: 100,
            duration: 60,
            userLabel: EventUserLabel.notSnore,
          ),
        ]),
      );

      expect(find.textContaining('已标记：不是鼾声'), findsWidgets);
      expect(find.textContaining('已由你标记为不是鼾声'), findsOneWidget);
    });

    test('标记后不计入鼾声统计，撤销后恢复', () async {
      final settings = FakeRecordingController();
      final vm = buildVm(
        buildSession(events: [
          event(id: 42, label: SleepCategory.snore, start: 100, duration: 60),
        ]),
        settings: settings,
      );

      await vm.setUserLabelForEvent(
        vm.session.events.first,
        EventUserLabel.notSnore,
      );

      expect(settings.userLabelUpdates, [(42, EventUserLabel.notSnore)]);
      expect(vm.session.events.first.userLabel, EventUserLabel.notSnore);
      expect(vm.session.stats.snoreEventCount, 0);
      expect(vm.session.stats.snoreSeconds, 0);

      await vm.setUserLabelForEvent(vm.session.events.first, null);

      expect(vm.session.events.first.userLabel, isNull);
      expect(vm.session.stats.snoreEventCount, 1);
      expect(vm.session.stats.snoreSeconds, 60);
    });
  });
}
