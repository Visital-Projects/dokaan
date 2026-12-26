import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';
import '../../../../config/api_base_helper.dart';
import '../../../../utils/notification_manager.dart';

import '../../repo/accept_order.dart';
import 'accept_order_event.dart';
import 'accept_order_state.dart';

class AcceptOrderBloc extends Bloc<AcceptOrderEvent, AcceptOrderState> {
  AcceptOrderBloc() : super(AcceptOrderInitial()) {
    on<AcceptOrder>(_onAcceptOrder);
  }

  Future<void> _onAcceptOrder(
    AcceptOrder event,
    Emitter<AcceptOrderState> emit,
  ) async {
    try {
      emit(AcceptOrderLoading());

      final response = await AcceptOrderRepo().updateAcceptOrder(
        orderId: event.orderId,
      );

      if (response['success'] == true) {
        // Stop looping ringtone and clear notification immediately without waiting for FCM
        await NotificationManager().stopAndClearOrderAlert(
          event.orderId.toString(),
        );

        emit(
          AcceptOrderSuccess(
            response['message'] ?? 'Order accepted successfully',
          ),
        );

        // Emit a custom event to notify that the order was accepted
        // This will be used by the UI to refresh the available orders list
        emit(AcceptOrderCompleted(event.orderId.toString()));
      } else {
        final code = response['data'] is Map
            ? response['data']['code']?.toString()
            : null;
        if (code == 'ORDER_ALREADY_ACCEPTED' ||
            code == 'ORDER_NOT_AVAILABLE') {
          await NotificationManager().stopAndClearOrderAlert(
            event.orderId.toString(),
          );
        }
        emit(AcceptOrderError(response['message'] ?? 'Failed to accept order'));
      }
    } on ApiException catch (e) {
      if (kDebugMode) {}
      emit(AcceptOrderError("Error: $e"));
    } catch (e) {
      if (kDebugMode) {}
      emit(AcceptOrderError("Unexpected error: $e"));
    }
  }
}
