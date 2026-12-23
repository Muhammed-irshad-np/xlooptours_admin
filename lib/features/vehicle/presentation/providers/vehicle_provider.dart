import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/entities/vehicle_entity.dart';
import '../../domain/entities/vehicle_make_entity.dart';
import '../../domain/entities/maintenance_type_entity.dart';
import '../../domain/entities/vehicle_documents.dart';
import '../../domain/usecases/delete_vehicle_make_usecase.dart';
import '../../domain/usecases/delete_vehicle_usecase.dart';
import '../../domain/usecases/get_all_vehicle_makes_usecase.dart';
import '../../domain/usecases/get_all_vehicles_usecase.dart';
import '../../domain/usecases/insert_vehicle_make_usecase.dart';
import '../../domain/usecases/insert_vehicle_usecase.dart';
import '../../domain/usecases/update_vehicle_make_usecase.dart';
import '../../domain/usecases/update_vehicle_usecase.dart';
import '../../domain/usecases/modify_vehicle_usecase.dart';
import '../../domain/usecases/upload_vehicle_document_usecase.dart';
import '../../domain/usecases/upload_vehicle_image_usecase.dart';
import '../../domain/usecases/get_all_maintenance_types_usecase.dart';
import '../../domain/usecases/insert_maintenance_type_usecase.dart';
import '../../domain/usecases/update_maintenance_type_usecase.dart';
import '../../domain/usecases/delete_maintenance_type_usecase.dart';
import '../../domain/usecases/get_vehicle_settings_usecase.dart';
import '../../domain/usecases/update_vehicle_settings_usecase.dart';
import '../../domain/entities/vehicle_settings_entity.dart';
import '../../domain/usecases/extend_vehicle_maintenance_usecase.dart';
import '../../domain/entities/shop_entity.dart';
import '../../domain/usecases/get_all_shops_usecase.dart';
import '../../domain/usecases/insert_shop_usecase.dart';
import '../../domain/usecases/update_shop_usecase.dart';
import '../../domain/usecases/delete_shop_usecase.dart';

class VehicleProvider extends ChangeNotifier {
  final GetAllVehiclesUseCase getAllVehiclesUseCase;
  final InsertVehicleUseCase insertVehicleUseCase;
  final UpdateVehicleUseCase updateVehicleUseCase;
  final DeleteVehicleUseCase deleteVehicleUseCase;
  final UploadVehicleImageUseCase uploadVehicleImageUseCase;
  final UploadVehicleDocumentUseCase uploadVehicleDocumentUseCase;

  final GetAllVehicleMakesUseCase getAllVehicleMakesUseCase;
  final InsertVehicleMakeUseCase insertVehicleMakeUseCase;
  final UpdateVehicleMakeUseCase updateVehicleMakeUseCase;
  final DeleteVehicleMakeUseCase deleteVehicleMakeUseCase;

  final GetAllMaintenanceTypesUseCase getAllMaintenanceTypesUseCase;
  final InsertMaintenanceTypeUseCase insertMaintenanceTypeUseCase;
  final UpdateMaintenanceTypeUseCase updateMaintenanceTypeUseCase;
  final DeleteMaintenanceTypeUseCase deleteMaintenanceTypeUseCase;

  final GetAllShopsUseCase getAllShopsUseCase;
  final InsertShopUseCase insertShopUseCase;
  final UpdateShopUseCase updateShopUseCase;
  final DeleteShopUseCase deleteShopUseCase;

  final GetVehicleSettingsUseCase getVehicleSettingsUseCase;
  final UpdateVehicleSettingsUseCase updateVehicleSettingsUseCase;
  final ExtendVehicleMaintenanceUseCase extendVehicleMaintenanceUseCase;
  final ModifyVehicleUseCase modifyVehicleUseCase;

