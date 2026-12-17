import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/bloc.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/event.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('digits fill, complete at 4, extra digits ignored, backspace works', () async {
    final bloc = CreatePinBloc();
    final states = <CreatePinState>[];
    bloc.stream.listen(states.add);

    for (final d in ['1', '2', '3', '4', '5']) {
      bloc.add(CreatePinDigitPressedEvent(digit: d));
    }
    bloc.add(const CreatePinBackspacePressedEvent());
    bloc.add(const ChangeCreatePinEvent(pin: '9a8'));
    await Future<void>.delayed(Duration.zero);

    expect(states, const [
      CreatePinChanged(pin: '1'),
      CreatePinChanged(pin: '12'),
      CreatePinChanged(pin: '123'),
      CreatePinCompleted(pin: '1234'),
      CreatePinChanged(pin: '123'),
      CreatePinChanged(pin: '98'),
    ]);
    await bloc.close();
  });
}
