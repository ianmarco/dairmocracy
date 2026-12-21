import 'package:material_ui/material_ui.dart';

import '../core/strings.dart';

/// O nome do app. Sempre escrito exatamente como "dAIRmocracy" (só AIR em maiúsculas).
class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      Strings.appName,
      style: Theme.of(context).textTheme.headlineMedium
          ?.copyWith(fontSize: size, fontWeight: FontWeight.w700),
    );
  }
}
