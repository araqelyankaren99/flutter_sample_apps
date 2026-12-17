import 'package:equatable/equatable.dart';

abstract class CreatePinEvent extends Equatable {
  const CreatePinEvent();

  @override
  List<Object> get props => [];
}

class ChangeCreatePinEvent extends CreatePinEvent {
  const ChangeCreatePinEvent({required this.pin});

  final String pin;

  @override
  List<Object> get props => [pin];
}

class CreatePinDigitPressedEvent extends CreatePinEvent {
  const CreatePinDigitPressedEvent({required this.digit});

  final String digit;

  @override
  List<Object> get props => [digit];
}

class CreatePinBackspacePressedEvent extends CreatePinEvent {
  const CreatePinBackspacePressedEvent();
}
