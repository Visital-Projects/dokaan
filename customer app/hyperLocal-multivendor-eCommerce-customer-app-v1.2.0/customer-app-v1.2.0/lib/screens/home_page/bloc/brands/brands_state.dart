part of 'brands_bloc.dart';

sealed class BrandsState extends Equatable {
  const BrandsState();

  @override
  List<Object?> get props => [];
}

final class BrandsInitial extends BrandsState {}

final class BrandsLoading extends BrandsState {}

final class BrandsLoaded extends BrandsState {
  final List<BrandData> brandsData;
  final String message;

  const BrandsLoaded({
    required this.brandsData,
    required this.message,
  });

  @override
  List<Object?> get props => [brandsData, message];
}

final class BrandsFailed extends BrandsState {
  final String error;

  const BrandsFailed({
    required this.error,
  });

  @override
  List<Object?> get props => [error];
}
