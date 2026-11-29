import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../domain/analysis/night_grouping.dart';
import '../../../../domain/analysis/sleep_score.dart';
import '../../../../domain/models/recording_session.dart';
import '../../../../domain/repositories/locale_controller.dart';
import '../../../../domain/repositories/recording_controller.dart'
    show kVadThresholdDbMax, kVadThresholdDbMin;
import '../../../core/l10n/l10n_context.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/score_gauge.dart';
import '../../../core/widgets/section_card.dart';
import '../../archive/views/archive_view.dart';
import '../../diagnostic/views/diagnostic_view.dart';
import '../../recording/view_models/recording_view_model.dart';
import '../../recording/views/recording_view.dart';
import '../../report/view_models/report_view_model.dart';
import '../../report/views/report_view.dart';
import '../../trend/views/trend_card.dart';

/// 会话 -> 报告页 ViewModel 的工厂。
///
/// 外壳不需要知道片段存储和播放器怎么装配，只要求"给一个会话，
/// 还我一个能用的报告 ViewModel"。[gaps] 是同一晚中间醒着的空档
/// （单段录音时为空）。
typedef ReportViewModelFactory = ReportViewModel Function(
  RecordingSession session, {
  List<SessionGap> gaps,
});

/// 应用外壳：底部导航 + 三个页面。
class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.localeController,
    required this.recordingViewModel,
    required this.reportViewModelFactory,
  });

  /// 界面语言偏好。关于页上有个选择器。
  final LocaleController localeController;

  final RecordingViewModel recordingViewModel;
  final ReportViewModelFactory reportViewModelFactory;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    widget.recordingViewModel.addListener(_onRecordingChanged);
  }

  @override
  void dispose() {
    widget.recordingViewModel.removeListener(_onRecordingChanged);
    super.dispose();
  }

  /// 短于这个秒数（按**实际分析的音频**算，不是按墙钟）就视为可能误触。
  ///
  /// 误点开始再结束，分析到的音频只有一两秒；而真录一小段测试麦克风
  /// 通常有十几秒。取 10 秒：几乎不会打扰正常使用，又能兜住误触。
  static const double _accidentalRecordingSeconds = 10;

  /// 停止录音后自动跳到这一晚的报告。
  ///
  /// 睡醒点「结束」之后，用户要的就是这份报告——还让他自己去报告页翻，
  /// 等于把最重要的一步留给用户找。
  Future<void> _onRecordingChanged() async {
    final finished = widget.recordingViewModel.justFinished;
    if (finished == null) return;
    // 先消费掉，避免后续任何一次 notify 重复跳转。
    widget.recordingViewModel.clearJustFinished();
    if (!mounted) return;

    final id = finished.id;

    // 几秒内误点开始/结束：先问要不要保留。**不静默删除**——真有人会
    // 故意录一小段；也不让它悄悄占一条空记录。
    if (id != null &&
        finished.stats.analyzedSeconds < _accidentalRecordingSeconds) {
      final keep = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.l10n.shortSessionTitle),
          content: Text(
            dialogContext.l10n.shortSessionBody(
              finished.stats.analyzedSeconds.round(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.l10n.delete),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(dialogContext.l10n.keep),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (keep != true) {
        await widget.recordingViewModel.deleteSession(id);
        return; // 留在录音页，不跳转
      }
    }

    setState(() => _tab = 1);
    if (id == null) return;
    // 停止后 sessions 已经重拉过：如果这段和前面的录音属于同一晚，
    // 直接打开**合并后的那一夜**，和列表里的分组保持一致。
    SleepNight? night;
    for (final candidate
        in groupSessionsIntoNights(widget.recordingViewModel.sessions)) {
      if (candidate.ids.contains(id)) {
        night = candidate;
        break;
      }
    }
    final target = night ?? SleepNight([finished]);
    // 等这一帧把报告 tab 切过去，再推详情页。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      openReportPage(
        context,
        widget.recordingViewModel,
        widget.reportViewModelFactory,
        target,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.recordingViewModel,
      builder: (context, _) {
        return Scaffold(
          body: IndexedStack(
            index: _tab,
            children: [
              RecordingView(
                viewModel: widget.recordingViewModel,
                embedded: true,
              ),
              _ReportListView(
                viewModel: widget.recordingViewModel,
                reportViewModelFactory: widget.reportViewModelFactory,
              ),
              _AboutView(
                viewModel: widget.recordingViewModel,
                localeController: widget.localeController,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.mic_none),
                selectedIcon: const Icon(Icons.mic),
                label: context.l10n.tabSleep,
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible:
                      widget.recordingViewModel.sessions.isNotEmpty,
                  // 数字是「几晚」，不是「几段录音」——列表里合并后是
                  // 一晚一张卡，角标要和列表对得上。
                  label: Text(
                    '${groupSessionsIntoNights(widget.recordingViewModel.sessions).length}',
                  ),
                  child: const Icon(Icons.bar_chart_outlined),
                ),
                selectedIcon: const Icon(Icons.bar_chart),
                label: context.l10n.tabReport,
              ),
              NavigationDestination(
                icon: const Icon(Icons.info_outline),
                selectedIcon: const Icon(Icons.info),
                label: context.l10n.tabAbout,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 报告 tab：历史列表，点进去看单晚详情。
class _ReportListView extends StatefulWidget {
  const _ReportListView({
    required this.viewModel,
    required this.reportViewModelFactory,
  });

  final RecordingViewModel viewModel;
  final ReportViewModelFactory reportViewModelFactory;

  @override
  State<_ReportListView> createState() => _ReportListViewState();
}

class _ReportListViewState extends State<_ReportListView> {
  @override
  void initState() {
    super.initState();
    // 不能在这里直接调 loadSessions()：它会在第一个 await 之前同步
    // notifyListeners()，而 initState 是在 build 阶段跑的，会触发
    // 「setState() called during build」。
    //
    // HomeView 用 IndexedStack 一次构建全部三个页面，所以这个 initState
    // 在 App 启动时就会跑到——也就是说这个错误会在每次冷启动时发生。
    // 放到首帧之后再拉数据。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.viewModel.loadSessions();
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    // 同一晚中间停止再开始的几段，展示时合并成一晚；数据仍是一段一条。
    final nights = groupSessionsIntoNights(vm.sessions).reversed.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.reportTitle),
        actions: [
          // 录音中片段目录里还有正在写的 .part，这时候不给清理入口。
          if (vm.sessions.isNotEmpty && !vm.state.isRecording)
            IconButton(
              tooltip: context.l10n.reportDeleteAllClips,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _confirmDeleteAllClips(context),
            ),
        ],
      ),
      body: vm.loadingSessions && nights.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : nights.isEmpty
          ? _EmptyReports()
          : RefreshIndicator(
              onRefresh: vm.loadSessions,
              child: ListView(
                key: const PageStorageKey<String>('report-list'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  // 门槛生效时数字是筛过的，这个原因必须在列表这一层就看得见，
                  // 否则列表和详情页的差异会像是一个 bug。
                  if (vm.snoreThresholdPercent > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        context.l10n.reportListFilterNote(
                          vm.snoreThresholdPercent,
                        ),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textDim,
                              height: 1.5,
                            ),
                      ),
                    ),
                  // 环境声门槛同样会改变下面的统计（事件数、评分），
                  // 原因也得写在数字旁边。
                  if (vm.ambientThresholdPercent > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        context.l10n.reportListAmbientFilterNote(
                          vm.ambientThresholdPercent,
                        ),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textDim,
                              height: 1.5,
                            ),
                      ),
                    ),
                  // 趋势放在最上面：只有一晚时它自己会退化成一句提示。
                  // 传合并后的夜，趋势才是一晚一个点。
                  TrendCard(sessions: [for (final n in nights) n.merged]),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      context.l10n.historyTitle,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  for (final night in nights)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ReportCard(
                        key: HomeKeys.reportCard(night.merged.id!),
                        session: night.merged,
                        onTap: () => _openNight(night),
                        // 一晚可能由多段组成，删除要删整晚
                        onDelete: () => vm.deleteNight(night.ids),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Future<void> _openNight(SleepNight night) => openReportPage(
        context,
        widget.viewModel,
        widget.reportViewModelFactory,
        night,
      );

  Future<void> _confirmDeleteAllClips(BuildContext context) async {
    final vm = widget.viewModel;
    final bytes = await vm.totalClipBytes();
    if (!context.mounted) return;

    if (bytes <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.reportDeleteAllClipsEmpty)),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.reportDeleteAllClips),
        content: Text(
          context.l10n.reportDeleteAllClipsBody(_formatBytes(bytes)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // 对话框开着的时候用户可能已经回去开始录音了；别再报一个假的「已删除」。
    if (vm.state.isRecording) return;

    await vm.deleteAllClips();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.reportDeleteAllClipsDone)),
    );
  }
}

/// 把字节数变成人看得懂的大小（确认对话框里用）。
String _formatBytes(int bytes) {
  if (bytes >= 1 << 30) {
    return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
  }
  if (bytes >= 1 << 20) {
    return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

/// 打开一晚的报告详情。列表卡片点击和「停止录音后自动跳转」共用。
Future<void> openReportPage(
  BuildContext context,
  RecordingViewModel viewModel,
  ReportViewModelFactory factory,
  SleepNight night,
) async {
  // 列表里不带事件，进详情前按 id 取完整数据。一晚可能由多段组成，
  // 每段都要读——拼起来才是这一夜。
  final loaded = <RecordingSession>[];
  for (final segment in night.segments) {
    final id = segment.id;
    if (id == null) continue;
    final full = await viewModel.loadSession(id);
    if (full != null) loaded.add(full);
  }
  if (!context.mounted || loaded.isEmpty) return;

  final mergedNight = SleepNight(loaded);
  final reportVm = factory(mergedNight.merged, gaps: mergedNight.gaps);
  // 合并夜由多段组成：删片段时要把每一段的文件都删掉。
  reportVm.segmentIds = [
    for (final segment in loaded)
      if (segment.id != null) segment.id!,
  ];
  await Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ReportView(viewModel: reportVm)));
  // 退出报告页要停掉播放并释放资源，否则声音会继续响。
  reportVm.dispose();
  // 报告页里可能调过鼾声展示门槛；列表的评分按同一个门槛算，
  // 回来必须重拉，否则两处又对不上了。
  if (context.mounted) await viewModel.loadSessions();
}

class _EmptyReports extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.nightlight_outlined,
              size: 56,
              color: AppColors.textDim.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.noReportsTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.noReportsBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textDim,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    super.key,
    required this.session,
    required this.onTap,
    required this.onDelete,
  });

  final RecordingSession session;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = session.stats;
    final started = session.startedAt;

    // 列表只用一个指标：评分（和详情页左侧大环是同一个数）。
    // 录音太短拿不到评分时显示「—」，不再退回鼾声指数——
    // 两个指标换着显示，读的人分不清这个圆环到底代表什么。
    final score = scoreSession(session);
    final ringValue = score != null ? score.total.toDouble() : 0.0;
    final ringText = score != null ? '${score.total}' : '—';
    final ringLabel = context.l10n.reportCardScoreShort;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              // 左侧一个小环，扫一眼就能比较各晚
              SizedBox(
                width: 64,
                height: 64,
                child: CustomPaint(
                  painter: _MiniRingPainter(
                    progress: (ringValue / 100).clamp(0.0, 1.0),
                    // 评分越高越好；拿不到分时圆环置灰，不表达好坏。
                    color: score != null
                        ? gaugeColorFor(value: ringValue, higherIsBetter: true)
                        : AppColors.textDim,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ringText,
                          key: HomeKeys.reportCardScore,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        Text(
                          ringLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textDim,
                            fontSize: 8,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // 整句交给 ARB：中文是「10月7日」，英文不能照拼
                      context.l10n.reportCardTime(
                        started.month,
                        started.day,
                        '${started.hour.toString().padLeft(2, '0')}:'
                        '${started.minute.toString().padLeft(2, '0')}',
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (session.endedAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.reportCardSleepDuration(
                          formatSpan(session.duration.inSeconds.toDouble()),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textDim,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      context.l10n.reportCardSummary(
                        s.snoreEventCount,
                        formatSpan(s.snoreSeconds),
                        s.eventCount,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textDim,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                color: AppColors.textDim,
                tooltip: context.l10n.delete,
                onPressed: () => _confirmDelete(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.deleteConfirmTitle),
        content: Text(context.l10n.deleteConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (ok == true) onDelete();
  }
}

/// 列表里的小圆环，和详情页的大仪表同一套颜色规则。
class _MiniRingPainter extends CustomPainter {
  _MiniRingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.shortestSide - stroke) / 2,
    );

    canvas.drawCircle(
      rect.center,
      rect.width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = AppColors.surfaceHigh,
    );
    canvas.drawArc(
      rect,
      -1.5707963,
      6.2831853 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_MiniRingPainter old) =>
      old.progress != progress || old.color != color;
}

/// 测试锚点。和 `ReportKeys` 一个规矩：**定位用 key，文案用 text**。
abstract final class HomeKeys {
  /// 关于页整棵子树。
  ///
  /// `_AboutView` 是私有的，测试没法按类型找它；而"这一页有没有混进中文"
  /// 这种检查需要能把它单独圈出来——整棵树里还混着别的页面。
  static const ValueKey<String> aboutView = ValueKey('home-about-view');

  /// 「关于」页底部那行版本号。
  static const ValueKey<String> version = ValueKey('home-version');

  /// 报告列表卡片圆环里的数字（评分，或不足 90 分钟时的鼾声指数）。
  static const ValueKey<String> reportCardScore = ValueKey('home-report-score');

  /// 报告列表里的一晚（合并后以第一段的 id 为键）。
  static ValueKey<String> reportCard(int id) =>
      ValueKey('home-report-card-$id');
}

/// 关于页的分组小标题：把「设置 / 关于 / 数据与工具」分开。
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text, {this.top = 12});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(4, top, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: AppColors.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// 关于页：说明 App 做什么、不做什么，以及音频片段的隐私开关。
class _AboutView extends StatelessWidget {
  const _AboutView({required this.viewModel, required this.localeController});

  final RecordingViewModel viewModel;
  final LocaleController localeController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      key: HomeKeys.aboutView,
      appBar: AppBar(title: Text(context.l10n.tabAbout)),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _GroupLabel(context.l10n.aboutGroupSettings, top: 4),
            _LanguageCard(controller: localeController),
            const SizedBox(height: 12),
            _ClipRecordingCard(viewModel: viewModel),
            const SizedBox(height: 12),
            _AdvancedCard(viewModel: viewModel),
            const SizedBox(height: 20),
            _GroupLabel(context.l10n.aboutGroupAbout),
            SectionCard(
              title: context.l10n.aboutWhatTitle,
              child: Text(
                context.l10n.aboutWhatBody,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.7),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: context.l10n.aboutPrivacyTitle,
              subtitle: context.l10n.aboutPrivacySubtitle,
              child: Text(
                context.l10n.aboutPrivacyBody,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.7),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: context.l10n.aboutNotTitle,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.aboutNotBody,
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.7,
                      color: AppColors.textDim,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // 分贝是估算的，这条必须在用户看得到的地方说清楚——
                  // 不然他会拿它跟真的声级计比，然后发现对不上。
                  Text(
                    context.l10n.levelApproxNote,
                    style: theme.textTheme.labelSmall?.copyWith(
                      height: 1.6,
                      color: AppColors.textDim,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _GroupLabel(context.l10n.aboutGroupTools),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.cloud_upload_outlined,
                  color: AppColors.accent,
                ),
                title: Text(context.l10n.archiveEntry),
                subtitle: Text(
                  context.l10n.archiveEntrySubtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textDim,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context).pushNamed(ArchiveView.routeName),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.memory, color: AppColors.accent),
                title: Text(context.l10n.diagnosticEntry),
                subtitle: Text(
                  context.l10n.diagnosticEntrySubtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textDim,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context).pushNamed(DiagnosticView.routeName),
              ),
            ),
            const _VersionFooter(),
          ],
        ),
      ),
    );
  }
}

