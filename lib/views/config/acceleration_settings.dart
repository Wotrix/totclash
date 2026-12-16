import 'package:tot_clash/common/common.dart';
import 'package:tot_clash/ui/icons/icons.dart';
import 'package:tot_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

/// The right-hand pane of the acceleration page. Layout follows Watt
/// Toolkit's 加速设置 pane; the actions are wired to TotClash's own merge
/// rules, proxy settings and certificate store.
class AccelerationSettingsPanel extends StatelessWidget {
  const AccelerationSettingsPanel({
    super.key,
    required this.mode,
    required this.target,
    required this.ruleCount,
    required this.dirty,
    required this.enableScript,
    required this.autoStart,
    required this.onModeChanged,
    required this.onTargetChanged,
    required this.onEnableScriptChanged,
    required this.onAutoStartChanged,
    required this.onEditMerge,
    required this.onResetMerge,
    required this.onProxySettings,
    required this.onInstallCert,
    required this.onRemoveCert,
    required this.onCertInfo,
    required this.onOpenCertFolder,
    required this.onOpenHostsFolder,
    required this.onOpenLogFolder,
  });

  final AccelerationMode mode;
  final String target;
  final int ruleCount;
  final bool dirty;
  final bool enableScript;
  final bool autoStart;
  final ValueChanged<AccelerationMode> onModeChanged;
  final ValueChanged<String?> onTargetChanged;
  final ValueChanged<bool> onEnableScriptChanged;
  final ValueChanged<bool> onAutoStartChanged;
  final VoidCallback onEditMerge;
  final VoidCallback onResetMerge;
  final VoidCallback onProxySettings;
  final VoidCallback onInstallCert;
  final VoidCallback onRemoveCert;
  final VoidCallback onCertInfo;
  final VoidCallback onOpenCertFolder;
  final VoidCallback onOpenHostsFolder;
  final VoidCallback onOpenLogFolder;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final captionStyle = AppTextStyle.caption1
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant, height: 1.4);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      decoration: ShapeDecoration(
        color: context.raisedSurfaceLevel.colorOf(colorScheme),
        shape: AppShape.all(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              GlyphIcon(
                AppGlyphs.sliders,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  appLocalizations.accelerationSettings,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.headline.of(context),
                ),
              ),
              AccelerationStateChip(dirty: dirty),
            ],
          ),
          const SizedBox(height: 14),
          _PanelLabel(appLocalizations.accelerationMode),
          const SizedBox(height: 7),
          SegmentedControl<AccelerationMode>(
            segments: [
              (AccelerationMode.hosts, 'Hosts'),
              (AccelerationMode.dnsIntercept, 'DNSIntercept'),
              // Process rules name desktop executables; a phone has no process
              // list the Core matches, so the mode is not offered there.
              if (system.isDesktop) (AccelerationMode.pac, 'PAC'),
              (AccelerationMode.system, 'System'),
            ],
            value: mode == AccelerationMode.pac && !system.isDesktop
                ? AccelerationMode.hosts
                : mode,
            onChanged: onModeChanged,
          ),
          const SizedBox(height: 7),
          Text(appLocalizations.accelerationModeHint, style: captionStyle),
          const SizedBox(height: 6),
          ListItem.input(
            padding: EdgeInsets.zero,
            leading: GlyphIcon(
              AppGlyphs.proxies,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
            title: Text(appLocalizations.proxyGroup),
            subtitle: Text(
              target,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            dialogTitle: appLocalizations.proxyGroup,
            value: target,
            resetValue: defaultAccelerationTarget,
            onChanged: onTargetChanged,
          ),
          Text(
            appLocalizations.accelerationRulesCount(ruleCount),
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colorScheme.onSurfaceVariant),
          ),
          const Divider(height: 18, thickness: 1),
          _PanelLabel(appLocalizations.accelerationSettings),
          const SizedBox(height: 2),
          _SettingToggle(
            label: appLocalizations.accelerationEnableScript,
            value: enableScript,
            onChanged: onEnableScriptChanged,
          ),
          _SettingToggle(
            label: appLocalizations.accelerationAutoStart,
            value: autoStart,
            onChanged: onAutoStartChanged,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onProxySettings,
            icon: const GlyphIcon(AppGlyphs.proxies, size: 16),
            label: Text(appLocalizations.accelerationProxySettings),
          ),
          const Divider(height: 20, thickness: 1),
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onInstallCert,
                  child: Text(appLocalizations.accelerationInstallCert),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: onRemoveCert,
                  child: Text(appLocalizations.accelerationRemoveCert),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onCertInfo,
                  child: Text(appLocalizations.accelerationCertInfo),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenCertFolder,
                  child: Text(appLocalizations.accelerationOpenCertFolder),
                ),
              ),
            ],
          ),
          const Divider(height: 20, thickness: 1),
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onEditMerge,
                  child: Text(appLocalizations.accelerationEditHosts),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: onResetMerge,
                  child: Text(appLocalizations.accelerationResetHosts),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenHostsFolder,
                  child: Text(appLocalizations.accelerationOpenHostsFolder),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: onOpenLogFolder,
                  child: Text(appLocalizations.accelerationOpenLogFolder),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingToggle extends StatelessWidget {
  const _SettingToggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppTextStyle.callout.of(context))),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

/// Tells whether what the list holds has reached `merge.yaml` yet.
class AccelerationStateChip extends StatelessWidget {
  const AccelerationStateChip({super.key, required this.dirty});

  final bool dirty;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final color = dirty ? colorScheme.warning : colorScheme.success;
    return TonalChip(
      label: dirty
          ? appLocalizations.accelerationUnsaved
          : appLocalizations.accelerationApplied,
      color: color.withValues(alpha: 0.14),
      foregroundColor: color,
    );
  }
}

class _PanelLabel extends StatelessWidget {
  const _PanelLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyle.footnote
          .of(context, emphasized: true)
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    );
  }
}
