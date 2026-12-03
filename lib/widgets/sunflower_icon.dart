import 'package:flutter/material.dart';

/// Sunflower-seed currency icon.
class SunflowerIcon extends StatelessWidget {
  const SunflowerIcon({super.key, this.size = 18});

  static const asset = 'assets/images/shop/sunflower_seed.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
  }
}
