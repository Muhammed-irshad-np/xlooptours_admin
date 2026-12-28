import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:xloop_invoice/core/utils/upload_progress.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:xloop_invoice/features/vehicle/data/models/vehicle_settings_model.dart';

import '../../../../core/error/exceptions.dart';
import '../../../../core/utils/network_timeout.dart';
import '../../../../core/utils/online_write.dart';
import '../../domain/entities/maintenance_service_type.dart';
import '../../domain/entities/vehicle_entity.dart';
import '../../domain/entities/vehicle_in_use.dart';
import '../models/vehicle_model.dart';
import '../models/vehicle_make_model.dart';
import '../models/maintenance_type_model.dart';
import '../models/shop_model.dart';

abstract class VehicleRemoteDataSource {
  // Vehicle
  Future<List<VehicleModel>> getAllVehicles();
  Future<void> insertVehicle(VehicleModel vehicle);
  Future<void> updateVehicle(VehicleModel vehicle);

  /// Applies [change] to the vehicle as currently stored and saves only the
  /// fields it changed. Returns the vehicle as saved.
  Future<VehicleModel> modifyVehicle(
    String vehicleId,
    VehicleEntity Function(VehicleEntity latest) change,
  );
  Future<void> deleteVehicle(String id);
  Future<String> uploadVehicleImage(XFile image, String vehicleId);

  // Vehicle Make
  Future<List<VehicleMakeModel>> getAllVehicleMakes();
  Future<void> insertVehicleMake(VehicleMakeModel make);
  Future<void> updateVehicleMake(VehicleMakeModel make);
  Future<void> deleteVehicleMake(String id);

  // Maintenance Types
  Future<List<MaintenanceTypeModel>> getAllMaintenanceTypes();
  Future<void> insertMaintenanceType(MaintenanceTypeModel type);
  Future<void> updateMaintenanceType(MaintenanceTypeModel type);
  Future<void> deleteMaintenanceType(String id);

  // Shops
  Future<List<ShopModel>> getAllShops();
  Future<void> insertShop(ShopModel shop);
  Future<void> updateShop(ShopModel shop);
  Future<void> deleteShop(String id);

  /// Uploads a scanned document attachment to Firebase Storage.
  Future<String> uploadDocumentAttachment(
    XFile file,
    String vehicleId,
    String docType,
  );

  // Settings
  Future<VehicleSettingsModel> getVehicleSettings();
  Future<void> updateVehicleSettings(VehicleSettingsModel settings);
}

class VehicleRemoteDataSourceImpl implements VehicleRemoteDataSource {
  final FirebaseFirestore firestore;
  final FirebaseStorage storage;

  VehicleRemoteDataSourceImpl({required this.firestore, required this.storage});

  @override
  Future<List<VehicleModel>> getAllVehicles() async {
    final snapshot = await firestore.collection('vehicles').get();
    return snapshot.docs
        .map((doc) => VehicleModel.fromJson(doc.data()))
        .toList();
  }

  @override
  Future<void> insertVehicle(VehicleModel vehicle) async {
    final ref = firestore.collection('vehicles').doc(vehicle.id);
    await writeOnline(firestore, (txn) => txn.set(ref, vehicle.toJson()));
  }

  @override
  Future<void> updateVehicle(VehicleModel vehicle) async {
    final Map<String, dynamic> vehicleData = vehicle.toJson();

    // Note: We no longer remove null values here. This allows explicitly setting fields
    // to null in Firestore (e.g., when deleting a document attachment or clearing a field).
    // The VehicleModel.toJson() provides a full representation of the entity.

    // Maintenance is never written from here. The vehicle passed in is
    // whatever copy the page loaded, so writing its maintenance would wipe
    // records other users added since. Maintenance goes through
    // [modifyVehicle], which works on the stored copy.
    vehicleData.remove('maintenanceHistory');
    vehicleData.remove('maintenance');

    final ref = firestore.collection('vehicles').doc(vehicle.id);
    await writeOnline(firestore, (txn) => txn.update(ref, vehicleData));
  }

