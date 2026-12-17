import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/bloc.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/event.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/state.dart';
import 'package:flutter_svg/flutter_svg.dart';

const _grayBlue = Color(0xFF40566F);

class CreatePinScreen extends StatelessWidget {
  const CreatePinScreen({
    super.key,
    this.pinLength = 4,
    this.onCompleted,
  });

  final int pinLength;

  final ValueChanged<String>? onCompleted;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => CreatePinBloc(pinLength: pinLength),
      child: BlocListener<CreatePinBloc, CreatePinState>(
        listenWhen: (_, current) => current is CreatePinCompleted,
        listener: (_, state) => onCompleted?.call(state.pin),
        child: const _CreatePinView(),
      ),
    );
  }
}

class _CreatePinView extends StatelessWidget {
  const _CreatePinView();

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CreatePinBloc>();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Scale everything from the design (375 wide, ~700 tall content).
            final width = constraints.maxWidth.clamp(0.0, 480.0);
            final scale = (width / 375.0)
                .clamp(0.0, constraints.maxHeight / 700.0)
                .clamp(0.55, 1.5);

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BackButton(scale: scale),
                    const Spacer(flex: 2),
                    _Header(scale: scale),
                    const Spacer(flex: 3),
                    BlocBuilder<CreatePinBloc, CreatePinState>(
                      builder:
                          (context, state) => _PinDots(
                            scale: scale,
                            length: bloc.pinLength,
                            filled: state.pin.length,
                          ),
                    ),
                    const Spacer(flex: 3),
                    _Keypad(
                      scale: scale,
                      onDigit: (digit) {
                        HapticFeedback.selectionClick();
                        bloc.add(CreatePinDigitPressedEvent(digit: digit));
                      },
                      onBackspace: () {
                        HapticFeedback.selectionClick();
                        bloc.add(const CreatePinBackspacePressedEvent());
                      },
                    ),
                    const Spacer(flex: 1),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(left: 8 * scale, top: 2 * scale),
        child: Semantics(
          button: true,
          label: 'Back',
          child: InkResponse(
            onTap: () => Navigator.of(context).maybePop(),
            radius: 28,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(
                child: SvgPicture.asset(
                  'assets/icons/back_arrow.svg',
                  width: 11.977 * scale,
                  height: 20.789 * scale,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24 * scale),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Create a PIN',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w700,
              fontSize: 24 * scale,
              color: _grayBlue,
            ),
          ),
          SizedBox(height: 8 * scale),
          Text(
            'You will use it to unlock\nthe application',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12 * scale,
              color: _grayBlue,
            ),
          ),
        ],
      ),
    );
  }
}

class _PinDots extends StatelessWidget {
  const _PinDots({
    required this.scale,
    required this.length,
    required this.filled,
  });

  final double scale;
  final int length;
  final int filled;

  @override
  Widget build(BuildContext context) {
    final size = 16 * scale;
    return Semantics(
      label: '$filled of $length digits entered',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < length; i++) ...[
            if (i > 0) SizedBox(width: 20 * scale),
            SvgPicture.asset(
              i < filled
                  ? 'assets/icons/pin_dot_filled.svg'
                  : 'assets/icons/pin_dot_empty.svg',
              width: size,
              height: size,
            ),
          ],
        ],
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.scale,
    required this.onDigit,
    required this.onBackspace,
  });

  final double scale;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final cell = 88 * scale;

    Widget digit(String d) => _KeyCell(
      size: cell,
      child: _DigitKey(digit: d, scale: scale, onPressed: () => onDigit(d)),
    );

    Widget row(List<Widget> cells) =>
        Row(mainAxisAlignment: MainAxisAlignment.center, children: cells);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([digit('1'), digit('2'), digit('3')]),
        row([digit('4'), digit('5'), digit('6')]),
        row([digit('7'), digit('8'), digit('9')]),
        row([
          SizedBox(width: cell, height: cell),
          digit('0'),
          _KeyCell(
            size: cell,
            child: Semantics(
              button: true,
              label: 'Delete',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onBackspace,
                child: Center(
                  child: SvgPicture.asset(
                    'assets/icons/backspace.svg',
                    width: 24 * scale,
                    height: 18 * scale,
                  ),
                ),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

class _KeyCell extends StatelessWidget {
  const _KeyCell({required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: child);
}

class _DigitKey extends StatefulWidget {
  const _DigitKey({
    required this.digit,
    required this.scale,
    required this.onPressed,
  });

  final String digit;
  final double scale;
  final VoidCallback onPressed;

  @override
  State<_DigitKey> createState() => _DigitKeyState();
}

class _DigitKeyState extends State<_DigitKey> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final circle = 70 * widget.scale;

    return Semantics(
      button: true,
      label: widget.digit,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onPressed,
        child: Center(
          child: SizedBox(
            width: circle,
            height: circle,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 100),
                  opacity: _pressed ? 1 : 0,
                  child: SvgPicture.asset(
                    'assets/icons/key_pressed.svg',
                    width: circle,
                    height: circle,
                  ),
                ),
                Text(
                  widget.digit,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 32 * widget.scale,
                    height: 1.5,
                    color: _pressed ? Colors.white : _grayBlue,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
