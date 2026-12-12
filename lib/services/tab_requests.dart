import 'package:flutter/foundation.dart';

/// Requests from pushed pages to switch the bottom-bar tab — e.g. the
/// giveaway landing's «Выбрать товары». `MainScreen` listens.
class TabRequests {
  TabRequests._();

  /// Bumps when a page asks for the Catalog tab.
  static final catalog = ValueNotifier<int>(0);

  static void openCatalog() => catalog.value++;
}
