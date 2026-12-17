import 'package:equatable/equatable.dart';

abstract class CreatePinState extends Equatable {
  const CreatePinState();

  @override
  List<Object> get props => [];
}

class CreatePinInitial extends CreatePinState {
  const CreatePinInitial();
}