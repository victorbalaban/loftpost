import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_typography.dart';

/// Renders the compact Loftpost SVG logo from `assets/logo_compact.svg`.
class LoftpostLogo extends StatelessWidget {
  const LoftpostLogo({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/logo_compact.svg',
      width: size,
      height: size,
      semanticsLabel: 'Loftpost logo',
    );
  }
}

/// AppBar title pairing the Loftpost SVG logo with the app name.
class LoftpostAppBarTitle extends StatelessWidget {
  const LoftpostAppBarTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LoftpostLogo(size: 28),
        const SizedBox(width: 10),
        Text(
          'Loftpost',
          style: AppTypography.appTitle(DefaultTextStyle.of(context).style),
        ),
      ],
    );
  }
}
