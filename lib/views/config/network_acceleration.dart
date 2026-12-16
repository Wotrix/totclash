import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:tot_clash/common/common.dart';
import 'package:tot_clash/core/service_probe.dart';
import 'package:tot_clash/enum/enum.dart';
import 'package:tot_clash/models/models.dart';
import 'package:tot_clash/providers/providers.dart';
import 'package:tot_clash/state.dart';
import 'package:tot_clash/ui/icons/icons.dart';
import 'package:tot_clash/ui/ui.dart';
import 'package:tot_clash/views/config/mitm.dart';
import 'package:tot_clash/views/proxies/proxies.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'acceleration_settings.dart';
import 'merge.dart';

const _wideBreakpoint = 920.0;
const _panelWidth = 330.0;
const _probeTimeout = 5000;
const _childIndent = 62.0;

const _servicesTab = 0;
const _logsTab = 1;
const _trafficTab = 2;
const _checkTab = 3;

typedef _AccelerationPrefsData = ({
  bool enableScript,
  bool autoStart,
  Set<String>? selected,
  bool? settingsOpen,
});

/// Persists the checked services and the settings pane state without touching
/// the global proxy configuration.
class _AccelerationPrefs {
  const _AccelerationPrefs();

  Future<File> get _file async => File(
    '${await appPath.homeDirPath}${Platform.pathSeparator}acceleration_prefs.json',
  );

  Future<_AccelerationPrefsData> read() async {
    try {
      final map = json.decode(await (await _file).readAsString()) as Map;
      final rawSelected = map['selected'];
      return (
        enableScript: map['enableScript'] as bool? ?? true,
        autoStart: map['autoStart'] as bool? ?? false,
        selected: rawSelected is List
            ? rawSelected.whereType<String>().toSet()
            : null,
        settingsOpen: map['settingsOpen'] as bool?,
      );
    } catch (_) {
      return (
        enableScript: true,
        autoStart: false,
        selected: null,
        settingsOpen: null,
      );
    }
  }

  Future<void> write(_AccelerationPrefsData data) async {
    try {
      await (await _file).writeAsStringAtomically(
        json.encode({
          'enableScript': data.enableScript,
          'autoStart': data.autoStart,
          'selected': data.selected?.toList() ?? const [],
          if (data.settingsOpen != null) 'settingsOpen': data.settingsOpen,
        }),
      );
    } catch (_) {
      // Preferences are a convenience; acceleration must still work without.
    }
  }
}

class _AccelerationLog {
  const _AccelerationLog(this.time, this.message);

  final DateTime time;
  final String message;

  String get stamp =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
}

/// Takes the selected services through the proxy group, writes the rules into
/// the global merge file, and keeps a log and a live traffic readout.
class NetworkAccelerationView extends ConsumerStatefulWidget {
  const NetworkAccelerationView({super.key});

  @override
  ConsumerState<NetworkAccelerationView> createState() =>
      _NetworkAccelerationViewState();
}

