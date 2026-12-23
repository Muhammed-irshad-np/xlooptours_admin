import 'dart:convert';

import '../../domain/entities/vehicle_documents.dart';
import '../../domain/entities/vehicle_entity.dart';

class VehicleModel extends VehicleEntity {
  const VehicleModel({
    required super.id,
    required super.make,
    required super.model,
    required super.year,
    required super.color,
    required super.plateNumber,
    required super.type,
    super.imageUrl,
    super.isActive = true,
    super.insurance,
    super.bahrainInsurance,
    super.registration,
    super.fahas,
    super.maintenance,
    super.tafweeds,
    super.tafweedHistory,
    super.vinNumber,
    super.engineNumber,
    super.fuelType,
    super.transmission,
    super.purchaseDate,
    super.purchasePrice,
    super.purchaseOdometer,
    super.currentOdometer,
    super.lastOdometerUpdateDate,
    super.gvwr,
    super.tireSize,
    super.department,
    super.status,
    super.maintenanceHistory,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'make': make,
      'model': model,
      'year': year,
      'color': color,
      'plateNumber': plateNumber,
      'type': type,
      'imageUrl': imageUrl,
      'isActive': isActive,
      'insurance': insurance != null ? _documentToJson(insurance!) : null,
      'bahrainInsurance': bahrainInsurance != null ? _documentToJson(bahrainInsurance!) : null,
      'registration': registration != null
          ? _documentToJson(registration!)
          : null,
      'fahas': fahas != null ? _documentToJson(fahas!) : null,
      'maintenance': maintenance != null
          ? _maintenanceToJson(maintenance!)
          : null,
      'tafweeds': tafweeds?.map((e) => _tafweedRecordToJson(e)).toList(),
      'tafweedHistory': tafweedHistory?.map((e) => _tafweedRecordToJson(e)).toList(),
      'vinNumber': vinNumber,
      'engineNumber': engineNumber,
      'fuelType': fuelType,
      'transmission': transmission,
      'purchaseDate': purchaseDate?.toIso8601String(),
      'purchasePrice': purchasePrice,
      'purchaseOdometer': purchaseOdometer,
      'currentOdometer': currentOdometer,
      'lastOdometerUpdateDate': lastOdometerUpdateDate?.toIso8601String(),
      'gvwr': gvwr,
      'tireSize': tireSize,
      'department': department,
      'status': status,
      'maintenanceHistory': maintenanceHistory
          ?.map((e) => _recordToJson(e))
          .toList(),
    };
  }

  static Map<String, dynamic> _documentToJson(VehicleDocument doc) {
    return {
      'expiryDate': doc.expiryDate.toIso8601String(),
      'attachmentUrl': doc.attachmentUrl,
      'notificationDays': doc.notificationDays,
    };
  }

  static Map<String, dynamic> _tafweedRecordToJson(TafweedRecord record) {
    return {
      'driverId': record.driverId,
      'issuedDate': record.issuedDate.toIso8601String(),
      'expiryDate': record.expiryDate.toIso8601String(),
      'attachmentUrl': record.attachmentUrl,
      'notificationDays': record.notificationDays,
    };
  }

  static Map<String, dynamic> _maintenanceToJson(VehicleMaintenance maint) {
    return {
      'engineOil': maint.engineOil != null
          ? _recordToJson(maint.engineOil!)
          : null,
      'gearOil': maint.gearOil != null ? _recordToJson(maint.gearOil!) : null,
      'housingOil': maint.housingOil != null
          ? _recordToJson(maint.housingOil!)
          : null,
      'tyreChange': maint.tyreChange != null
          ? _recordToJson(maint.tyreChange!)
          : null,
      'batteryChange': maint.batteryChange != null
          ? _recordToJson(maint.batteryChange!)
          : null,
      'brakePads': maint.brakePads != null
          ? _recordToJson(maint.brakePads!)
          : null,
      'airFilter': maint.airFilter != null
          ? _recordToJson(maint.airFilter!)
          : null,
      'acService': maint.acService != null
          ? _recordToJson(maint.acService!)
          : null,
      'wheelAlignment': maint.wheelAlignment != null
          ? _recordToJson(maint.wheelAlignment!)
          : null,
      'sparkPlugs': maint.sparkPlugs != null
          ? _recordToJson(maint.sparkPlugs!)
          : null,
      'coolantFlush': maint.coolantFlush != null
          ? _recordToJson(maint.coolantFlush!)
          : null,
      'wiperBlades': maint.wiperBlades != null
          ? _recordToJson(maint.wiperBlades!)
          : null,
      'timingBelt': maint.timingBelt != null
          ? _recordToJson(maint.timingBelt!)
          : null,
      'transmissionFluid': maint.transmissionFluid != null
          ? _recordToJson(maint.transmissionFluid!)
          : null,
      'brakeFluid': maint.brakeFluid != null
          ? _recordToJson(maint.brakeFluid!)
          : null,
      'fuelFilter': maint.fuelFilter != null
          ? _recordToJson(maint.fuelFilter!)
          : null,
    };
  }