/// 「关于」页最底下那行版本号。
///
/// ## 为什么从系统读，而不是写个常量
///
/// 版本号在这里是**给用户验货用的**：他刚装完一版，想知道「我装的是新的吗」。
/// 写死常量的话每次发版都得记得改，而发版是 `semantic-release` **自动**去改
/// `pubspec.yaml` 的，人根本不经过这里，迟早漂掉。
/// `package_info_plus` 读的是**系统里那个已经装好的包**，显示的一定是真正
/// 在跑的那一版。
class _VersionFooter extends StatefulWidget {
  const _VersionFooter();

  @override
  State<_VersionFooter> createState() => _VersionFooterState();
}

class _VersionFooterState extends State<_VersionFooter> {
  /// 只解析一次。`IndexedStack` 会让这个 State 长期活着，但别指望这件事——
  /// 每次 build 都去问一遍平台通道是白花力气。
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _info,
      builder: (context, snap) {
        final info = snap.data;
        // 拿不到就什么都不显示。版本号是补充信息，不是这一页的内容——
        // 为它显示一行错误，只会让人以为应用坏了。
        if (info == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Text(
            context.l10n.aboutVersion(info.version, info.buildNumber),
            key: HomeKeys.version,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: AppColors.textDim),
          ),
        );
      },
    );
  }
}