  @override
  Future<VehicleModel> modifyVehicle(
    String vehicleId,
    VehicleEntity Function(VehicleEntity latest) change,
  ) async {
    final ref = firestore.collection('vehicles').doc(vehicleId);
    // Errors thrown inside runTransaction reach Flutter web as a generic
    // "Dart exception thrown", so [change]'s own errors are carried out and
    // rethrown here to keep their message.
    Object? changeError;
    StackTrace? changeStack;

    final saved = await firestore.runTransaction((txn) async {
      final snap = await txn.get(ref);
      if (!snap.exists || snap.data() == null) {
        changeError = StateError('This vehicle no longer exists.');
        return null;
      }

      final latest = VehicleModel.fromJson(snap.data()!);
      final VehicleEntity changed;
      try {
        changed = change(latest);
      } catch (e, st) {
        changeError = e;
        changeStack = st;
        return null;
      }

      final patch = vehicleChangePatch(latest, changed);
      if (patch.isNotEmpty) txn.update(ref, patch);
      return VehicleModel.fromJson(VehicleModel.fromEntity(changed).toJson());
    });

    if (changeError != null) {
      Error.throwWithStackTrace(changeError!, changeStack ?? StackTrace.current);
    }
    return saved!;
  }

  @override
  Future<void> deleteVehicle(String id) async {
    final ref = firestore.collection('vehicles').doc(id);
    // Checked on the stored copy, in the same transaction as the delete: the
    // list a page loaded may be older than the vehicle's latest records.
    // Carried out and thrown here for the same reason as in [modifyVehicle].
    final reasons = await firestore.runTransaction((txn) async {
      final snap = await txn.get(ref);
      if (!snap.exists || snap.data() == null) return const <String>[];
      final reasons = VehicleModel.fromJson(snap.data()!).inUseReasons;
      if (reasons.isEmpty) txn.delete(ref);
      return reasons;
    });
    if (reasons.isNotEmpty) throw VehicleInUseException(reasons);
  }

  String _getMimeType(String ext) {
    switch (ext.toLowerCase().replaceAll('.', '')) {
      case 'pdf':
        return 'application/pdf';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'application/octet-stream';
    }
  }

  @override
  Future<String> uploadVehicleImage(XFile image, String vehicleId) async {
    final storageRef = storage
        .ref()
        .child('vehicle_images')
        .child('$vehicleId.jpg');

    final metadata = SettableMetadata(contentType: 'image/jpeg');

    if (kIsWeb) {
      await trackUpload(
        storageRef.putData(await image.readAsBytes(), metadata),
        label: 'vehicle image',
      );
    } else {
      await trackUpload(
        storageRef.putFile(File(image.path), metadata),
        label: 'vehicle image',
      );
    }

    return await storageRef.getDownloadURL();
  }

  @override
  Future<String> uploadDocumentAttachment(
    XFile file,
    String vehicleId,
    String docType,
  ) async {
    final ext = file.name.split('.').last.toLowerCase();
    final storageRef = storage
        .ref()
        .child('vehicle_documents')
        .child(vehicleId)
        .child('$docType.$ext');

    final metadata = SettableMetadata(contentType: _getMimeType(ext));

    if (kIsWeb) {
      await awaitUpload(
        storageRef.putData(await file.readAsBytes(), metadata),
        label: file.name,
      );
    } else {
      await awaitUpload(
        storageRef.putFile(File(file.path), metadata),
        label: file.name,
      );
    }

    return await storageRef.getDownloadURL().withNetworkTimeout();
  }

  @override
  Future<List<VehicleMakeModel>> getAllVehicleMakes() async {
    final snapshot = await firestore
        .collection('vehicle_makes')
        .orderBy('name')
        .get();
    return snapshot.docs
        .map((doc) => VehicleMakeModel.fromJson(doc.data()))
        .toList();
  }

  @override
  Future<void> insertVehicleMake(VehicleMakeModel make) async {
    await firestore.collection('vehicle_makes').doc(make.id).set(make.toJson());
  }

  @override
  Future<void> updateVehicleMake(VehicleMakeModel make) async {
    await firestore
        .collection('vehicle_makes')
        .doc(make.id)
        .update(make.toJson());
  }

  @override
  Future<void> deleteVehicleMake(String id) async {
    // Always ask the server: the list a page loaded may be older, or may have
    // failed to load and would make every make look unused.
    const server = GetOptions(source: Source.server);
    final makeRef = firestore.collection('vehicle_makes').doc(id);
    try {
      final make = await makeRef.get(server).withNetworkTimeout();
      final name = make.data()?['name'] as String? ?? '';
      final [vehicles, externalDrivers] = await Future.wait([
        firestore.collection('vehicles').get(server),
        // External drivers have their own vehicle, stored on the employee.
        firestore
            .collection('employees')
            .where('externalVehicle.make', isGreaterThan: '')
            .get(server),
      ]).withNetworkTimeout();
      final used = [
        for (final doc in vehicles.docs) doc.data()['make'],
        for (final doc in externalDrivers.docs)
          (doc.data()['externalVehicle'] as Map?)?['make'],
      ];
      if (used.any((m) => m is String && isSameVehicleMake(m, name))) {
        throw const VehicleMakeInUseException();
      }
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable') throw NetworkException();
      rethrow;
    }
    await writeOnline(firestore, (txn) => txn.delete(makeRef));
  }