  static Map<String, dynamic> _recordToJson(MaintenanceRecord record) {
    return {
      'date': record.date.toIso8601String(),
      'mileage': record.mileage,
      'attachmentUrl': record.attachmentUrl ?? (record.attachmentUrls != null && record.attachmentUrls!.isNotEmpty ? record.attachmentUrls!.first : null),
      'attachmentUrls': record.attachmentUrls,
      'notificationDays': record.notificationDays,
      'cost': record.cost,
      'partsCost': record.partsCost,
      'laborCost': record.laborCost,
      'serviceProvider': record.serviceProvider,
      'workOrderNumber': record.workOrderNumber,
      'serviceType': record.serviceType,
      'partsReplaced': record.partsReplaced,
      'notes': record.notes,
      'nextServiceMileage': record.nextServiceMileage,
      'nextServiceDate': record.nextServiceDate?.toIso8601String(),
      'isFollowUpRequired': record.isFollowUpRequired,
      'followUpReason': record.followUpReason,
      'isFollowUpCompleted': record.isFollowUpCompleted,
      'extendedMileage': record.extendedMileage,
      'extendedDate': record.extendedDate?.toIso8601String(),
      'extensionReason': record.extensionReason,
      'isExtended': record.isExtended,
      'followUpIntervalKm': record.followUpIntervalKm,
      'followUpTimesCount': record.followUpTimesCount,
      'followUpCompletions': record.followUpCompletions?.map((c) => {
        'date': c.date.toIso8601String(),
        'mileage': c.mileage,
        'cost': c.cost,
        'notes': c.notes,
        'attachmentUrl': c.attachmentUrl,
        'attachmentUrls': c.attachmentUrls,
        'performedBy': c.performedBy,
        if (c.driverId != null) 'driverId': c.driverId,
        if (c.driverName != null) 'driverName': c.driverName,
      }).toList(),
      'performedBy': record.performedBy,
      if (record.driverId != null) 'driverId': record.driverId,
      if (record.driverName != null) 'driverName': record.driverName,
      if (record.alertId != null) 'alertId': record.alertId,
      if (record.closesAlertId != null) 'closesAlertId': record.closesAlertId,
    };
  }

  factory VehicleModel.fromJson(Map<String, dynamic> json) {
    return VehicleModel(
      id: json['id'] as String,
      make: json['make'] as String,
      model: json['model'] as String,
      year: json['year'] as int,
      color: json['color'] as String,
      plateNumber: json['plateNumber'] as String,
      type: json['type'] as String,
      imageUrl: json['imageUrl'] as String?,
      isActive: json['isActive'] as bool? ?? true,
      insurance: json['insurance'] != null
          ? _documentFromJson(json['insurance'] as Map<String, dynamic>)
          : null,
      bahrainInsurance: json['bahrainInsurance'] != null
          ? _documentFromJson(json['bahrainInsurance'] as Map<String, dynamic>)
          : null,
      registration: json['registration'] != null
          ? _documentFromJson(json['registration'] as Map<String, dynamic>)
          : null,
      fahas: json['fahas'] != null
          ? _documentFromJson(json['fahas'] as Map<String, dynamic>)
          : null,
      maintenance: json['maintenance'] != null
          ? _maintenanceFromJson(json['maintenance'] as Map<String, dynamic>)
          : null,
      tafweeds: json['tafweeds'] != null
          ? (json['tafweeds'] as List)
                .map((e) => _tafweedRecordFromJson(e as Map<String, dynamic>))
                .toList()
          : null,
      tafweedHistory: json['tafweedHistory'] != null
          ? (json['tafweedHistory'] as List)
                .map((e) => _tafweedRecordFromJson(e as Map<String, dynamic>))
                .toList()
          : null,
      vinNumber: json['vinNumber'] as String?,
      engineNumber: json['engineNumber'] as String?,
      fuelType: json['fuelType'] as String?,
      transmission: json['transmission'] as String?,
      purchaseDate: json['purchaseDate'] != null
          ? DateTime.parse(json['purchaseDate'] as String)
          : null,
      purchasePrice: (json['purchasePrice'] as num?)?.toDouble(),
      purchaseOdometer: json['purchaseOdometer'] as int?,
      currentOdometer: json['currentOdometer'] as int?,
      lastOdometerUpdateDate: json['lastOdometerUpdateDate'] != null
          ? DateTime.parse(json['lastOdometerUpdateDate'] as String)
          : null,
      gvwr: json['gvwr'] as String?,
      tireSize: json['tireSize'] as String?,
      department: json['department'] as String?,
      status: json['status'] as String?,
      maintenanceHistory: json['maintenanceHistory'] != null
          ? (json['maintenanceHistory'] as List)
                .map((e) => _recordFromJson(e as Map<String, dynamic>))
                .toList()
          : null,
    );
  }

