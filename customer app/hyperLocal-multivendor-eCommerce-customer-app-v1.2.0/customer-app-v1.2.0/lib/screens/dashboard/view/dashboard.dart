import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';
import 'package:hyper_local/bloc/user_cart_bloc/user_cart_event.dart';
import 'package:hyper_local/config/helper.dart';
import 'package:hyper_local/config/theme.dart';
import 'package:remixicon/remixicon.dart';
import '../../../bloc/user_cart_bloc/user_cart_bloc.dart';
import '../../../bloc/user_cart_bloc/user_cart_state.dart';
import '../../../services/location/location_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/cart_service.dart';
import '../../../utils/widgets/custom_toast.dart';

class Dashboard extends StatefulWidget {
  final int index;
  final StatefulNavigationShell navigationShell;
  const Dashboard(
      {super.key, required this.index, required this.navigationShell});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  bool showBottomNavBar = true;
  late int _currentIndex;
  DateTime? _lastBackPressed;
  final controller = PageController();

  @override
  void initState() {
    super.initState();
    _currentIndex = _calculateCurrentIndex();
    // Debug: Print stored location
    final storedLocation = LocationService.getStoredLocation();
    if (storedLocation != null) {
      debugPrint('Stored Location: ${storedLocation.fullAddress}');
      debugPrint('Area: ${storedLocation.area}');
      debugPrint('City: ${storedLocation.city}');
      debugPrint('State: ${storedLocation.state}');
    } else {
      debugPrint('No location stored in Hive');
    }
  }

  int _calculateCurrentIndex() {
    int shellIndex = widget.navigationShell.currentIndex;
    if (AppHelpers.systemVendorTypeIsSingle) {
      if (shellIndex == 4) return 2;
      return shellIndex;
    }
    return shellIndex;
  }

  void _goBranch(int index) {
    if (index == 2) {
      if (AppHelpers.systemVendorTypeIsSingle) {
        widget.navigationShell.goBranch(4);
        _currentIndex = 2;
        setState(() {});
        return;
      }
    }

    widget.navigationShell.goBranch(index);
    _currentIndex = index;
    setState(() {});
    context.read<CartBloc>().add(LoadCart());
  }

  Future<void> _handleBack(BuildContext context) async {
    if (widget.index != 0) {
      _goBranch(0);
      return;
    }

    final now = DateTime.now();
    if (_lastBackPressed == null ||
        now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
      _lastBackPressed = now;
      ToastManager.show(
        context: context,
        message: AppLocalizations.of(context)?.pressAgainToExitTheApp ??
            'Press again to exit the app',
      );
      return;
    }

    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    _currentIndex = _calculateCurrentIndex();
    final l10n = AppLocalizations.of(context);
    return BlocListener<CartBloc, CartState>(
      listener: (context, state) {
        if (state is CartLoaded) {
          if (state.errorMessage != null) {
            ToastManager.show(
              context: context,
              message: state.errorMessage ?? 'Failed to add item to cart',
              type: ToastType.error,
            );
          }
        }
        // context.read<GetUserCartBloc>().add(FetchUserCart());
        CartService.triggerCartAnimationOnFirstAdd(context, state);
      },
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (bool didPop, Object? result) async {
          if (didPop) return;
          await _handleBack(context);
        },
        child: Scaffold(
          body: widget.navigationShell,
          bottomNavigationBar: Container(
            height: 71.h,
            decoration: BoxDecoration(
              color: isDarkMode(context)
                  ? AppTheme.mainDarkBackgroundColor
                  : const Color(0xFFFFFEFF),
              border: Border(
                  top: BorderSide(
                      color: isDarkMode(context)
                          ? Theme.of(context).colorScheme.outlineVariant
                          : const Color(0xFFE8DDF8),
                      width: 1.0)),
            ),
            child: BottomNavigationBar(
              type: BottomNavigationBarType.fixed,
              currentIndex: _currentIndex,
              backgroundColor: Colors.transparent,
              elevation: 0,
              selectedItemColor: isDarkMode(context)
                  ? AppTheme.darkTertiary
                  : AppTheme.primaryColor,
              unselectedItemColor: isDarkMode(context)
                  ? AppTheme.darkTertiary.withValues(alpha: 0.6)
                  : const Color(0xFF4B5563),
              unselectedLabelStyle:
                  TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
              selectedLabelStyle:
                  TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              onTap: _goBranch,
              items: [
                BottomNavigationBarItem(
                  icon: Icon(widget.navigationShell.currentIndex == 0
                      ? RemixIcons.home_smile_fill
                      : RemixIcons.home_smile_line),
                  label: l10n?.home ?? 'Home',
                ),
                BottomNavigationBarItem(
                  icon: Icon(widget.navigationShell.currentIndex == 1
                      ? HeroiconsSolid.squares2x2
                      : HeroiconsOutline.squares2x2),
                  label: l10n?.categories ?? 'Categories',
                ),
                if (AppHelpers.systemVendorTypeIsSingle)
                  BottomNavigationBarItem(
                    icon: Icon(widget.navigationShell.currentIndex == 4
                        ? HeroiconsSolid.shoppingCart
                        : HeroiconsOutline.shoppingCart),
                    label: l10n?.myOrders ?? 'My Orders',
                  )
                else
                  BottomNavigationBarItem(
                    icon: Icon(widget.navigationShell.currentIndex == 2
                        ? HeroiconsSolid.buildingStorefront
                        : HeroiconsOutline.buildingStorefront),
                    label: l10n?.stores ?? 'Stores',
                  ),
                BottomNavigationBarItem(
                  icon: Icon(widget.navigationShell.currentIndex == 3
                      ? HeroiconsSolid.userCircle
                      : HeroiconsOutline.userCircle),
                  label: l10n?.account ?? 'Account',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}
