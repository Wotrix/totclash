import 'package:tot_clash/common/common.dart';
import 'package:tot_clash/features/features.dart';
import 'package:tot_clash/models/models.dart';
import 'package:tot_clash/providers/providers.dart';
import 'package:tot_clash/ui/icons/icons.dart';
import 'package:tot_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows the rule each recent connection matched, with the proxy chain that
/// carried it. Tapping a row opens the existing connection detail sheet, which
/// already carries payload, process and traffic information.
class RuleHitsView extends ConsumerWidget {
  const RuleHitsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final requests = ref.watch(requestsProvider.select((state) => state.list));
    final hits = requests
        .where((info) => info.rule.isNotEmpty || info.chains.isNotEmpty)
        .toList()
        .reversed
        .toList();
    return Scaffold(
      title: appLocalizations.ruleHits,
      body: NullStatusSwitcher(
        isEmpty: hits.isEmpty,
        nullStatus: NullStatus(
          illustration: NullStatusIllustration.requests,
          label: appLocalizations.nullTip(appLocalizations.ruleHits),
        ),
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
            top: context.contentTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          itemCount: hits.length,
          itemBuilder: (context, index) {
            final info = hits[index];
            final chains = info.chains.reversed.join(' → ');
            final subtitle = [
              info.ruleText,
              chains,
            ].where((text) => text.isNotEmpty).join('  ·  ');
            return ListItem(
              leading: const GlyphIcon(AppGlyphs.rules),
              title: Text(
                info.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => showTrackerInfoDetail(
                context,
                info,
                appLocalizations.ruleHits,
              ),
            );
          },
        ),
      ),
    );
  }
}
