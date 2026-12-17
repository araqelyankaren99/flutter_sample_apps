import 'package:equatable/equatable.dart';

abstract class CreatePinState extends Equatable {
  const CreatePinState({this.pin = ''});

  /// Digits entered so far.
  final String pin;

  @override
  List<Object> get props => [pin];
}

class CreatePinInitial extends CreatePinState {
  const CreatePinInitial();
}

class CreatePinChanged extends CreatePinState {
  const CreatePinChanged({required super.pin});
}

class CreatePinCompleted extends CreatePinState {
  const CreatePinCompleted({required super.pin});
}