  @override
  Future<List<MaintenanceTypeModel>> getAllMaintenanceTypes() async {
    final snapshot = await firestore
        .collection('maintenance_types')
        .orderBy('name')
        .get();
    return snapshot.docs
        .map(
          (doc) => MaintenanceTypeModel.fromJson(
            doc.data()..['documentId'] = doc.id,
          ),
        )
        .toList();
  }

  @override
  Future<void> insertMaintenanceType(MaintenanceTypeModel type) async {
    await firestore
        .collection('maintenance_types')
        .doc(type.id)
        .set(type.toJson());
  }

  /// Saves [type]. When its name changed, the vehicles' maintenance records
  /// that carry the old name are renamed in the same transaction, so the type
  /// keeps its history and alerts (records link to their type by name).
  @override
  Future<void> updateMaintenanceType(MaintenanceTypeModel type) async {
    final typeRef = firestore.collection('maintenance_types').doc(type.id);
    final newName = type.name.trim();

    final typesSnap = await firestore.collection('maintenance_types').get();
    final clash = typesSnap.docs.any(
      (d) =>
          d.id != type.id &&
          MaintenanceServiceType.matches(
            (d.data()['name'] as String?) ?? '',
            newName,
          ),
    );
    if (clash) {
      throw StateError('A maintenance type named "$newName" already exists.');
    }

    // Vehicles that may hold records of this type. Re-read and re-checked
    // inside the transaction, so records added meanwhile are renamed too.
    final vehiclesSnap = await firestore.collection('vehicles').get();
    final candidateIds = vehiclesSnap.docs
        .where((d) {
          final history = d.data()['maintenanceHistory'];
          return history is List && history.isNotEmpty;
        })
        .map((d) => d.id)
        .toList();

    // Errors thrown inside runTransaction reach Flutter web as a generic
    // "Dart exception thrown", so they are carried out and rethrown here.
    Object? txnError;
    await firestore.runTransaction((txn) async {
      final typeSnap = await txn.get(typeRef);
      if (!typeSnap.exists) {
        txnError = StateError('This maintenance type no longer exists.');
        return;
      }
      final oldName = ((typeSnap.data()?['name'] as String?) ?? '').trim();

      final vehicleSnaps = <DocumentSnapshot<Map<String, dynamic>>>[];
      if (oldName.isNotEmpty && oldName != newName) {
        for (final id in candidateIds) {
          vehicleSnaps.add(
            await txn.get(firestore.collection('vehicles').doc(id)),
          );
        }
      }

      for (final snap in vehicleSnaps) {
        final renamed = MaintenanceServiceType.renameInHistory(
          snap.data()?['maintenanceHistory'] as List<dynamic>?,
          oldName,
          newName,
        );
        if (renamed != null) {
          txn.update(snap.reference, {'maintenanceHistory': renamed});
        }
      }
      txn.update(typeRef, type.toJson());
    });

    if (txnError != null) throw txnError!;
  }

  @override
  Future<void> deleteMaintenanceType(String id) async {
    await firestore.collection('maintenance_types').doc(id).delete();
  }

  @override
  Future<List<ShopModel>> getAllShops() async {
    final snapshot = await firestore.collection('shops').orderBy('name').get();
    return snapshot.docs
        .map((doc) => ShopModel.fromJson(doc.data()..['id'] = doc.id))
        .toList();
  }

  @override
  Future<void> insertShop(ShopModel shop) async {
    await firestore.collection('shops').doc(shop.id).set(shop.toJson());
  }

  @override
  Future<void> updateShop(ShopModel shop) async {
    await firestore.collection('shops').doc(shop.id).update(shop.toJson());
  }

  @override
  Future<void> deleteShop(String id) async {
    await firestore.collection('shops').doc(id).delete();
  }

  @override
  Future<VehicleSettingsModel> getVehicleSettings() async {
    final doc = await firestore
        .collection('settings')
        .doc('vehicle_alerts')
        .get();
    if (doc.exists) {
      return VehicleSettingsModel.fromJson(doc.data()!);
    }
    return const VehicleSettingsModel();
  }

  @override
  Future<void> updateVehicleSettings(VehicleSettingsModel settings) async {
    await firestore
        .collection('settings')
        .doc('vehicle_alerts')
        .set(settings.toJson())
        .withNetworkTimeout();
  }
}