  static VehicleDocument _documentFromJson(Map<String, dynamic> json) {
    return VehicleDocument(
      expiryDate: DateTime.parse(json['expiryDate'] as String),
      attachmentUrl: json['attachmentUrl'] as String?,
      notificationDays: json['notificationDays'] as int?,
    );
  }

  static TafweedRecord _tafweedRecordFromJson(Map<String, dynamic> json) {
    // `issuedDate` may be absent on legacy records — fall back to expiryDate.
    final expiryDate = DateTime.parse(json['expiryDate'] as String);
    return TafweedRecord(
      driverId: json['driverId'] as String,
      issuedDate: json['issuedDate'] != null
          ? DateTime.parse(json['issuedDate'] as String)
          : expiryDate,
      expiryDate: expiryDate,
      attachmentUrl: json['attachmentUrl'] as String?,
      notificationDays: json['notificationDays'] as int?,
    );
  }

  static VehicleMaintenance _maintenanceFromJson(Map<String, dynamic> json) {
    return VehicleMaintenance(
      engineOil: json['engineOil'] != null
          ? _recordFromJson(json['engineOil'] as Map<String, dynamic>)
          : null,
      gearOil: json['gearOil'] != null
          ? _recordFromJson(json['gearOil'] as Map<String, dynamic>)
          : null,
      housingOil: json['housingOil'] != null
          ? _recordFromJson(json['housingOil'] as Map<String, dynamic>)
          : null,
      tyreChange: json['tyreChange'] != null
          ? _recordFromJson(json['tyreChange'] as Map<String, dynamic>)
          : null,
      batteryChange: json['batteryChange'] != null
          ? _recordFromJson(json['batteryChange'] as Map<String, dynamic>)
          : null,
      brakePads: json['brakePads'] != null
          ? _recordFromJson(json['brakePads'] as Map<String, dynamic>)
          : null,
      airFilter: json['airFilter'] != null
          ? _recordFromJson(json['airFilter'] as Map<String, dynamic>)
          : null,
      acService: json['acService'] != null
          ? _recordFromJson(json['acService'] as Map<String, dynamic>)
          : null,
      wheelAlignment: json['wheelAlignment'] != null
          ? _recordFromJson(json['wheelAlignment'] as Map<String, dynamic>)
          : null,
      sparkPlugs: json['sparkPlugs'] != null
          ? _recordFromJson(json['sparkPlugs'] as Map<String, dynamic>)
          : null,
      coolantFlush: json['coolantFlush'] != null
          ? _recordFromJson(json['coolantFlush'] as Map<String, dynamic>)
          : null,
      wiperBlades: json['wiperBlades'] != null
          ? _recordFromJson(json['wiperBlades'] as Map<String, dynamic>)
          : null,
      timingBelt: json['timingBelt'] != null
          ? _recordFromJson(json['timingBelt'] as Map<String, dynamic>)
          : null,
      transmissionFluid: json['transmissionFluid'] != null
          ? _recordFromJson(json['transmissionFluid'] as Map<String, dynamic>)
          : null,
      brakeFluid: json['brakeFluid'] != null
          ? _recordFromJson(json['brakeFluid'] as Map<String, dynamic>)
          : null,
      fuelFilter: json['fuelFilter'] != null
          ? _recordFromJson(json['fuelFilter'] as Map<String, dynamic>)
          : null,
    );
  }

