import 'package:material_ui/material_ui.dart';

import '../widgets/app_chrome.dart';
import 'app_routes.dart';

void openMainDestination(
  BuildContext context,
  MainDestination destination, {
  bool replace = true,
}) {
  final route = switch (destination) {
    MainDestination.account => AppRoutes.account,
    MainDestination.deals => AppRoutes.deals,
    MainDestination.home => AppRoutes.home,
    MainDestination.cart => AppRoutes.cart,
    MainDestination.products => AppRoutes.products,
  };
  final current = ModalRoute.of(context)?.settings.name;
  if (current == route) return;
  if (replace) {
    Navigator.pushReplacementNamed(context, route);
  } else {
    Navigator.pushNamed(context, route);
  }
}
