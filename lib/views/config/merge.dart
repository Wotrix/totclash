import 'dart:async';
import 'dart:io';

import 'package:tot_clash/common/common.dart';
import 'package:tot_clash/enum/enum.dart';
import 'package:tot_clash/pages/editor.dart';
import 'package:tot_clash/providers/action.dart';
import 'package:tot_clash/ui/icons/icons.dart';
import 'package:tot_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A global YAML patch applied to every profile before scripts and overrides.
class MergeConfigView extends ConsumerWidget {
  const MergeConfigView({super.key});

  void _openEditor(BuildContext context, WidgetRef ref) {
    unawaited(
      BaseNavigator.push(
        context,
        EditorPage(
          title: context.appLocalizations.mergeConfig,
          titleEditable: false,
          language: Language.yaml,
          load: () async => openEditorFile(
            await appPath.mergeConfigPath,
            ifMissing: mergeConfigTemplate,
          ),
          onSave: (context, _, content) async {
            final file = File(await appPath.mergeConfigPath);
            await file.writeAsStringAtomically(await content.readText());
            ref
                .read(setupActionProvider.notifier)
                .applyProfileDebounce(silence: true);
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    return Scaffold(
      title: appLocalizations.mergeConfig,
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
          top: context.sectionsTopPadding,
          bottom: 16 + context.bottomInset,
        ),
        children: [
          ListItem(
            leading: const GlyphIcon(AppGlyphs.code),
            title: Text(appLocalizations.edit),
            subtitle: const Text('merge.yaml'),
            onTap: () => _openEditor(context, ref),
          ),
        ],
      ),
    );
  }
}
