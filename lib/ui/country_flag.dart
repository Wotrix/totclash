import 'package:tot_clash/common/country.dart';
import 'package:tot_clash/common/flag_codes.dart';
import 'package:tot_clash/ui/fonts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders a country as its flag image. The bundled set comes from flag-icons
/// (MIT); unknown codes fall back to the regional-indicator emoji.
class CountryFlag extends StatelessWidget {
  final String code;
  final double? width;
  final double? height;
  final BoxFit fit;
  final TextStyle? style;

  const CountryFlag({
    super.key,
    required this.code,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final upper = code.toUpperCase();
    if (!availableFlagCodes.contains(upper)) {
      return Text(
        upper.countryFlagEmoji,
        maxLines: 1,
        style: (style ?? const TextStyle()).copyWith(
          fontFamily: FontFamily.twEmoji.value,
        ),
      );
    }
    return SvgPicture.asset(
      'assets/images/flags/4x3/${upper.toLowerCase()}.svg',
      width: width,
      height: height,
      fit: fit,
      semanticsLabel: upper,
    );
  }
}