/// 音频片段的开关。
///
/// 默认开着——否则"试听这一晚的鼾声"这个功能等于不存在。但必须显眼、
/// 必须能一键关掉，并且说清楚关掉之后会失去什么、开着会占多少空间。
class _ClipRecordingCard extends StatelessWidget {
  const _ClipRecordingCard({required this.viewModel});

  final RecordingViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = viewModel.recordClips;

    return SectionCard(
      title: context.l10n.clipCardTitle,
      subtitle: context.l10n.clipCardSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: enabled,
            onChanged: (v) => viewModel.setRecordClips(v),
            title: Text(
              enabled ? context.l10n.clipOn : context.l10n.clipOff,
              style: theme.textTheme.bodyMedium,
            ),
            subtitle: Text(
              enabled
                  ? context.l10n.clipOnSubtitle
                  : context.l10n.clipOffSubtitle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textDim,
              ),
            ),
          ),
          // 梦话是**说话内容**，隐私含义和鼾声不同——独立开关、默认关闭。
          // 只有主开关打开时才显示（主开关关掉时没有任何音频落盘）。
          if (enabled)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: viewModel.recordVocalClips,
              onChanged: (v) => viewModel.setRecordVocalClips(v),
              title: Text(
                context.l10n.clipVocalTitle,
                style: theme.textTheme.bodyMedium,
              ),
              subtitle: Text(
                context.l10n.clipVocalSubtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textDim,
                ),
              ),
            ),
          // 诊断片段只保留一小段，用来确认「这段到底是不是鼾声」。
          // 默认关闭：会给环境噪音也留下音频，存储成本需要用户主动接受。
          if (enabled)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: viewModel.recordDiagnosticClips,
              onChanged: (v) => viewModel.setRecordDiagnosticClips(v),
              title: Text(
                context.l10n.clipDiagnosticTitle,
                style: theme.textTheme.bodyMedium,
              ),
              subtitle: Text(
                context.l10n.clipDiagnosticSubtitle,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textDim,
                ),
              ),
            ),
          if (enabled && viewModel.recordDiagnosticClips) ...[
            const SizedBox(height: 8),
            _DiagnosticLimitRow(
              label: context.l10n.clipDiagnosticMaxLength,
              value: viewModel.diagnosticClipSeconds ?? 0,
              options: const [0, 60, 300, 1200, 3600],
              labelBuilder: (v) => v == 0
                  ? context.l10n.clipDiagnosticUnlimited
                  : context.l10n.clipDiagnosticMinutes(v ~/ 60),
              onChanged: (v) =>
                  viewModel.setDiagnosticClipSeconds(v == 0 ? null : v),
            ),
            _DiagnosticLimitRow(
              label: context.l10n.clipDiagnosticNightCap,
              value: viewModel.diagnosticClipNightCapMb ?? 0,
              options: const [0, 100, 200, 500, 1024, 2048],
              labelBuilder: (v) => v == 0
                  ? context.l10n.clipDiagnosticUnlimited
                  : '$v MB',
              onChanged: (v) =>
                  viewModel.setDiagnosticClipNightCapMb(v == 0 ? null : v),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                context.l10n.clipDiagnosticUnlimitedNote,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textDim,
                  height: 1.5,
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            enabled ? context.l10n.clipOnBody : context.l10n.clipOffBody,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textDim,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// 诊断片段的一行「标签 + 下拉选项」。
class _DiagnosticLimitRow extends StatelessWidget {
  const _DiagnosticLimitRow({
    required this.label,
    required this.value,
    required this.options,
    required this.labelBuilder,
    required this.onChanged,
  });

  final String label;
  final int value;
  final List<int> options;
  final String Function(int) labelBuilder;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(label, style: theme.textTheme.bodySmall),
        ),
        DropdownButton<int>(
          value: value,
          items: [
            for (final option in options)
              DropdownMenuItem<int>(
                value: option,
                child: Text(labelBuilder(option)),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }
}

/// 关于页的「高级」折叠：安静段跳过（能量门控）。
///
/// 默认收起，避免一屏都是技术选项；展开后的文案仍然是警告式的
/// （理由见 [_VadControls]）。
class _AdvancedCard extends StatefulWidget {
  const _AdvancedCard({required this.viewModel});

  final RecordingViewModel viewModel;

  @override
  State<_AdvancedCard> createState() => _AdvancedCardState();
}

class _AdvancedCardState extends State<_AdvancedCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: const Icon(Icons.tune, color: AppColors.accent),
            title: Text(context.l10n.aboutAdvancedTitle),
            subtitle: Text(
              context.l10n.aboutAdvancedSubtitle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textDim,
              ),
            ),
            trailing: Icon(_open ? Icons.expand_less : Icons.expand_more),
            onTap: () => setState(() => _open = !_open),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.vadCardTitle,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.l10n.vadCardSubtitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textDim,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _VadControls(viewModel: widget.viewModel),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 安静段跳过（能量门控）开关。
///
/// ## 为什么这个开关的文案是警告式的
///
/// 因为它的下限是**硬编码**的：阈值再怎么自适应，也不会低于 `vadRms / 4`。
/// 而真实录音里，手机放得远、隔着被子时，鼾声的峰值 RMS 可以低到 0.0016
/// ——就在那条线之下。打开它，那些夜晚会**整晚被跳过，一个事件都不产生**，
/// 而界面上不会报错，报告只会是空的。
///
/// 所以文案不是"省电小技巧"，是"开之前先看一眼电平条"。
class _VadControls extends StatefulWidget {
  const _VadControls({required this.viewModel});

  final RecordingViewModel viewModel;

  @override
  State<_VadControls> createState() => _VadControlsState();
}

class _VadControlsState extends State<_VadControls> {
  /// 拖动滑块时的临时值。
  ///
  /// ⚠️ 不能每一帧都调 `setVadThresholdDb`：那会**每帧写一次数据库**，
  /// 引擎也会被反复重调。松手（`onChangeEnd`）才落定——和波形的播放头
  /// 一个道理。
  double? _dragDb;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vm = widget.viewModel;
    final enabled = vm.vadEnabled;
    final shownDb = _dragDb ?? vm.vadThresholdDb.toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: enabled,
            onChanged: (v) => vm.setVadEnabled(v),
            title: Text(
              enabled ? context.l10n.vadOn : context.l10n.vadOff,
              style: theme.textTheme.bodyMedium,
            ),
            subtitle: Text(
              enabled ? context.l10n.vadOnSubtitle : context.l10n.vadOffSubtitle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textDim,
              ),
            ),
          ),
          if (enabled) ...[
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.vadThresholdLabel,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(
                  context.l10n.vadThresholdValue(shownDb.round()),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            Slider(
              value: shownDb.clamp(
                kVadThresholdDbMin.toDouble(),
                kVadThresholdDbMax.toDouble(),
              ),
              min: kVadThresholdDbMin.toDouble(),
              max: kVadThresholdDbMax.toDouble(),
              divisions: kVadThresholdDbMax - kVadThresholdDbMin,
              label: '${shownDb.round()}',
              onChanged: (v) => setState(() => _dragDb = v.roundToDouble()),
              onChangeEnd: (v) {
                setState(() => _dragDb = null);
                vm.setVadThresholdDb(v.round());
              },
            ),
            Text(
              context.l10n.vadThresholdHint,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textDim,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
          Text(
            enabled ? context.l10n.vadOnBody : context.l10n.vadOffBody,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textDim,
              height: 1.6,
            ),
          ),
      ],
    );
  }
}
class _LanguageCard extends StatelessWidget {
  const _LanguageCard({required this.controller});

