part of 'store_detail_bloc.dart';

abstract class StoreDetailState extends Equatable {
  @override
  // TODO: implement props
  List<Object?> get props => [];
}

class StoreDetailInitial extends StoreDetailState {}

class StoreDetailLoading extends StoreDetailState {}

class StoreDetailLoaded extends StoreDetailState {
  final StoreData storeData;
  final List<FilterCategories> categories;

  StoreDetailLoaded({
    required this.storeData,
    this.categories = const [],
  });

  @override
  // TODO: implement props
  List<Object?> get props => [storeData, categories];
}

class StoreDetailFailed extends StoreDetailState {
  final String error;

  StoreDetailFailed({required this.error});

  @override
  // TODO: implement props
  List<Object?> get props => [error];
}
