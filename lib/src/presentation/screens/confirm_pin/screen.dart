import 'package:flutter/material.dart';
import 'package:flutter_sample_apps/src/presentation/widgets/pin_pad_layout.dart';

class ConfirmPinScreen extends StatelessWidget {
  const ConfirmPinScreen({super.key, this.pinLength = 4});

  final int pinLength;

  @override
  Widget build(BuildContext context) {
    return PinPadLayout(
      title: 'Confirm PIN',
      subtitle: 'Input same PIN again\nto exclude typos',
      pinLength: pinLength,
      filled: 0,
      onDigit: (_) {},
      onBackspace: () {},
    );
  }
}
