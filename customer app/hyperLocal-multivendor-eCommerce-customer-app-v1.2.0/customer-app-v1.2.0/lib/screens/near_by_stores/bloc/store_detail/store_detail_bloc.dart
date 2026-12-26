import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hyper_local/screens/near_by_stores/model/store_detail_model.dart';
import 'package:hyper_local/screens/near_by_stores/repo/near_by_store_repo.dart';
import 'package:hyper_local/screens/product_listing_page/model/filter_product_model.dart';

import '../../model/near_by_store_model.dart';

part 'store_detail_event.dart';
part 'store_detail_state.dart';

class StoreDetailBloc extends Bloc<StoreDetailEvent, StoreDetailState> {
  StoreDetailBloc() : super(StoreDetailInitial()) {
    on<FetchStoreDetail>(_onFetchStoreDetail);
  }

  final NearByStoreRepo repository = NearByStoreRepo();

  Future<void> _onFetchStoreDetail(
      FetchStoreDetail event, Emitter<StoreDetailState> emit) async {
    emit(StoreDetailLoading());
    try {
      final results = await Future.wait([
        repository.fetchStoreDetail(storeSlug: event.storeSlug),
        repository.fetchStoreCategories(storeSlug: event.storeSlug),
      ]);

      final storeData = results[0] as List<StoreDetailModel>;
      final categories = results[1] as List<FilterCategories>;

      if (storeData.isNotEmpty && storeData.first.success == true) {
        if (storeData.first.data?.name != null) {
          emit(StoreDetailLoaded(
            storeData: storeData.first.data!,
            categories: categories,
          ));
        } else {
          emit(StoreDetailFailed(error: storeData.first.message ?? ''));
        }
      } else {
        emit(StoreDetailFailed(
            error: storeData.isNotEmpty ? (storeData.first.message ?? '') : ''));
      }
    } catch (e) {
      emit(StoreDetailFailed(error: e.toString()));
    }
  }
}
