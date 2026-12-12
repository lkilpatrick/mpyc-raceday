import 'boat.dart';

abstract interface class BoatRepository {
  Stream<List<Boat>> watchBoats(String clubId, {bool activeOnly = true});
  Future<Boat?> getBoat(String boatId);
  Future<Boat?> findBySailNumber(String clubId, String sailNumber);
  Future<String> saveBoat(Boat boat);
  Future<void> deleteBoat(String boatId);

  Stream<List<Fleet>> watchFleets(String clubId);
  Future<String> saveFleet(Fleet fleet);
  Future<void> deleteFleet(String fleetId);

  Stream<List<HandicapRating>> watchHandicapRatings(String clubId);
  Future<void> saveHandicapRating(HandicapRating rating);
}