  List<VehicleEntity> _vehicles = [];
  List<VehicleMakeEntity> _vehicleMakes = [];
  List<MaintenanceTypeEntity> _maintenanceTypes = [];
  bool _maintenanceTypesLoaded = false;
  Future<void>? _maintenanceTypesFetch;
  List<ShopEntity> _shops = [];
  VehicleSettingsEntity? _settings;
  bool _isLoading = false;
  String? _errorMessage;

  VehicleProvider({
    required this.getAllVehiclesUseCase,
    required this.insertVehicleUseCase,
    required this.updateVehicleUseCase,
    required this.deleteVehicleUseCase,
    required this.uploadVehicleImageUseCase,
    required this.uploadVehicleDocumentUseCase,
    required this.getAllVehicleMakesUseCase,
    required this.insertVehicleMakeUseCase,
    required this.updateVehicleMakeUseCase,
    required this.deleteVehicleMakeUseCase,
    required this.getAllMaintenanceTypesUseCase,
    required this.insertMaintenanceTypeUseCase,
    required this.updateMaintenanceTypeUseCase,
    required this.deleteMaintenanceTypeUseCase,
    required this.getAllShopsUseCase,
    required this.insertShopUseCase,
    required this.updateShopUseCase,
    required this.deleteShopUseCase,
    required this.getVehicleSettingsUseCase,
    required this.updateVehicleSettingsUseCase,
    required this.extendVehicleMaintenanceUseCase,
    required this.modifyVehicleUseCase,
  });

  List<VehicleEntity> get vehicles => _vehicles;
  List<VehicleMakeEntity> get vehicleMakes => _vehicleMakes;
  List<MaintenanceTypeEntity> get maintenanceTypes => _maintenanceTypes;
  List<ShopEntity> get shops => _shops;
  VehicleSettingsEntity? get settings => _settings;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;


  // ======================
  // Vehicle Methods
  // ======================

