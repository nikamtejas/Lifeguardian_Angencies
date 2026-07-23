import 'package:flutter_riverpod/flutter_riverpod.dart';

// Pune coordinates, used until the device's actual location is available.
final deviceLocationProvider =
    StateProvider<List<double>>((ref) => [18.5204, 73.8567]);

final accessLiveLocationProvider = StateProvider<bool>((ref) => false);
