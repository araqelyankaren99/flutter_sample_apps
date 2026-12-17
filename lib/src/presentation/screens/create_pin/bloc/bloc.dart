import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/event.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/state.dart';

class CreatePinBloc extends Bloc<CreatePinEvent, CreatePinState> {
  CreatePinBloc({this.pinLength = 4}) : super(const CreatePinInitial()) {
    on<ChangeCreatePinEvent>(_onChangeCreatePinEventToState);
    on<CreatePinDigitPressedEvent>(_onDigitPressedEventToState);
    on<CreatePinBackspacePressedEvent>(_onBackspacePressedEventToState);
  }

  final int pinLength;

  void _onChangeCreatePinEventToState(
    ChangeCreatePinEvent event,
    Emitter<CreatePinState> emit,
  ) {
    final digits = event.pin.replaceAll(RegExp(r'\D'), '');
    _emitPin(
      digits.length > pinLength ? digits.substring(0, pinLength) : digits,
      emit,
    );
  }

  void _onDigitPressedEventToState(
    CreatePinDigitPressedEvent event,
    Emitter<CreatePinState> emit,
  ) {
    if (state.pin.length >= pinLength) return;
    _emitPin(state.pin + event.digit, emit);
  }

  void _onBackspacePressedEventToState(
    CreatePinBackspacePressedEvent event,
    Emitter<CreatePinState> emit,
  ) {
    if (state.pin.isEmpty) return;
    _emitPin(state.pin.substring(0, state.pin.length - 1), emit);
  }

  void _emitPin(String pin, Emitter<CreatePinState> emit) {
    emit(
      pin.length == pinLength
          ? CreatePinCompleted(pin: pin)
          : CreatePinChanged(pin: pin),
    );
  }
}