  Future<void> fetchAllVehicles() async {
    _setLoading(true);
    try {
      _vehicles = await getAllVehiclesUseCase();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to fetch vehicles: \$e';
      debugPrint(_errorMessage);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> addVehicle(VehicleEntity vehicle) async {
    _setLoading(true);
    try {
      await insertVehicleUseCase(vehicle);
      await fetchAllVehicles();
    } catch (e) {
      _errorMessage = 'Failed to add vehicle: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  Future<void> updateVehicle(VehicleEntity vehicle) async {
    _setLoading(true);
    try {
      await updateVehicleUseCase(vehicle);
      _cacheSaved(vehicle);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to update vehicle: $e';
      debugPrint(_errorMessage);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  /// Syncs an already-persisted vehicle into the in-memory list.
  ///
  /// Used by [OdometerProvider], which owns odometer writes and has already
  /// saved the vehicle by the time it calls this. Purely a cache refresh, so it
  /// performs no I/O of its own.
  void applyVehicleLocally(VehicleEntity vehicle) {
    _cacheSaved(vehicle);
    notifyListeners();
  }

  /// Applies [change] to the vehicle as currently stored and saves only what
  /// it changed. Use this for maintenance: [updateVehicle] saves the page's
  /// copy, which may predate records other users added.
  Future<VehicleEntity> modifyVehicle(
    String vehicleId,
    VehicleEntity Function(VehicleEntity latest) change,
  ) async {
    _setLoading(true);
    try {
      final saved = await modifyVehicleUseCase(vehicleId, change);
      _cacheLatest(saved);
      _errorMessage = null;
      return saved;
    } catch (e) {
      _errorMessage = 'Failed to update vehicle: $e';
      debugPrint(_errorMessage);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  /// Caches a vehicle saved through [updateVehicle]. That save does not write
  /// maintenance, so the cached maintenance is kept rather than replaced by
  /// whatever copy the caller held.
  void _cacheSaved(VehicleEntity vehicle) {
    final index = _vehicles.indexWhere((v) => v.id == vehicle.id);
    if (index == -1) return;
    final cached = _vehicles[index];
    _vehicles[index] = vehicle.copyWith(
      maintenance: cached.maintenance,
      maintenanceHistory: cached.maintenanceHistory,
    );
  }

  /// Caches a vehicle read back from storage, in full.
  void _cacheLatest(VehicleEntity vehicle) {
    final index = _vehicles.indexWhere((v) => v.id == vehicle.id);
    if (index != -1) _vehicles[index] = vehicle;
  }

  /// Direct odometer writes are no longer allowed from here.
  ///
  /// `currentOdometer` is a derived cache of the latest accepted reading in the
  /// odometer log, not a field to be set. Writing it directly is exactly how a
  /// mistyped value used to become unrecoverable truth: it overwrote the
  /// previous reading, left no series to detect the anomaly against, and fed
  /// straight into the maintenance alert maths.
  ///
  /// Record readings through `OdometerProvider.record` (or
  /// [OdometerEntryDialog]) so they are validated, attributed and auditable.
  @Deprecated(
    'Use OdometerProvider.record / OdometerEntryDialog. '
    'currentOdometer is derived from the odometer reading log.',
  )
  Future<void> updateVehicleOdometer(String vehicleId, int newMileage) async {
    throw UnsupportedError(
      'Odometer values must be recorded through OdometerProvider.record so '
      'they are validated against the vehicle history and kept auditable. '
      'See OdometerEntryDialog.show().',
    );
  }

  Future<void> deleteVehicle(String id) async {
    _setLoading(true);
    try {
      await deleteVehicleUseCase(id);
      _vehicles.removeWhere((v) => v.id == id);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to delete vehicle: $e';
      debugPrint(_errorMessage);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> deleteMaintenanceRecord(
    VehicleEntity vehicle,
    MaintenanceRecord record,
  ) async {
    _setLoading(true);
    try {
      // Removed from the stored copy, not from [vehicle]: a page loaded
      // earlier would otherwise write back its old list and lose records
      // added since.
      final saved = await modifyVehicleUseCase(
        vehicle.id,
        (latest) => _withoutMaintenanceRecord(latest, record),
      );
      _cacheLatest(saved);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to delete maintenance record: $e';
      debugPrint(_errorMessage);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  VehicleEntity _withoutMaintenanceRecord(
    VehicleEntity vehicle,
    MaintenanceRecord record,
  ) {
    if (!(vehicle.maintenanceHistory ?? const []).contains(record)) {
      throw StateError(
        'This maintenance record was changed or removed by someone else. '
        'Refresh the page and try again.',
      );
    }

    final List<MaintenanceRecord> updatedHistory = List.from(
      vehicle.maintenanceHistory ?? [],
    );
    
    VehicleMaintenance? updatedMaintenance = vehicle.maintenance;
    bool isAuditRecord = record.serviceType?.startsWith('Extension:') ?? false;

    if (isAuditRecord) {
      String category = record.serviceType!.replaceAll('Extension:', '').trim();
      
      // Find the most recent actual record for this category
      int actualIndex = updatedHistory.lastIndexWhere((r) => 
          r.serviceType != null &&
          _isMatchingCategory(r.serviceType!, category) &&
          !r.serviceType!.startsWith('Extension:')
      );

      if (actualIndex != -1) {
        var actualRecord = updatedHistory[actualIndex];
        if (actualRecord.isExtended == true && actualRecord.extendedMileage != null) {
          // Revert the extension: subtract the extended mileage from nextServiceMileage
          var revertedRecord = actualRecord.copyWith(
             nextServiceMileage: (actualRecord.nextServiceMileage ?? 0) - actualRecord.extendedMileage!,
             clearExtension: true,
          );
          updatedHistory[actualIndex] = revertedRecord;
          
          // Also update the typed maintenance field
          updatedMaintenance = _applyExtensionToTypedField(
            updatedMaintenance ?? const VehicleMaintenance(),
            category,
            revertedRecord,
          );
        }
      }
    }

    updatedHistory.remove(record);

    return vehicle.copyWith(
      maintenanceHistory: updatedHistory,
      maintenance: updatedMaintenance,
    );
  }

  Future<void> deleteVehicleDocument(
    VehicleEntity vehicle,
    String documentType,
  ) async {
    _setLoading(true);
    try {
      VehicleEntity updatedVehicle;
      if (documentType == 'Insurance') {
        updatedVehicle = vehicle.copyWith(clearInsurance: true);
      } else if (documentType == 'Isthimara') {
        updatedVehicle = vehicle.copyWith(clearRegistration: true);
      } else if (documentType == 'Fahas') {
        updatedVehicle = vehicle.copyWith(clearFahas: true);
      } else if (documentType == 'Bahrain Insurance') {
        updatedVehicle = vehicle.copyWith(clearBahrainInsurance: true);
      } else {
        throw Exception('Unknown document type: $documentType');
      }

      await updateVehicleUseCase(updatedVehicle);
      _cacheSaved(updatedVehicle);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to delete document: $e';
      debugPrint(_errorMessage);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> deleteTafweed(VehicleEntity vehicle, TafweedRecord record) async {
    _setLoading(true);
    try {
      final List<TafweedRecord> updatedTafweeds = List.from(vehicle.tafweeds ?? []);
      updatedTafweeds.remove(record);

      final List<TafweedRecord> updatedHistory = List.from(vehicle.tafweedHistory ?? []);
      updatedHistory.removeWhere((t) => t.driverId == record.driverId && t.issuedDate == record.issuedDate);

      final updatedVehicle = vehicle.copyWith(
        tafweeds: updatedTafweeds,
        tafweedHistory: updatedHistory,
      );

      await updateVehicleUseCase(updatedVehicle);
      _cacheSaved(updatedVehicle);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to delete Tafweed record: $e';
      debugPrint(_errorMessage);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<String> uploadVehicleImage(XFile image, String vehicleId) async {
    _setLoading(true);
    try {
      final url = await uploadVehicleImageUseCase(image, vehicleId);
      _setLoading(false);
      return url;
    } catch (e) {
      _errorMessage = 'Failed to upload image: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  Future<String> uploadVehicleDocument(
    XFile file,
    String vehicleId,
    String docType,
  ) async {
    _setLoading(true);
    try {
      final url = await uploadVehicleDocumentUseCase(file, vehicleId, docType);
      _setLoading(false);
      return url;
    } catch (e) {
      _errorMessage = 'Failed to upload document: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  // ======================
  // Vehicle Make Methods
  // ======================

  Future<void> fetchAllVehicleMakes() async {
    _setLoading(true);
    try {
      _vehicleMakes = await getAllVehicleMakesUseCase();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to fetch vehicle makes: \$e';
      debugPrint(_errorMessage);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> addVehicleMake(VehicleMakeEntity make) async {
    _setLoading(true);
    try {
      await insertVehicleMakeUseCase(make);
      await fetchAllVehicleMakes();
    } catch (e) {
      _errorMessage = 'Failed to add vehicle make: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  Future<void> updateVehicleMake(VehicleMakeEntity make) async {
    _setLoading(true);
    try {
      await updateVehicleMakeUseCase(make);
      await fetchAllVehicleMakes();
    } catch (e) {
      _errorMessage = 'Failed to update vehicle make: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  /// Checks whether the vehicle make with the given [id] is currently
  /// being used by any vehicle in the fleet.
  ///
  /// Returns `true` if at least one vehicle references this make name.
  bool isVehicleMakeInUse(String id) {
    final make = _vehicleMakes.cast<VehicleMakeEntity?>().firstWhere(
      (m) => m!.id == id,
      orElse: () => null,
    );
    if (make == null) return false;

    return _vehicles.any(
      (v) => v.make.toLowerCase() == make.name.toLowerCase(),
    );
  }

  Future<void> deleteVehicleMake(String id) async {
    // Guard: prevent deletion if the make is in use by any vehicle.
    if (isVehicleMakeInUse(id)) {
      throw Exception(
        'This vehicle make cannot be deleted because it is already in use.',
      );
    }

    _setLoading(true);
    try {
      await deleteVehicleMakeUseCase(id);
      await fetchAllVehicleMakes();
    } catch (e) {
      _errorMessage = 'Failed to delete vehicle make: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  // ======================
  // Maintenance Type Methods
  // ======================

  /// Loads the maintenance types once per session; later calls join a load
  /// already in flight or return straight away. Edits made on the master
  /// screen refresh the list through [fetchAllMaintenanceTypes].
  Future<void> ensureMaintenanceTypesLoaded() {
    if (_maintenanceTypesLoaded) return Future.value();
    return _maintenanceTypesFetch ??= fetchAllMaintenanceTypes().whenComplete(
      () => _maintenanceTypesFetch = null,
    );
  }

  Future<void> fetchAllMaintenanceTypes() async {
    _setLoading(true);
    try {
      _maintenanceTypes = await getAllMaintenanceTypesUseCase();
      _maintenanceTypesLoaded = true;
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to fetch maintenance types: \$e';
      debugPrint(_errorMessage);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> addMaintenanceType(MaintenanceTypeEntity type) async {
    _setLoading(true);
    try {
      await insertMaintenanceTypeUseCase(type);
      await fetchAllMaintenanceTypes();
    } catch (e) {
      _errorMessage = 'Failed to add maintenance type: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  Future<void> updateMaintenanceType(MaintenanceTypeEntity type) async {
    _setLoading(true);
    try {
      await updateMaintenanceTypeUseCase(type);
      await fetchAllMaintenanceTypes();
      // A rename also renames the vehicles' records of this type
      await fetchAllVehicles();
    } catch (e) {
      _errorMessage = 'Failed to update maintenance type: \$e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  Future<void> deleteMaintenanceType(String id) async {
    _setLoading(true);
    try {
      await deleteMaintenanceTypeUseCase(id);
      await fetchAllMaintenanceTypes();
    } catch (e) {
      _errorMessage = 'Failed to delete maintenance type: \$e';
      debugPrint(_errorMessage);
      _errorMessage = 'Failed to delete maintenance type: $e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  // ======================
  // Shop Methods
  // ======================

  Future<void> fetchAllShops() async {
    _setLoading(true);
    try {
      _shops = await getAllShopsUseCase();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to fetch shops: $e';
      debugPrint(_errorMessage);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> addShop(ShopEntity shop) async {
    _setLoading(true);
    try {
      await insertShopUseCase(shop);
      await fetchAllShops();
    } catch (e) {
      _errorMessage = 'Failed to add shop: $e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  Future<void> updateShop(ShopEntity shop) async {
    _setLoading(true);
    try {
      await updateShopUseCase(shop);
      await fetchAllShops();
    } catch (e) {
      _errorMessage = 'Failed to update shop: $e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  Future<void> deleteShop(String id) async {
    _setLoading(true);
    try {
      await deleteShopUseCase(id);
      await fetchAllShops();
    } catch (e) {
      _errorMessage = 'Failed to delete shop: $e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  // ======================
  // Settings Methods
  // ======================


  Future<void> fetchVehicleSettings() async {
    _setLoading(true);
    try {
      _settings = await getVehicleSettingsUseCase();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to fetch settings: $e';
      debugPrint(_errorMessage);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> updateVehicleSettings(VehicleSettingsEntity settings) async {
    _setLoading(true);
    try {
      await updateVehicleSettingsUseCase(settings);
      _settings = settings;
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to update settings: $e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> extendVehicleMaintenance({
    required VehicleEntity vehicle,
    required String category,
    int extensionKm = 0,
    DateTime? extensionDate,
    required String reason,
    String? performedBy,
    int? baseOdometer,
    String? driverId,
    String? driverName,
  }) async {
    _setLoading(true);
    try {
      await extendVehicleMaintenanceUseCase(
        vehicle: vehicle,
        category: category,
        extensionKm: extensionKm,
        extensionDate: extensionDate,
        reason: reason,
        performedBy: performedBy,
        baseOdometer: baseOdometer,
        driverId: driverId,
        driverName: driverName,
      );
      await fetchAllVehicles();
    } catch (e) {
      _errorMessage = 'Failed to extend maintenance: $e';
      debugPrint(_errorMessage);
      _setLoading(false);
      rethrow;
    }
  }

  bool _isMatchingCategory(String serviceType, String category) {
    final s = serviceType.toLowerCase().trim();
    final c = category.toLowerCase().trim();
    if (s == c) return true;
    
    // Normalize engine oil variants
    final engineOilKeywords = ['engine oil', 'engine oil change', 'oil filter', 'engine oil & filter', 'engine_oil'];
    if (engineOilKeywords.contains(s) && engineOilKeywords.contains(c)) {
      return true;
    }
    
    // Normalize space vs underscore differences
    return s.replaceAll(' ', '_') == c.replaceAll(' ', '_');
  }

  VehicleMaintenance _applyExtensionToTypedField(
    VehicleMaintenance m,
    String category,
    MaintenanceRecord updatedRecord,
  ) {
    final norm = category.toLowerCase().trim();
    if (norm == 'engine oil' || norm == 'engine oil change' || norm == 'engine_oil' || norm.contains('engine oil') || norm == 'engine oil & filter') {
      return m.copyWith(engineOil: updatedRecord);
    }
    if (norm == 'gear oil' || norm == 'gear_oil') {
      return m.copyWith(gearOil: updatedRecord);
    }
    if (norm == 'housing oil' || norm == 'housing_oil') {
      return m.copyWith(housingOil: updatedRecord);
    }
    if (norm == 'tyre change' || norm == 'tyre_change') {
      return m.copyWith(tyreChange: updatedRecord);
    }
    if (norm == 'battery change' || norm == 'battery_change') {
      return m.copyWith(batteryChange: updatedRecord);
    }
    if (norm == 'brake pads' || norm == 'brake_pads') {
      return m.copyWith(brakePads: updatedRecord);
    }
    if (norm == 'air filter' || norm == 'air_filter') {
      return m.copyWith(airFilter: updatedRecord);
    }
    if (norm == 'ac service' || norm == 'ac_service') {
      return m.copyWith(acService: updatedRecord);
    }
    if (norm == 'wheel alignment' || norm == 'wheel_alignment') {
      return m.copyWith(wheelAlignment: updatedRecord);
    }
    if (norm == 'spark plugs' || norm == 'spark_plugs') {
      return m.copyWith(sparkPlugs: updatedRecord);
    }
    if (norm == 'coolant flush' || norm == 'coolant_flush') {
      return m.copyWith(coolantFlush: updatedRecord);
    }
    if (norm == 'wiper blades' || norm == 'wiper_blades') {
      return m.copyWith(wiperBlades: updatedRecord);
    }
    if (norm == 'timing belt' || norm == 'timing_belt') {
      return m.copyWith(timingBelt: updatedRecord);
    }
    if (norm == 'transmission fluid' || norm == 'transmission_fluid') {
      return m.copyWith(transmissionFluid: updatedRecord);
    }
    if (norm == 'brake fluid' || norm == 'brake_fluid') {
      return m.copyWith(brakeFluid: updatedRecord);
    }
    if (norm == 'fuel filter' || norm == 'fuel_filter') {
      return m.copyWith(fuelFilter: updatedRecord);
    }
    return m;
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
