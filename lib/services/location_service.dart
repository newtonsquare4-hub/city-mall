class LocationData {
  final String name;
  final double latitude;
  final double longitude;
  final double distance; // Mock distance in km

  LocationData({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.distance = 0.0,
  });
}

class LocationService {
  // Singleton
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  LocationData getCurrentLocation() {
    return LocationData(
      name: 'Kawe, Dar es Salaam',
      latitude: -6.7441,
      longitude: 39.2423,
    );
  }

  List<LocationData> getNearbyLocations() {
    return [
      LocationData(name: 'Mbezi', latitude: -6.7214, longitude: 39.2155, distance: 3.5),
      LocationData(name: 'Kinondoni', latitude: -6.7924, longitude: 39.2725, distance: 5.2),
      LocationData(name: 'Mikocheni', latitude: -6.7645, longitude: 39.2568, distance: 2.1),
      LocationData(name: 'Masaki', latitude: -6.7491, longitude: 39.2811, distance: 4.8),
    ];
  }
}