  static MaintenanceRecord _recordFromJson(Map<String, dynamic> json) {
    final List<dynamic>? urlsJson = json['attachmentUrls'] as List<dynamic>?;
    final List<String>? attachmentUrls = urlsJson?.map((e) => e as String).toList() ??
        (json['attachmentUrl'] != null ? [json['attachmentUrl'] as String] : null);

    final List<dynamic>? completionsJson = json['followUpCompletions'] as List<dynamic>?;
    final List<FollowUpCompletion>? completions = completionsJson?.map((c) {
      final Map<String, dynamic> cMap = c as Map<String, dynamic>;
      final List<dynamic>? urls = cMap['attachmentUrls'] as List<dynamic>?;
      return FollowUpCompletion(
        date: DateTime.parse(cMap['date'] as String),
        mileage: cMap['mileage'] as int,
        cost: (cMap['cost'] as num).toDouble(),
        notes: cMap['notes'] as String?,
        attachmentUrl: cMap['attachmentUrl'] as String?,
        attachmentUrls: urls?.map((e) => e as String).toList(),
        performedBy: cMap['performedBy'] as String?,
        driverId: cMap['driverId'] as String?,
        driverName: cMap['driverName'] as String?,
      );
    }).toList();

    return MaintenanceRecord(
      date: DateTime.parse(json['date'] as String),
      mileage: json['mileage'] as int,
      attachmentUrl: json['attachmentUrl'] as String?,
      attachmentUrls: attachmentUrls,
      notificationDays: json['notificationDays'] as int?,
      cost: (json['cost'] as num?)?.toDouble(),
      partsCost: (json['partsCost'] as num?)?.toDouble(),
      laborCost: (json['laborCost'] as num?)?.toDouble(),
      serviceProvider: json['serviceProvider'] as String?,
      workOrderNumber: json['workOrderNumber'] as String?,
      serviceType: json['serviceType'] as String?,
      partsReplaced: json['partsReplaced'] as String?,
      notes: json['notes'] as String?,
      nextServiceMileage: json['nextServiceMileage'] as int?,
      nextServiceDate: json['nextServiceDate'] != null
          ? DateTime.parse(json['nextServiceDate'] as String)
          : null,
      isFollowUpRequired: json['isFollowUpRequired'] as bool?,
      followUpReason: json['followUpReason'] as String?,
      isFollowUpCompleted: json['isFollowUpCompleted'] as bool?,
      extendedMileage: json['extendedMileage'] as int?,
      extendedDate: json['extendedDate'] != null
          ? DateTime.parse(json['extendedDate'] as String)
          : null,
      extensionReason: json['extensionReason'] as String?,
      isExtended: json['isExtended'] as bool?,
      followUpIntervalKm: json['followUpIntervalKm'] as int?,
      followUpTimesCount: json['followUpTimesCount'] as int?,
      followUpCompletions: completions,
      performedBy: json['performedBy'] as String?,
      driverId: json['driverId'] as String?,
      driverName: json['driverName'] as String?,
      alertId: json['alertId'] as String?,
      closesAlertId: json['closesAlertId'] as String?,
    );
  }

  factory VehicleModel.fromEntity(VehicleEntity entity) {
    return VehicleModel(
      id: entity.id,
      make: entity.make,
      model: entity.model,
      year: entity.year,
      color: entity.color,
      plateNumber: entity.plateNumber,
      type: entity.type,
      imageUrl: entity.imageUrl,
      isActive: entity.isActive,
      insurance: entity.insurance,
      bahrainInsurance: entity.bahrainInsurance,
      registration: entity.registration,
      fahas: entity.fahas,
      maintenance: entity.maintenance,
      tafweeds: entity.tafweeds,
      tafweedHistory: entity.tafweedHistory,
      vinNumber: entity.vinNumber,
      engineNumber: entity.engineNumber,
      fuelType: entity.fuelType,
      transmission: entity.transmission,
      purchaseDate: entity.purchaseDate,
      purchasePrice: entity.purchasePrice,
      purchaseOdometer: entity.purchaseOdometer,
      currentOdometer: entity.currentOdometer,
      lastOdometerUpdateDate: entity.lastOdometerUpdateDate,
      gvwr: entity.gvwr,
      tireSize: entity.tireSize,
      department: entity.department,
      status: entity.status,
      maintenanceHistory: entity.maintenanceHistory,
    );
  }

