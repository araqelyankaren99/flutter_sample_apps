import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sample_apps/src/presentation/screens/confirm_pin/screen.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/bloc.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/event.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/state.dart';
import 'package:flutter_sample_apps/src/presentation/widgets/pin_pad_layout.dart';

class CreatePinScreen extends StatelessWidget {
  const CreatePinScreen({super.key, this.pinLength = 4, this.onCompleted});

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

    return BlocBuilder<CreatePinBloc, CreatePinState>(
      builder:
          (context, state) => PinPadLayout(
            title: 'Create a PIN',
            subtitle: 'You will use it to unlock\nthe application',
            pinLength: bloc.pinLength,
            filled: state.pin.length,
            onDigit: (digit) {
              HapticFeedback.selectionClick();
              bloc.add(CreatePinDigitPressedEvent(digit: digit));
              Navigator.of(context).push(MaterialPageRoute(builder: (context){
                return BlocProvider<CreatePinBloc>.value(value: bloc,
                    child : ConfirmPinScreen());
              }));
            },
            onBackspace: () {
              HapticFeedback.selectionClick();
              bloc.add(const CreatePinBackspacePressedEvent());
            },
          ),
    );
  }
}