  final LocaleController controller;

  @override
  Widget build(BuildContext context) {
    // 「跟随系统」在控制器里存的是 null，下拉框需要一个非空值当哨兵。
    const system = 'system';
    final current = controller.locale?.languageCode ?? system;

    return SectionCard(
      title: context.l10n.languageTitle,
      subtitle: context.l10n.languageSubtitle,
      // 单行下拉，而不是每种语言各占一行：语言是偶尔改一次的设置，
      // 四行单选会把关于页首屏吃掉一大块。样式和诊断片段的下拉一致。
      child: Align(
        alignment: Alignment.centerRight,
        child: DropdownButton<String>(
          value: current,
          items: [
            DropdownMenuItem(
              value: system,
              child: Text(context.l10n.languageSystem),
            ),
            DropdownMenuItem(
              value: 'zh',
              child: Text(context.l10n.languageChinese),
            ),
            DropdownMenuItem(
              value: 'en',
              child: Text(context.l10n.languageEnglish),
            ),
            DropdownMenuItem(
              value: 'ru',
              child: Text(context.l10n.languageRussian),
            ),
            DropdownMenuItem(
              value: 'es',
              child: Text(context.l10n.languageSpanish),
            ),
            DropdownMenuItem(
              value: 'pt',
              child: Text(context.l10n.languagePortuguese),
            ),
            DropdownMenuItem(
              value: 'fr',
              child: Text(context.l10n.languageFrench),
            ),
            DropdownMenuItem(
              value: 'de',
              child: Text(context.l10n.languageGerman),
            ),
            DropdownMenuItem(
              value: 'ja',
              child: Text(context.l10n.languageJapanese),
            ),
            DropdownMenuItem(
              value: 'ko',
              child: Text(context.l10n.languageKorean),
            ),
            DropdownMenuItem(
              value: 'it',
              child: Text(context.l10n.languageItalian),
            ),
            DropdownMenuItem(
              value: 'vi',
              child: Text(context.l10n.languageVietnamese),
            ),
          ],
          onChanged: (v) => controller.setLocale(
            v == null || v == system ? null : Locale(v),
          ),
        ),
      ),
    );
  }
}
