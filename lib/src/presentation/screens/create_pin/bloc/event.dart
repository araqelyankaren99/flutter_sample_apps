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