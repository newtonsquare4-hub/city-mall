import 'package:flutter/foundation.dart';
import 'location_service.dart';

class AppLocation {
  static final ValueNotifier<String> selected = ValueNotifier<String>(LocationService().getCurrentLocation().name.split(',')[0].trim());

  static void set(String location) {
    if (selected.value != location) selected.value = location;
  }
}
