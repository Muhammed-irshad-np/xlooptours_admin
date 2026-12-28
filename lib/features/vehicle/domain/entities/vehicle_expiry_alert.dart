import 'package:equatable/equatable.dart';

class VehicleExpiryAlert extends Equatable {
  final String vehicleId;
  final String make;
  final String model;
  final String plateNumber;
  final String documentType; // 'Isthimara', 'Fahas', 'Insurance', 'Tafweed'
  final DateTime expiryDate;
  final int daysUntilExpiry;
  final String? documentId;
  final String? driverName;

  const VehicleExpiryAlert({
    required this.vehicleId,
    required this.make,
    required this.model,
    required this.plateNumber,
    required this.documentType,
    required this.expiryDate,
    required this.daysUntilExpiry,
    this.documentId,
    this.driverName,
  });

  @override
  List<Object?> get props => [
    vehicleId,
    make,
    model,
    plateNumber,
    documentType,
    expiryDate,
    daysUntilExpiry,
    documentId,
    driverName,
  ];
}