  @override
  VehicleModel copyWith({
    String? id,
    String? make,
    String? model,
    int? year,
    String? color,
    String? plateNumber,
    String? type,
    String? imageUrl,
    bool? isActive,
    VehicleDocument? insurance,
    VehicleDocument? bahrainInsurance,
    VehicleDocument? registration,
    VehicleDocument? fahas,
    VehicleMaintenance? maintenance,
    List<TafweedRecord>? tafweeds,
    List<TafweedRecord>? tafweedHistory,
    String? vinNumber,
    String? engineNumber,
    String? fuelType,
    String? transmission,
    DateTime? purchaseDate,
    double? purchasePrice,
    int? purchaseOdometer,
    int? currentOdometer,
    DateTime? lastOdometerUpdateDate,
    String? gvwr,
    String? tireSize,
    String? department,
    String? status,
    List<MaintenanceRecord>? maintenanceHistory,
    bool clearInsurance = false,
    bool clearBahrainInsurance = false,
    bool clearRegistration = false,
    bool clearFahas = false,
    bool clearPurchaseDate = false,
    bool clearVinNumber = false,
    bool clearEngineNumber = false,
    bool clearPurchasePrice = false,
    bool clearPurchaseOdometer = false,
    bool clearGvwr = false,
    bool clearTireSize = false,
    bool clearDepartment = false,
  }) {
    return VehicleModel(
      id: id ?? this.id,
      make: make ?? this.make,
      model: model ?? this.model,
      year: year ?? this.year,
      color: color ?? this.color,
      plateNumber: plateNumber ?? this.plateNumber,
      type: type ?? this.type,
      imageUrl: imageUrl ?? this.imageUrl,
      isActive: isActive ?? this.isActive,
      insurance: clearInsurance ? null : (insurance ?? this.insurance),
      bahrainInsurance: clearBahrainInsurance
          ? null
          : (bahrainInsurance ?? this.bahrainInsurance),
      registration: clearRegistration
          ? null
          : (registration ?? this.registration),
      fahas: clearFahas ? null : (fahas ?? this.fahas),
      maintenance: maintenance ?? this.maintenance,
      tafweeds: tafweeds ?? this.tafweeds,
      tafweedHistory: tafweedHistory ?? this.tafweedHistory,
      vinNumber: clearVinNumber ? null : (vinNumber ?? this.vinNumber),
      engineNumber: clearEngineNumber ? null : (engineNumber ?? this.engineNumber),
      fuelType: fuelType ?? this.fuelType,
      transmission: transmission ?? this.transmission,
      purchaseDate: clearPurchaseDate ? null : (purchaseDate ?? this.purchaseDate),
      purchasePrice: clearPurchasePrice ? null : (purchasePrice ?? this.purchasePrice),
      purchaseOdometer: clearPurchaseOdometer ? null : (purchaseOdometer ?? this.purchaseOdometer),
      currentOdometer: currentOdometer ?? this.currentOdometer,
      lastOdometerUpdateDate:
          lastOdometerUpdateDate ?? this.lastOdometerUpdateDate,
      gvwr: clearGvwr ? null : (gvwr ?? this.gvwr),
      tireSize: clearTireSize ? null : (tireSize ?? this.tireSize),
      department: clearDepartment ? null : (department ?? this.department),
      status: status ?? this.status,
      maintenanceHistory: maintenanceHistory ?? this.maintenanceHistory,
    );
  }
}

/// The fields of [after] that differ from [before], ready for a Firestore
/// `update`. Writing only these leaves everything else as stored.
Map<String, dynamic> vehicleChangePatch(
  VehicleEntity before,
  VehicleEntity after,
) {
  final from = VehicleModel.fromEntity(before).toJson();
  final to = VehicleModel.fromEntity(after).toJson();
  return {
    for (final key in to.keys)
      if (jsonEncode(from[key]) != jsonEncode(to[key])) key: to[key],
  };
}
