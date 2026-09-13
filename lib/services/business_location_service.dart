import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/business_location.dart';

class BusinessLocationService {
  final _supabase = Supabase.instance.client;

  Future<List<BusinessLocation>> getBusinessLocations(String businessId) async {
    try {
      final response = await _supabase
          .from('business_locations')
          .select()
          .eq('business_id', businessId)
          .order('created_at', ascending: false);
      
      return (response as List).map((l) => BusinessLocation.fromMap(l)).toList();
    } catch (e) {
      // If table doesn't exist yet, return empty
      return [];
    }
  }

  Future<BusinessLocation?> getDefaultLocation(String businessId) async {
    try {
      final response = await _supabase
          .from('business_locations')
          .select()
          .match({'business_id': businessId, 'is_default': true})
          .maybeSingle();
      
      if (response != null) {
        return BusinessLocation.fromMap(response);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<BusinessLocation> addLocation(BusinessLocation location) async {
    try {
      // If this is default, unset others
      if (location.isDefault) {
        await _supabase
            .from('business_locations')
            .update({'is_default': false})
            .eq('business_id', location.businessId);
      }

      final response = await _supabase
          .from('business_locations')
          .insert(location.toMap())
          .select()
          .single();
      
      return BusinessLocation.fromMap(response);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> setDefaultLocation(String locationId, String businessId) async {
    await _supabase
        .from('business_locations')
        .update({'is_default': false})
        .eq('business_id', businessId);

    await _supabase
        .from('business_locations')
        .update({'is_default': true})
        .eq('id', locationId);
  }
}