class _NetworkAccelerationViewState
    extends ConsumerState<NetworkAccelerationView> {
  static const _prefs = _AccelerationPrefs();

  final _enabled = <String>{};
  final _expanded = <String>{};
  final _expandedServices = <String>{};
  final _delays = <String, int>{};
  final _probing = <String>{};
  final _logs = <_AccelerationLog>[];

  var _target = defaultAccelerationTarget;
  var _mode = AccelerationMode.hosts;
  var _tab = _servicesTab;
  var _loading = true;
  var _applying = false;
  var _enableScript = true;
  var _autoStart = false;

  /// The rules may still be in merge.yaml while the core has been stopped
  /// elsewhere. Acceleration is only really on when the core is connected.
  var _coreConnected = false;
  DateTime? _appliedAt;
  Timer? _ticker;
  OverlayEntry? _startingOverlay;
  OverlayEntry? _toastOverlay;

  /// What `merge.yaml` holds right now: the rows, the group and the mode that
  /// were last written. The list is dirty when it no longer matches.
  ({Set<String> ids, String target, AccelerationMode mode})? _applied;

  /// Null until the page is wide enough to show the panel by itself.
  bool? _settingsOpen;

  /// The width the body last laid out at, so the bar's button can flip the
  /// panel the way the body shows it.
  var _wide = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _startingOverlay?.remove();
    _toastOverlay?.remove();
    super.dispose();
  }

  List<AccelerationPreset> get _presets => accelerationPlatformPresets;

  List<AccelerationService> get _services => [
    for (final preset in _presets) ...preset.services,
  ];

  bool get _running => _appliedAt != null && !_dirty && _coreConnected;

  bool get _dirty {
    final applied = _applied;
    if (applied == null) return _enabled.isNotEmpty;
    final sameIds =
        applied.ids.length == _enabled.length &&
        applied.ids.containsAll(_enabled);
    return !sameIds ||
        applied.target != _normalizedTarget ||
        applied.mode != _mode;
  }

  Duration get _elapsed => _appliedAt == null
      ? Duration.zero
      : DateTime.now().difference(_appliedAt!);

  Future<void> _load() async {
    try {
      final state = await readAccelerationState();
      final prefs = await _prefs.read();
      if (!mounted) return;
      setState(() {
        // What is checked survives a restart, even if it was never applied.
        // The applied snapshot still comes from merge.yaml so 待应用 stays
        // accurate for changes that have not been written yet.
        _enabled
          ..clear()
          ..addAll(prefs.selected ?? state.enabledIds);
        _target = resolveAccelerationTarget(
          state.target,
          ref.read(groupsProvider).map((group) => group.name),
        );
        _mode = state.mode;
        _appliedAt = state.appliedAt;
        _applied = (
          ids: {...state.enabledIds},
          target: state.target,
          mode: state.mode,
        );
        _enableScript = prefs.enableScript;
        _autoStart = prefs.autoStart;
        _settingsOpen = prefs.settingsOpen;
        _expanded
          ..clear()
          ..addAll(
            accelerationPresets
                .where(
                  (preset) => preset.services.any(
                    (service) => _enabled.contains(service.id),
                  ),
                )
                .map((preset) => preset.id),
          );
        _log(
          state.enabledIds.isEmpty
              ? '已读取加速配置，当前没有启用的服务'
              : '已读取加速配置：${state.enabledIds.length} 项服务，目标组 ${state.target}',
        );
      });
      _syncTicker();
      if (_autoStart && state.enabledIds.isNotEmpty && !mounted) return;
      if (_autoStart && state.enabledIds.isNotEmpty) {
        await _apply(autoStarted: true);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _log(String message) {
    if (!mounted) return;
    setState(() {
      _logs.insert(0, _AccelerationLog(DateTime.now(), message));
      if (_logs.length > 200) _logs.removeLast();
    });
  }

  void _syncTicker() {
    if (_appliedAt == null) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  String get _normalizedTarget =>
      _target.trim().isEmpty ? defaultAccelerationTarget : _target.trim();
  void _persistPrefs() {
    unawaited(
      _prefs.write((
        enableScript: _enableScript,
        autoStart: _autoStart,
        selected: {..._enabled},
        settingsOpen: _settingsOpen,
      )),
    );
  }

  void _setSettingsOpen(bool value) {
    setState(() => _settingsOpen = value);
    _persistPrefs();
  }

  int get _ruleCount => accelerationRules(
    _enabled,
    target: _normalizedTarget,
    mode: _mode,
  ).length;

  void _toggleService(String id, {required bool value}) {
    setState(() {
      if (value) {
        _enabled.add(id);
      } else {
        _enabled.remove(id);
      }
    });
    _persistPrefs();
  }

  void _togglePreset(AccelerationPreset preset, {required bool value}) {
    setState(() {
      final ids = preset.services.map((service) => service.id);
      if (value) {
        _enabled.addAll(ids);
      } else {
        _enabled.removeAll(ids);
      }
    });
    _persistPrefs();
  }

  void _toggleExpanded(String id) {
    setState(() {
      if (!_expanded.remove(id)) {
        _expanded.add(id);
      }
    });
  }

  void _toggleServiceExpanded(String id) {
    setState(() {
      if (!_expandedServices.remove(id)) {
        _expandedServices.add(id);
      }
    });
  }

  void _selectAll(bool value) {
    setState(() {
      final ids = _services.map((service) => service.id);
      if (value) {
        _enabled.addAll(ids);
      } else {
        _enabled.removeAll(ids);
      }
    });
    _persistPrefs();
  }

  /// The modal card shown while the profile is being reapplied.
  void _showStarting() {
    _hideStarting();
    final overlay = Overlay.of(context);
    final colorScheme = context.colorScheme;
    _startingOverlay = OverlayEntry(
      builder: (_) => _StartingCard(colorScheme: colorScheme),
    );
    overlay.insert(_startingOverlay!);
  }

  void _hideStarting() {
    _startingOverlay?.remove();
    _startingOverlay = null;
  }

  /// A small toast pinned near the bottom, not a banner in the middle.
  void _showToast(String text) {
    _toastOverlay?.remove();
    final overlay = Overlay.of(context);
    final colorScheme = context.colorScheme;
    _toastOverlay = OverlayEntry(
      builder: (_) => Positioned(
        left: 0,
        right: 0,
        bottom: 46 + context.bottomInset,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: ShapeDecoration(
              color: colorScheme.inverseSurface,
              shape: AppShape.all(18),
            ),
            child: Text(
              text,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colorScheme.onInverseSurface),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_toastOverlay!);
    Timer(const Duration(seconds: 2), () {
      _toastOverlay?.remove();
      _toastOverlay = null;
    });
  }

  Future<void> _apply({bool autoStarted = false}) async {
    if (_applying) return;
    if (_enabled.isEmpty) {
      _showToast(context.appLocalizations.accelerationEmptySelection);
      return;
    }
    final appLocalizations = context.appLocalizations;
    final target = resolveAccelerationTarget(
      _normalizedTarget,
      ref.read(groupsProvider).map((group) => group.name),
    );
    final count = accelerationRules(
      _enabled,
      target: target,
      mode: _mode,
    ).length;
    setState(() => _applying = true);
    _showStarting();
    final startedAt = DateTime.now();
    bool? applied;
    try {
      applied = await globalState
          .safeRun(() async {
            await saveAccelerationRules(_enabled, target: target, mode: _mode);
            ref
                .read(setupActionProvider.notifier)
                .applyProfileDebounce(silence: true);
            return true;
          }, title: appLocalizations.save)
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      // A brief flash is enough; a long forced wait makes the button feel slow.
      final shown = DateTime.now().difference(startedAt).inMilliseconds;
      if (shown < 200) {
        await Future<void>.delayed(Duration(milliseconds: 200 - shown));
      }
    } catch (_) {
      applied = null;
    } finally {
      // Always tear down the overlay and the busy state, including when the
      // core reload throws or hangs. Otherwise the card stays on screen and
      // the button is stuck on 正在启动加速… .
      _hideStarting();
      if (mounted) {
        setState(() => _applying = false);
        if (applied == true) {
          _target = target;
          _applied = (ids: {..._enabled}, target: target, mode: _mode);
          _appliedAt = DateTime.now();
        }
        _syncTicker();
        _persistPrefs();
        if (applied == true) {
          _log(
            '${autoStarted ? '自动' : ''}加速已启动：$count 条规则 → $target（${_mode.name}）',
          );
          _showToast(appLocalizations.accelerationApplied);
        } else {
          _log('加速应用失败或超时');
        }
      }
    }
  }

  /// 一键加速 now applies exactly what is checked, without selecting extra rows.
  void _boost() => _apply();

  Future<void> _clearRules() async {
    if (_applying) return;
    final appLocalizations = context.appLocalizations;
    setState(() => _applying = true);
    bool? applied;
    try {
      applied = await globalState
          .safeRun(() async {
            await saveAccelerationRules(
              const <String>[],
              target: _normalizedTarget,
              mode: _mode,
            );
            ref
                .read(setupActionProvider.notifier)
                .applyProfileDebounce(silence: true);
            return true;
          }, title: appLocalizations.save)
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
    } catch (_) {
      applied = null;
    } finally {
      if (mounted) {
        // Stopping only clears the rules; keep the checked services so the
        // same selection is there on the next launch and the next boost.
        setState(() {
          _applying = false;
          _applied = (
            ids: const <String>{},
            target: _normalizedTarget,
            mode: _mode,
          );
          _appliedAt = null;
        });
        _syncTicker();
        _persistPrefs();
        _log(applied == true ? '加速已停止，规则已清空' : '规则已清空，但内核重载失败或超时');
        _showToast(appLocalizations.accelerationStop);
      }
    }
  }

  Future<void> _openFolder(Future<String> Function() resolve) async {
    try {
      final path = await resolve();
      await dialogs.openUrl(Uri.file(path).toString());
    } catch (_) {
      if (mounted) {
        _showToast(context.appLocalizations.accelerationOpenLogFolder);
      }
    }
  }

  Future<void> _openNested(WidgetBuilder builder) async {
    await showNestedExtend<dynamic>(
      context,
      props: const ExtendProps(forceFull: true),
      builder: builder,
    );
    if (mounted) await _load();
  }

  /// The node the target group has selected, which the checks run through.
  String _selectedNode() {
    final groups = ref.read(groupsProvider);
    final group =
        groups.firstWhereOrNull((group) => group.name == _normalizedTarget) ??
        groups.firstWhereOrNull((group) => group.realNow.isNotEmpty);
    return group?.realNow ?? '';
  }

  /// Measures [services] through the node the target group has selected.
  Future<void> _probe(Iterable<AccelerationService> services) async {
    final pending = services
        .where((service) => !_probing.contains(service.id))
        .toList();
    if (pending.isEmpty) return;
    final appLocalizations = context.appLocalizations;
    final node = _selectedNode();
    if (node.isEmpty) {
      _showToast(appLocalizations.accelerationNeedCore);
      return;
    }
    final core = ref.read(coreHandlerProvider);
    setState(() {
      for (final service in pending) {
        _probing.add(service.id);
        _delays.remove(service.id);
      }
    });
    await Future.wait([
      for (final service in pending)
        () async {
          var value = -1;
          try {
            final delay = await core.api.testDelay(
              node,
              url: service.probeAddress,
              timeout: _probeTimeout,
            );
            value = delay.value;
          } catch (_) {
            value = -1;
          }
          if (!mounted) return;
          setState(() {
            _probing.remove(service.id);
            _delays[service.id] = value;
          });
        }(),
    ]);
    _log('连通性测试完成：${pending.length} 项服务');
  }

  @override
  Widget build(BuildContext context) {
    final coreStatus = ref.watch(coreStatusProvider);
    _coreConnected = coreStatus == CoreStatus.connected;
    final appLocalizations = context.appLocalizations;
    return Scaffold(
      title: appLocalizations.networkAcceleration,
      isLoading: _loading,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.settings,
          tooltip: appLocalizations.accelerationSettings,
          isSelected: _settingsOpen ?? _wide,
          onPressed: () => _setSettingsOpen(!(_settingsOpen ?? _wide)),
        ),
      ],
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        tooltip: appLocalizations.save,
        isLoading: _applying,
        onPressed: _applying ? null : _boost,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _wideBreakpoint;
          _wide = wide;
          final open = _settingsOpen ?? wide;
          final padding = EdgeInsets.symmetric(horizontal: wide ? 24 : 16)
              .copyWith(
                top: context.sectionsTopPadding,
                bottom: 24 + context.bottomInset,
              );
          final hero = _HeroBanner(
            applying: _applying,
            running: _running,
            elapsed: _elapsed,
            settingsOpen: open,
            selection: _enabled.length,
            onBoost: _boost,
            onStop: _clearRules,
            onRefresh: _load,
            onSettings: () => _setSettingsOpen(!open),
          );
          final tabs = SegmentedControl<int>(
            segments: [
              (_servicesTab, appLocalizations.accelerationServices),
              (_logsTab, appLocalizations.accelerationLogs),
              (_trafficTab, appLocalizations.accelerationTraffic),
              (_checkTab, appLocalizations.accelerationCheck),
            ],
            value: _tab,
            onChanged: (value) => setState(() {
              _tab = value;
              _delays.clear();
            }),
          );
          final body = _tabSwitcher(tabs);
          final panel = AccelerationSettingsPanel(
            mode: _mode,
            target: _target,
            ruleCount: _ruleCount,
            dirty: _dirty,
            enableScript: _enableScript,
            autoStart: _autoStart,
            onModeChanged: _changeMode,
            onTargetChanged: _changeTarget,
            onEnableScriptChanged: (value) {
              setState(() => _enableScript = value);
              _persistPrefs();
            },
            onAutoStartChanged: (value) {
              setState(() => _autoStart = value);
              _persistPrefs();
            },
            onEditMerge: () => _openNested((_) => const MergeConfigView()),
            onResetMerge: _clearRules,
            onProxySettings: () => _openNested((_) => const ProxiesView()),
            onInstallCert: () => _openNested(
              (_) => MitmOptionsView(isAndroid: system.isAndroid),
            ),
            onRemoveCert: () => _openNested(
              (_) => MitmOptionsView(isAndroid: system.isAndroid),
            ),
            onCertInfo: () => _openNested(
              (_) => MitmOptionsView(isAndroid: system.isAndroid),
            ),
            onOpenCertFolder: () => _openFolder(() => appPath.homeDirPath),
            onOpenHostsFolder: () => _openFolder(() => appPath.homeDirPath),
            onOpenLogFolder: () => _openFolder(() => appPath.homeDirPath),
          );
          if (wide) {
            return ListView(
              padding: padding,
              children: [
                hero,
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 18,
                  children: [
                    Expanded(
                      child: Column(
                        children: [tabs, const SizedBox(height: 14), body],
                      ),
                    ),
                    if (open) SizedBox(width: _panelWidth, child: panel),
                  ],
                ),
              ],
            );
          }
          return ListView(
            padding: padding,
            children: [
              hero,
              const SizedBox(height: 16),
              tabs,
              const SizedBox(height: 14),
              if (open) ...[panel, const SizedBox(height: 14)],
              body,
            ],
          );
        },
      ),
    );
  }

  Widget _tabSwitcher(Widget tabs) {
    switch (_tab) {
      case _logsTab:
        return _LogsPanel(logs: _logs);
      case _trafficTab:
        return Consumer(
          builder: (context, ref, _) {
            final samples = ref.watch(trafficsProvider).list;
            final total = ref.watch(totalTrafficProvider);
            return _TrafficPanel(samples: samples, total: total);
          },
        );
      case _checkTab:
        return _NetworkCheckPanel(target: _normalizedTarget);
      default:
        return _ServiceCard(
          presets: _presets,
          enabled: _enabled,
          expanded: _expanded,
          expandedServices: _expandedServices,
          checking: false,
          canProbe: _running,
          delays: _delays,
          probing: _probing,
          onToggleService: _toggleService,
          onTogglePreset: _togglePreset,
          onExpand: _toggleExpanded,
          onExpandService: _toggleServiceExpanded,
          onSelectAll: _selectAll,
          onProbe: _probe,
        );
    }
  }

  void _changeMode(AccelerationMode mode) {
    if (mode == _mode) return;
    setState(() => _mode = mode);
  }

  void _changeTarget(String? value) {
    final target = value?.trim() ?? '';
    setState(() {
      _target = target.isEmpty ? defaultAccelerationTarget : target;
    });
  }
}

