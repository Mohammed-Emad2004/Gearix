import 'package:flutter/material.dart';

import 'app.dart';
import 'state/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  await store.hydrated;
  runApp(GearixApp(store: store, showSplash: true));
}
