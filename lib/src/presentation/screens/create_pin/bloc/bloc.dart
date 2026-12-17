import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/event.dart';
import 'package:flutter_sample_apps/src/presentation/screens/create_pin/bloc/state.dart';

class CreatePinBloc extends Bloc<CreatePinEvent,CreatePinState>{
  CreatePinBloc() : super(CreatePinInitial()){
    on<ChangeCreatePinEvent>(_onChangeCreatePinEventToState);
  }

  Future<void> _onChangeCreatePinEventToState(
      ChangeCreatePinEvent event,
      Emitter<CreatePinState> emit,
      ) async{}
}