String formatElapsed(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}

/// The modal shown while the core reloads the newly written rules.
class _StartingCard extends StatelessWidget {
  const _StartingCard({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0x55000000),
      child: Center(
        child: Container(
          width: 300,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          decoration: ShapeDecoration(
            color: colorScheme.surface,
            shape: AppShape.all(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: ShapeDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  shape: AppShape.circle,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 68,
                      height: 68,
                      child: ActivityIndicator(color: colorScheme.primary),
                    ),
                    GlyphIcon(
                      AppGlyphs.clock,
                      size: 26,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                context.appLocalizations.accelerationStarting,
                textAlign: TextAlign.center,
                style: AppTextStyle.title3
                    .of(context, emphasized: true)
                    .copyWith(color: colorScheme.onSurface),
              ),
              const SizedBox(height: 8),
              Text(
                context.appLocalizations.accelerationStartingHint,
                textAlign: TextAlign.center,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    required this.applying,
    required this.running,
    required this.elapsed,
    required this.settingsOpen,
    required this.selection,
    required this.onBoost,
    required this.onStop,
    required this.onRefresh,
    required this.onSettings,
  });

  final bool applying;
  final bool running;
  final Duration elapsed;
  final bool settingsOpen;
  final int selection;
  final VoidCallback onBoost;
  final VoidCallback onStop;
  final VoidCallback onRefresh;
  final VoidCallback onSettings;

  static const _markSize = 72.0;
  static const _onBanner = Color(0xFFFFFFFF);

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final base = context.colorScheme.primary;
    final deep = Color.lerp(base, const Color(0xFF10131C), 0.55)!;
    final secondary = _onBanner.withValues(alpha: 0.78);
    final primary = FilledButton(
      key: const ValueKey('acceleration-primary-button'),
      onPressed: applying ? null : (running ? onStop : onBoost),
      style: ButtonStyle.from(
        backgroundColor: _onBanner,
        disabledBackgroundColor: _onBanner.withValues(alpha: 0.55),
        foregroundColor: base,
        disabledForegroundColor: base.withValues(alpha: 0.45),
        padding: const EdgeInsets.symmetric(horizontal: 20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (applying)
            const ActivityIndicator(size: 16)
          else
            GlyphIcon(
              running ? AppGlyphs.stop : AppGlyphs.bolt,
              size: 18,
              fill: 1,
            ),
          Text(
            applying
                ? appLocalizations.accelerationStarting
                : running
                ? appLocalizations.accelerationStop
                : appLocalizations.accelerationOneClick,
            maxLines: 1,
          ),
          if (running && !applying)
            Text(
              formatElapsed(elapsed),
              style: AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .toTabular
                  .copyWith(color: base.withValues(alpha: 0.6)),
            ),
        ],
      ),
    );
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        primary,
        if (!running)
          TonalChip(
            label: appLocalizations.accelerationSelected(
              selection,
              accelerationServices.length,
            ),
            color: _onBanner.withValues(alpha: 0.16),
            foregroundColor: _onBanner,
          ),
        TextButton.icon(
          onPressed: onRefresh,
          style: ButtonStyle.from(foregroundColor: _onBanner),
          icon: const GlyphIcon(AppGlyphs.refresh, size: 16),
          label: Text(appLocalizations.refresh),
        ),
        TextButton.icon(
          onPressed: onSettings,
          style: ButtonStyle.from(
            foregroundColor: _onBanner,
            backgroundColor: settingsOpen
                ? _onBanner.withValues(alpha: 0.16)
                : null,
          ),
          icon: const GlyphIcon(AppGlyphs.settings, size: 16),
          label: Text(appLocalizations.accelerationSettings),
        ),
      ],
    );
    final title = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appLocalizations.networkAcceleration,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.title1
              .of(context, emphasized: true)
              .copyWith(color: _onBanner),
        ),
        const SizedBox(height: 8),
        Text(
          appLocalizations.accelerationDesc,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: secondary, height: 1.4),
        ),
      ],
    );
    final mark = Container(
      width: _markSize,
      height: _markSize,
      decoration: ShapeDecoration(
        color: _onBanner.withValues(alpha: 0.16),
        shape: AppShape.all(22),
      ),
      child: const Center(
        child: GlyphIcon(AppGlyphs.bolt, size: 40, color: _onBanner, fill: 1),
      ),
    );
    return RepaintBoundary(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          shape: AppShape.all(22),
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [base, deep],
          ),
        ),
        child: Stack(
          children: [
            const Positioned(right: -30, top: -70, child: _Glow(size: 200)),
            const Positioned(left: 90, bottom: -110, child: _Glow(size: 220)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 640) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          spacing: 16,
                          children: [
                            mark,
                            Expanded(child: title),
                          ],
                        ),
                        const SizedBox(height: 16),
                        buttons,
                      ],
                    );
                  }
                  return Row(
                    spacing: 20,
                    children: [
                      mark,
                      Expanded(child: title),
                      buttons,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: AppShape.circle,
        color: const Color(0xFFFFFFFF).withValues(alpha: 0.06),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.presets,
    required this.enabled,
    required this.expanded,
    required this.expandedServices,
    required this.checking,
    required this.canProbe,
    required this.delays,
    required this.probing,
    required this.onToggleService,
    required this.onTogglePreset,
    required this.onExpand,
    required this.onExpandService,
    required this.onSelectAll,
    required this.onProbe,
  });

  final List<AccelerationPreset> presets;
  final Set<String> enabled;
  final Set<String> expanded;
  final Set<String> expandedServices;
  final bool checking;
  final bool canProbe;
  final Map<String, int> delays;
  final Set<String> probing;
  final void Function(String id, {required bool value}) onToggleService;
  final void Function(AccelerationPreset preset, {required bool value})
  onTogglePreset;
  final ValueChanged<String> onExpand;
  final ValueChanged<String> onExpandService;
  final ValueChanged<bool> onSelectAll;
  final ValueChanged<Iterable<AccelerationService>> onProbe;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final services = [for (final preset in presets) ...preset.services];
    final selected = services
        .where((service) => enabled.contains(service.id))
        .length;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ServiceCardHeader(
            checking: checking,
            selected: selected,
            total: services.length,
            probing: probing.isNotEmpty,
            canProbe: canProbe,
            onSelectAll: onSelectAll,
            onProbeAll: () => onProbe(services),
          ),
          for (final preset in presets) ...[
            const Divider(height: 1, thickness: 1),
            _PresetRow(
              preset: preset,
              enabled: enabled,
              expanded: expanded.contains(preset.id),
              checking: checking,
              canProbe: canProbe,
              probing: preset.services.any(
                (service) => probing.contains(service.id),
              ),
              onToggle: (value) => onTogglePreset(preset, value: value),
              onExpand: () => onExpand(preset.id),
              onProbe: canProbe ? () => onProbe(preset.services) : null,
            ),
            AnimatedSize(
              duration: context.motionDuration(
                const Duration(milliseconds: 200),
              ),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: expanded.contains(preset.id)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final service in preset.services)
                          checking
                              ? _CheckServiceTile(
                                  service: service,
                                  expanded: expandedServices.contains(
                                    service.id,
                                  ),
                                  delay: delays[service.id],
                                  probing: probing.contains(service.id),
                                  onExpand: () => onExpandService(service.id),
                                  onProbe: () => onProbe([service]),
                                )
                              : _ServiceTile(
                                  service: service,
                                  enabled: enabled.contains(service.id),
                                  delay: delays[service.id],
                                  probing: probing.contains(service.id),
                                  canProbe: canProbe,
                                  onToggle: (value) =>
                                      onToggleService(service.id, value: value),
                                  onProbe: () => onProbe([service]),
                                ),
                        const SizedBox(height: 6),
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
          if (!checking && selected == 0) ...[
            const Divider(height: 1, thickness: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Text(
                context.appLocalizations.accelerationEmpty,
                style: AppTextStyle.footnote
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ServiceCardHeader extends StatelessWidget {
  const _ServiceCardHeader({
    required this.checking,
    required this.selected,
    required this.total,
    required this.probing,
    required this.canProbe,
    required this.onSelectAll,
    required this.onProbeAll,
  });

  final bool checking;
  final int selected;
  final int total;
  final bool probing;
  final bool canProbe;
  final ValueChanged<bool> onSelectAll;
  final VoidCallback onProbeAll;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final value = selected == 0 ? false : (selected == total ? true : null);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 12, 6),
      child: Row(
        children: [
          if (checking)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 10, 0),
              child: GlyphIcon(
                AppGlyphs.radar,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            Checkbox(
              value: value,
              onChanged: (value) => onSelectAll(value ?? false),
            ),
          Expanded(
            child: Text(
              checking
                  ? appLocalizations.accelerationCheck
                  : appLocalizations.selectAll,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.subheadline.of(context, emphasized: true),
            ),
          ),
          if (checking)
            TextButton.icon(
              onPressed: probing || !canProbe ? null : onProbeAll,
              style: ButtonStyle.from(
                foregroundColor: colorScheme.primary,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: probing
                  ? const ActivityIndicator(size: 14)
                  : const GlyphIcon(AppGlyphs.radar, size: 16),
              label: Text(appLocalizations.accelerationTestAll),
            )
          else
            Text(
              appLocalizations.accelerationSelected(selected, total),
              maxLines: 1,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

class _PresetRow extends StatelessWidget {
  const _PresetRow({
    required this.preset,
    required this.enabled,
    required this.expanded,
    required this.checking,
    required this.canProbe,
    required this.probing,
    required this.onToggle,
    required this.onExpand,
    required this.onProbe,
  });

  final AccelerationPreset preset;
  final Set<String> enabled;
  final bool expanded;
  final bool checking;
  final bool canProbe;
  final bool probing;
  final ValueChanged<bool> onToggle;
  final VoidCallback onExpand;
  final VoidCallback? onProbe;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final chosen = enabledServicesOf(preset, enabled).length;
    final value = chosen == 0
        ? false
        : (chosen == preset.services.length ? true : null);
    return PressSurface(
      fill: const Color(0x00000000),
      shape: AppShape.all(0),
      onPressed: onExpand,
      childFills: true,
      child: Row(
        children: [
          if (checking)
            const SizedBox(width: 48)
          else
            Checkbox(
              value: value,
              onChanged: (toggleValue) => onToggle(toggleValue ?? false),
            ),
          BrandIcon(
            brand: preset.brand,
            color: preset.color,
            size: 32,
            semanticLabel: preset.label,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preset.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.callout.of(
                    context,
                    emphasized: chosen > 0,
                  ),
                ),
                Text(
                  preset.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (onProbe != null && canProbe)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: OutlinedButton.icon(
                onPressed: probing ? null : onProbe,
                style: ButtonStyle.from(
                  foregroundColor: colorScheme.onSurface,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: probing
                    ? const ActivityIndicator(size: 14)
                    : const GlyphIcon(AppGlyphs.radar, size: 15),
                label: Text(appLocalizations.accelerationConnectivity),
              ),
            ),
          const SizedBox(width: 4),
          AnimatedRotation(
            turns: expanded ? 0.5 : 0,
            duration: context.motionDuration(const Duration(milliseconds: 200)),
            child: GlyphIcon(
              AppGlyphs.chevronDown,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 14),
        ],
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.service,
    required this.enabled,
    required this.delay,
    required this.probing,
    required this.canProbe,
    required this.onToggle,
    required this.onProbe,
  });

  final AccelerationService service;
  final bool enabled;
  final int? delay;
  final bool probing;
  final bool canProbe;
  final ValueChanged<bool> onToggle;
  final VoidCallback onProbe;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final value = delay;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: _childIndent),
      child: Row(
        children: [
          Checkbox(
            value: enabled,
            onChanged: (value) => onToggle(value ?? false),
          ),
          Expanded(
            child: Row(
              spacing: 6,
              children: [
                Flexible(
                  child: Text(
                    service.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.callout.of(
                      context,
                      emphasized: enabled,
                    ),
                  ),
                ),
                if (service.beta)
                  TonalChip(
                    label: 'Beta',
                    color: colorScheme.primary.withValues(alpha: 0.14),
                    foregroundColor: colorScheme.primary,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                service.domains.join('  ·  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          if (value != null && !probing) ...[
            const SizedBox(width: 8),
            Text(
              value < 0 ? appLocalizations.timeout : '$value ms',
              maxLines: 1,
              style: AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .toTabular
                  .copyWith(
                    color:
                        colorScheme.delayColor(value) ??
                        colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          if (canProbe)
            _ProbeButton(
              probing: probing,
              tooltip: appLocalizations.accelerationConnectivity,
              onPressed: onProbe,
            )
          else
            const SizedBox(width: 38),
        ],
      ),
    );
  }
}

class _CheckServiceTile extends StatelessWidget {
  const _CheckServiceTile({
    required this.service,
    required this.expanded,
    required this.delay,
    required this.probing,
    required this.onExpand,
    required this.onProbe,
  });

  final AccelerationService service;
  final bool expanded;
  final int? delay;
  final bool probing;
  final VoidCallback onExpand;
  final VoidCallback onProbe;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 22,
                child: service.expandable
                    ? AnimatedRotation(
                        turns: expanded ? 0.25 : 0,
                        duration: context.motionDuration(
                          const Duration(milliseconds: 160),
                        ),
                        child: IconButton(
                          onPressed: onExpand,
                          padding: EdgeInsets.zero,
                          iconSize: 14,
                          style: ButtonStyle.from(
                            minimumSize: const Size.square(22),
                            fixedSize: const Size.square(22),
                            tapTargetSize: TapTargetSize.shrinkWrap,
                            foregroundColor: colorScheme.onSurfaceVariant,
                          ),
                          icon: const GlyphIcon(
                            AppGlyphs.chevronForward,
                            size: 14,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Row(
                  spacing: 6,
                  children: [
                    Flexible(
                      child: Text(
                        service.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.callout.of(context),
                      ),
                    ),
                    if (service.beta)
                      TonalChip(
                        label: 'Beta',
                        color: colorScheme.primary.withValues(alpha: 0.14),
                        foregroundColor: colorScheme.primary,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _DelayText(delay: delay, probing: probing),
              IconButton(
                onPressed: probing ? null : onProbe,
                tooltip: appLocalizations.accelerationConnectivity,
                padding: EdgeInsets.zero,
                iconSize: 16,
                style: ButtonStyle.from(
                  minimumSize: const Size.square(30),
                  fixedSize: const Size.square(30),
                  tapTargetSize: TapTargetSize.shrinkWrap,
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
                icon: const GlyphIcon(AppGlyphs.info, size: 16),
              ),
            ],
          ),
          AnimatedSize(
            duration: context.motionDuration(const Duration(milliseconds: 160)),
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 28,
                      bottom: 4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final domain in service.subdomains)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 1),
                            child: Text(
                              domain,
                              style: AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _ProbeButton extends StatelessWidget {
  const _ProbeButton({
    required this.probing,
    required this.tooltip,
    required this.onPressed,
  });

  final bool probing;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 2, end: 6),
      child: IconButton(
        onPressed: probing ? null : onPressed,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        iconSize: 16,
        style: ButtonStyle.from(
          minimumSize: const Size.square(30),
          fixedSize: const Size.square(30),
          tapTargetSize: TapTargetSize.shrinkWrap,
          foregroundColor: context.colorScheme.onSurfaceVariant,
        ),
        icon: probing
            ? const ActivityIndicator(size: 14)
            : const GlyphIcon(AppGlyphs.radar, size: 16),
      ),
    );
  }
}

class _DelayText extends StatelessWidget {
  const _DelayText({required this.delay, required this.probing});

  final int? delay;
  final bool probing;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    if (probing) {
      return const ActivityIndicator(size: 14);
    }
    final value = delay;
    final color = value == null
        ? colorScheme.onSurfaceVariant
        : (colorScheme.delayColor(value) ?? colorScheme.onSurfaceVariant);
    final label = value == null
        ? '—'
        : (value < 0 ? appLocalizations.timeout : '$value ms');
    return Text(
      label,
      maxLines: 1,
      textAlign: TextAlign.end,
      style: AppTextStyle.caption1
          .of(context, emphasized: value != null)
          .toTabular
          .copyWith(color: color),
    );
  }
}

/// General network diagnostics: DNS, DoH, HTTP connectivity, the node's
/// outbound IP and the local address. Service-by-service latency lives in the
/// 加速服务 tab once acceleration is on.
class _NetworkCheckPanel extends ConsumerStatefulWidget {
  const _NetworkCheckPanel({required this.target});

  final String target;

  @override
  ConsumerState<_NetworkCheckPanel> createState() => _NetworkCheckPanelState();
}

class _NetworkCheckPanelState extends ConsumerState<_NetworkCheckPanel> {
  final _results = <String, ({int? delay, String detail, bool running})>{};
  static const _timeout = Duration(seconds: 5);

  String get _node {
    final groups = ref.read(groupsProvider);
    final group =
        groups.firstWhereOrNull((group) => group.name == widget.target) ??
        groups.firstWhereOrNull((group) => group.realNow.isNotEmpty);
    return group?.realNow ?? '';
  }

  Future<void> _run(String id) async {
    if (_results[id]?.running == true) return;
    setState(() {
      _results[id] = (delay: null, detail: '', running: true);
    });
    final appLocalizations = context.appLocalizations;
    final stopwatch = Stopwatch()..start();
    int? delay;
    var detail = '';
    try {
      switch (id) {
        case 'dns':
          final addresses = await InternetAddress.lookup(
            'www.google.com',
          ).timeout(_timeout);
          detail = addresses.isEmpty ? '—' : addresses.first.address;
          break;
        case 'doh':
          final client = HttpClient();
          try {
            final request = await client.getUrl(
              Uri.parse(
                'https://cloudflare-dns.com/dns-query?name=example.com&type=A',
              ),
            );
            request.headers.set('accept', 'application/dns-json');
            final response = await request.close().timeout(_timeout);
            await response.drain<void>();
            detail = 'HTTP ${response.statusCode}';
          } finally {
            client.close();
          }
          break;
        case 'http':
          final node = _node;
          if (node.isEmpty) {
            detail = appLocalizations.accelerationNeedCore;
            break;
          }
          final result = await ref
              .read(coreHandlerProvider)
              .api
              .testDelay(
                node,
                url: 'https://www.google.com/generate_204',
                timeout: _timeout.inMilliseconds,
              );
          delay = result.value;
          detail = delay < 0 ? appLocalizations.timeout : '$delay ms';
          break;
        case 'outbound':
          final node = _node;
          if (node.isEmpty) {
            detail = appLocalizations.accelerationNeedCore;
            break;
          }
          final result = await lookupOutboundIp(
            ref.read(coreHandlerProvider),
            node,
            timeout: _timeout,
          );
          final info = parseOutboundIp(result);
          detail = info?.ip ?? result.error ?? '—';
          delay = result.delay;
          break;
        case 'local':
          detail = await getLocalIpAddress() ?? '—';
          break;
      }
    } catch (_) {
      detail = '—';
    }
    stopwatch.stop();
    if (!mounted) return;
    setState(() {
      _results[id] = (
        delay: delay ?? stopwatch.elapsedMilliseconds,
        detail: detail,
        running: false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final checks = [
      (
        id: 'dns',
        label: appLocalizations.accelerationDns,
        subtitle: 'www.google.com',
        glyph: AppGlyphs.dns,
      ),
      (
        id: 'doh',
        label: appLocalizations.accelerationDoh,
        subtitle: 'cloudflare-dns.com',
        glyph: AppGlyphs.dns,
      ),
      (
        id: 'http',
        label: appLocalizations.accelerationHttp,
        subtitle: 'www.google.com/generate_204',
        glyph: AppGlyphs.radar,
      ),
      (
        id: 'outbound',
        label: appLocalizations.accelerationOutbound,
        subtitle: widget.target,
        glyph: AppGlyphs.proxies,
      ),
      (
        id: 'local',
        label: appLocalizations.accelerationLocalIp,
        subtitle: 'NetworkInterface',
        glyph: AppGlyphs.wifi,
      ),
    ];
    final busy = _results.values.any((result) => result.running);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                GlyphIcon(
                  AppGlyphs.radar,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appLocalizations.accelerationCheck,
                        style: AppTextStyle.subheadline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                      Text(
                        appLocalizations.accelerationNetworkCheckHint,
                        style: AppTextStyle.caption1
                            .of(context)
                            .copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () {
                          for (final check in checks) {
                            _run(check.id);
                          }
                        },
                  style: ButtonStyle.from(
                    foregroundColor: colorScheme.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: busy
                      ? const ActivityIndicator(size: 14)
                      : const GlyphIcon(AppGlyphs.radar, size: 16),
                  label: Text(appLocalizations.accelerationTestAll),
                ),
              ],
            ),
          ),
          for (final check in checks) ...[
            const Divider(height: 1, thickness: 1),
            PressSurface(
              fill: const Color(0x00000000),
              shape: AppShape.all(0),
              childFills: true,
              onPressed: () => _run(check.id),
              child: ListRow(
                leading: GlyphIcon(
                  check.glyph,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                title: Text(check.label),
                subtitle: Text(
                  check.subtitle,
                  style: AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
                trailing: _CheckResult(result: _results[check.id]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CheckResult extends StatelessWidget {
  const _CheckResult({required this.result});

  final ({int? delay, String detail, bool running})? result;

  @override
  Widget build(BuildContext context) {
    final value = result;
    if (value == null) {
      return const GlyphIcon(AppGlyphs.chevronForward, size: 16);
    }
    if (value.running) {
      return const ActivityIndicator(size: 14);
    }
    final color =
        context.colorScheme.delayColor(value.delay) ??
        context.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value.detail.isEmpty ? '—' : value.detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption1.of(context).copyWith(color: color),
        ),
        if (value.delay != null)
          Text(
            '${value.delay} ms',
            style: AppTextStyle.caption1
                .of(context)
                .toTabular
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

class _LogsPanel extends StatelessWidget {
  const _LogsPanel({required this.logs});

  final List<_AccelerationLog> logs;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 56),
              child: Center(
                child: Text(
                  context.appLocalizations.accelerationLogs,
                  style: AppTextStyle.callout
                      .of(context)
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
          for (final log in logs) ...[
            const Divider(height: 1, thickness: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                spacing: 12,
                children: [
                  Text(
                    log.stamp,
                    style: AppTextStyle.caption1
                        .of(context)
                        .toTabular
                        .copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  Expanded(
                    child: Text(
                      log.message,
                      style: AppTextStyle.callout.of(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TrafficPanel extends StatelessWidget {
  const _TrafficPanel({required this.samples, required this.total});

  final List<Traffic> samples;
  final Traffic total;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final latest = samples.isEmpty ? const Traffic() : samples.last;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: _TrafficStat(
                  label: '↓ ${context.appLocalizations.accelerationTraffic}',
                  value: '${latest.down.shortTraffic.show}/s',
                  color: colorScheme.primary,
                ),
              ),
              Expanded(
                child: _TrafficStat(
                  label: '↑ ${context.appLocalizations.accelerationTraffic}',
                  value: '${latest.up.shortTraffic.show}/s',
                  color: colorScheme.tertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: _TrafficStat(
                  label: '↓ total',
                  value: total.down.traffic.show,
                  color: colorScheme.primary.withValues(alpha: 0.6),
                ),
              ),
              Expanded(
                child: _TrafficStat(
                  label: '↑ total',
                  value: total.up.traffic.show,
                  color: colorScheme.tertiary.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 220,
            child: CustomPaint(
              painter: _TrafficChartPainter(
                samples: samples,
                downColor: colorScheme.primary,
                upColor: colorScheme.tertiary,
                gridColor: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrafficStat extends StatelessWidget {
  const _TrafficStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.08),
        shape: AppShape.all(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTextStyle.headline
                .of(context, emphasized: true)
                .toTabular
                .copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _TrafficChartPainter extends CustomPainter {
  const _TrafficChartPainter({
    required this.samples,
    required this.downColor,
    required this.upColor,
    required this.gridColor,
  });

  final List<Traffic> samples;
  final Color downColor;
  final Color upColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (samples.length < 2) return;
    final peak = samples
        .map((sample) => math.max(sample.up, sample.down))
        .reduce(math.max)
        .toDouble();
    final scale = peak <= 0 ? 1.0 : peak * 1.1;
    void line(double Function(Traffic) value, Color color) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      final path = Path();
      for (var i = 0; i < samples.length; i++) {
        final x = size.width * i / (samples.length - 1);
        final y = size.height - (value(samples[i]) / scale) * size.height;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }

    line((traffic) => traffic.down.toDouble(), downColor);
    line((traffic) => traffic.up.toDouble(), upColor);
  }

  @override
  bool shouldRepaint(_TrafficChartPainter oldDelegate) =>
      oldDelegate.samples != samples;
}
