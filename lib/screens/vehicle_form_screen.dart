import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:provider/provider.dart';
import '../core/error/exceptions.dart';
import '../core/utils/connection_check.dart';
import '../injection_container.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../features/employee/domain/entities/employee_entity.dart';
import '../features/employee/presentation/providers/employee_provider.dart';
import '../features/vehicle/domain/entities/vehicle_make_entity.dart';
import '../features/vehicle/domain/entities/vehicle_entity.dart';
import '../features/vehicle/domain/entities/vehicle_documents.dart';
import '../features/vehicle/presentation/providers/vehicle_provider.dart';
import '../features/vehicle/presentation/providers/odometer_provider.dart';
import '../features/vehicle/presentation/widgets/odometer_entry_dialog.dart';
import '../features/vehicle/domain/entities/odometer_reading_entity.dart';
import '../features/vehicle/presentation/widgets/expiry_date_check.dart';
import '../core/widgets/modern_app_bar.dart';
import '../widgets/custom_date_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../services/image_service.dart';
import 'document_viewer_screen.dart';
import '../core/utils/activity_logger.dart';
import '../core/utils/change_diff_helper.dart';
import '../core/widgets/confirm_save_dialog.dart';
import '../core/widgets/duplicate_check.dart';
import '../core/widgets/unsaved_changes_guard.dart';
import '../core/constants/vehicle_types.dart';
import 'package:xloop_invoice/core/widgets/app_dropdown.dart';

class VehicleFormScreen extends StatefulWidget {
  final VehicleEntity? vehicle;

  const VehicleFormScreen({super.key, this.vehicle});

  @override
  State<VehicleFormScreen> createState() => _VehicleFormScreenState();
}

class _VehicleFormScreenState extends State<VehicleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _unsavedChangesKey = GlobalKey<UnsavedChangesGuardState>();
  // Replaced controllers with selected value variables for Dropdowns
  final ValueNotifier<String?> _selectedMake = ValueNotifier(null);
  final ValueNotifier<String?> _selectedModel = ValueNotifier(null);
  final ValueNotifier<int?> _selectedYear = ValueNotifier(null);
  final ValueNotifier<String?> _selectedColor = ValueNotifier(null);

  // GlobalKeys for mandatory fields (used for scroll-to-error)
  final _makeFieldKey = GlobalKey();
  final _modelFieldKey = GlobalKey();
  final _yearFieldKey = GlobalKey();
  final _colorFieldKey = GlobalKey();
  final _plateNumberFieldKey = GlobalKey();
  final _typeFieldKey = GlobalKey();

  // FocusNodes for mandatory text fields
  final _plateNumberFocusNode = FocusNode();
  final _typeFocusNode = FocusNode();

  // Controllers for free-text fields
  final _plateNumberController = TextEditingController();
  final _typeController = TextEditingController();

  // Document Dates
  final ValueNotifier<DateTime?> _insuranceExpiryDate = ValueNotifier(null);
  final ValueNotifier<DateTime?> _registrationExpiryDate = ValueNotifier(null);
  final ValueNotifier<DateTime?> _fahasExpiryDate = ValueNotifier(null);
  final ValueNotifier<DateTime?> _bahrainInsuranceExpiryDate =
      ValueNotifier(null);
  // Maintenance Intervals (Dynamic) - REMOVED

  // Vehicle Master Data
  final ValueNotifier<List<VehicleMakeEntity>> _allMakes = ValueNotifier([]);
  final ValueNotifier<List<VehicleModelDetailEntity>> _availableModels =
      ValueNotifier([]);
  final ValueNotifier<List<int>> _availableYears = ValueNotifier([]);
  final ValueNotifier<List<String>> _availableColors = ValueNotifier([]);

  // Restored state variables
  final ValueNotifier<bool> _isLoading = ValueNotifier(false);
  String _loadingMessage = 'Saving details...';
  final ValueNotifier<bool> _isUploadingImage = ValueNotifier(false);
  final ValueNotifier<double> _uploadProgress = ValueNotifier(0.0);
  final ValueNotifier<XFile?> _selectedImage = ValueNotifier(null);
  final ValueNotifier<String?> _currentImageUrl = ValueNotifier(null);

  final TextEditingController _departmentController = TextEditingController();
  final TextEditingController _vinNumberController = TextEditingController();
  final TextEditingController _engineNumberController = TextEditingController();
  final TextEditingController _gvwrController = TextEditingController();
  final TextEditingController _tireSizeController = TextEditingController();
  final TextEditingController _purchasePriceController =
      TextEditingController();
  final TextEditingController _purchaseOdometerController =
      TextEditingController();
  final TextEditingController _currentOdometerController =
      TextEditingController();

  /// Set when a reading is recorded from this form, so saving the rest of the
  /// vehicle writes back the reading just logged instead of the stale value
  /// the page was opened with.
  int? _recordedOdometer;
  DateTime? _recordedOdometerAt;

  final ValueNotifier<DateTime?> _purchaseDate = ValueNotifier(null);

  final ValueNotifier<XFile?> _isthimaraAttachment = ValueNotifier(null);
  final ValueNotifier<String?> _isthimaraAttachmentUrl = ValueNotifier(null);
  final ValueNotifier<bool> _isUploadingIsthimara = ValueNotifier(false);

  final ValueNotifier<XFile?> _bahrainInsuranceAttachment = ValueNotifier(null);
  final ValueNotifier<String?> _bahrainInsuranceAttachmentUrl =
      ValueNotifier(null);
  final ValueNotifier<bool> _isUploadingBahrainInsurance = ValueNotifier(false);
  final ValueNotifier<XFile?> _insuranceAttachment = ValueNotifier(null);
  final ValueNotifier<String?> _insuranceAttachmentUrl = ValueNotifier(null);
  final ValueNotifier<bool> _isUploadingInsurance = ValueNotifier(false);
  final ValueNotifier<XFile?> _fahasAttachment = ValueNotifier(null);
  final ValueNotifier<String?> _fahasAttachmentUrl = ValueNotifier(null);
  final ValueNotifier<bool> _isUploadingFahas = ValueNotifier(false);

  final ValueNotifier<List<EmployeeEntity>> _employees = ValueNotifier([]);

  final ValueNotifier<String?> _fuelType = ValueNotifier(null);
  final ValueNotifier<String?> _transmission = ValueNotifier(null);
  final ValueNotifier<String> _status = ValueNotifier<String>('Active');

  @override
  void dispose() {
    _selectedMake.dispose();
    _selectedModel.dispose();
    _selectedYear.dispose();
    _selectedColor.dispose();
    _selectedImage.dispose();
    _currentImageUrl.dispose();
    _isLoading.dispose();
    _isUploadingImage.dispose();
    _uploadProgress.dispose();
    _employees.dispose();
    _allMakes.dispose();
    _availableModels.dispose();
    _availableYears.dispose();
    _availableColors.dispose();
    _plateNumberController.dispose();
    _typeController.dispose();
    _plateNumberFocusNode.dispose();
    _typeFocusNode.dispose();

    _departmentController.dispose();
    _vinNumberController.dispose();
    _engineNumberController.dispose();
    _gvwrController.dispose();
    _tireSizeController.dispose();
    _purchasePriceController.dispose();
    _purchaseOdometerController.dispose();
    _currentOdometerController.dispose();

    _purchaseDate.dispose();
    _isthimaraAttachment.dispose();
    _isthimaraAttachmentUrl.dispose();
    _isUploadingIsthimara.dispose();
    _fuelType.dispose();
    _transmission.dispose();
    _status.dispose();

    _insuranceExpiryDate.dispose();
    _registrationExpiryDate.dispose();
    _fahasExpiryDate.dispose();
    _bahrainInsuranceExpiryDate.dispose();
    _bahrainInsuranceAttachment.dispose();
    _bahrainInsuranceAttachmentUrl.dispose();
    _insuranceAttachment.dispose();
    _insuranceAttachmentUrl.dispose();
    _fahasAttachment.dispose();
    _fahasAttachmentUrl.dispose();
    _isUploadingInsurance.dispose();
    _isUploadingFahas.dispose();
    _isUploadingBahrainInsurance.dispose();

    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadData(); // Combined loading
  }

  Future<void> _loadData() async {
    _loadingMessage = widget.vehicle != null
        ? 'Loading Edit Vehicle page...'
        : 'Loading Add Vehicle page...';
    _isLoading.value = true;
    try {
      await Future.wait([_loadDrivers(), _loadVehicleMasterData()]);

      if (widget.vehicle != null) {
        _populateFormData();
      }
      _unsavedChangesKey.currentState?.markClean();

      if (mounted) _isLoading.value = false;
    } catch (e) {
      debugPrint('Error loading data: $e');
      if (mounted) _isLoading.value = false;
    }
  }

  Future<void> _loadVehicleMasterData() async {
    final provider = context.read<VehicleProvider>();
    await provider.fetchAllVehicleMakes();
    if (mounted) {
      _allMakes.value = provider.vehicleMakes;
    }
  }

  Future<void> _loadDrivers() async {
    final provider = context.read<EmployeeProvider>();
    await provider.fetchAllEmployees();
    if (mounted) {
      // Show all active employees so any employee can be assigned a vehicle
      _employees.value = provider.employees.where((e) => e.isActive).toList();
    }
  }

  void _populateFormData() {
    final v = widget.vehicle!;
    _selectedMake.value = v.make;
    _selectedModel.value = v.model;
    _selectedYear.value = v.year;
    _selectedColor.value = v.color;

    _plateNumberController.text = v.plateNumber;
    _typeController.text = normalizeVehicleType(v.type);
    _currentImageUrl.value = v.imageUrl;

    _insuranceExpiryDate.value = v.insurance?.expiryDate;
    _registrationExpiryDate.value = v.registration?.expiryDate;
    _fahasExpiryDate.value = v.fahas?.expiryDate;
    _bahrainInsuranceExpiryDate.value = v.bahrainInsurance?.expiryDate;

    _isthimaraAttachmentUrl.value = v.registration?.attachmentUrl;
    _bahrainInsuranceAttachmentUrl.value = v.bahrainInsurance?.attachmentUrl;
    _insuranceAttachmentUrl.value = v.insurance?.attachmentUrl;
    _fahasAttachmentUrl.value = v.fahas?.attachmentUrl;
    // Intervals removed from here

    _vinNumberController.text = v.vinNumber ?? '';
    _engineNumberController.text = v.engineNumber ?? '';
    _fuelType.value = v.fuelType;
    _transmission.value = v.transmission;
    _purchaseDate.value = v.purchaseDate;
    // Whole amounts without the ".0" Dart adds.
    _purchasePriceController.text =
        v.purchasePrice?.toString().replaceFirst(RegExp(r'\.0$'), '') ?? '';
    _purchaseOdometerController.text = v.purchaseOdometer?.toString() ?? '';
    _currentOdometerController.text = v.currentOdometer?.toString() ?? '';
    _gvwrController.text = v.gvwr?.toString() ?? '';
    _tireSizeController.text = v.tireSize ?? '';
    _departmentController.text = v.department ?? '';
    _status.value = v.status ?? 'Active';

    // Trigger updates to available lists based on initial make
    _updateAvailableOptions(_selectedMake.value);
  }

  void _updateAvailableOptions(String? makeName) {
    if (makeName == null) {
      _availableModels.value = [];
      _availableYears.value = [];
      _availableColors.value = [];
      return;
    }

    final make = _allMakes.value.firstWhere(
      (m) => m.name == makeName,
      orElse: () => VehicleMakeEntity(
        id: '',
        name: '',
        models: [],
        years: [],
        colors: [],
      ),
    );

    List<VehicleModelDetailEntity> tempModels = List.from(make.models);
    List<int> tempYears = List.from(make.years);
    List<String> tempColors = List.from(make.colors);

    // Handle legacy/custom values not in the list
    if (_selectedModel.value != null) {
      final exists = tempModels.any((m) => m.name == _selectedModel.value);
      if (!exists) {
        // Create a temporary entry for display if not found, assume default type
        tempModels.add(
          VehicleModelDetailEntity(name: _selectedModel.value!, type: 'Sedan'),
        );
      }
    }
    if (_selectedYear.value != null &&
        !tempYears.contains(_selectedYear.value)) {
      tempYears.add(_selectedYear.value!);
    }
    if (_selectedColor.value != null &&
        !tempColors.contains(_selectedColor.value)) {
      tempColors.add(_selectedColor.value!);
    }

    _availableModels.value = tempModels;
    _availableYears.value = tempYears;
    _availableColors.value = tempColors;
  }

  Future<void> _pickImage() async {
    final image = await ImageService.instance.pickImage();
    if (image != null) {
      _selectedImage.value = image;
    }
  }

  /// The files the current save could not upload, for the message at the end.
  final List<String> _failedUploads = [];
  bool _uploadsOffline = false;

  /// Uploads [file], or returns null and adds [label] to [_failedUploads].
  /// Once the connection is lost the other files are not tried, as each would
  /// wait out its own timeout.
  Future<String?> _uploadDocument(
    XFile file,
    String vehicleId,
    String docType,
    String label,
    ValueNotifier<bool> isUploading,
  ) async {
    if (_uploadsOffline) {
      _failedUploads.add(label);
      return null;
    }
    isUploading.value = true;
    try {
      return await context.read<VehicleProvider>().uploadVehicleDocument(
        file,
        vehicleId,
        docType,
      );
    } catch (e) {
      debugPrint('Error uploading $label: $e');
      _failedUploads.add(label);
      _uploadsOffline = e is NetworkException;
      return null;
    } finally {
      if (mounted) isUploading.value = false;
    }
  }

  /// Scrolls to and focuses the first mandatory field that is invalid.
  /// Returns true if a missing field was found (and scrolled to), false otherwise.
  Future<bool> _scrollToFirstError() async {
    // Check mandatory fields in display order
    final fieldsToCheck = <MapEntry<GlobalKey, FocusNode?>>[
      MapEntry(_makeFieldKey, null),
      MapEntry(_modelFieldKey, null),
      MapEntry(_yearFieldKey, null),
      MapEntry(_colorFieldKey, null),
      MapEntry(_plateNumberFieldKey, _plateNumberFocusNode),
      MapEntry(_typeFieldKey, _typeFocusNode),
    ];

    final valuesToCheck = <bool>[
      _selectedMake.value == null || _selectedMake.value!.isEmpty,
      _selectedModel.value == null || _selectedModel.value!.isEmpty,
      _selectedYear.value == null,
      _selectedColor.value == null || _selectedColor.value!.isEmpty,
      _plateNumberController.text.isEmpty,
      _typeController.text.isEmpty,
    ];

    for (int i = 0; i < fieldsToCheck.length; i++) {
      if (valuesToCheck[i]) {
        final key = fieldsToCheck[i].key;
        final focusNode = fieldsToCheck[i].value;
        final context = key.currentContext;
        if (context != null) {
          await Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeInOut,
            alignment: 0.3,
          );
          // Focus the field if it has a FocusNode (text fields)
          if (focusNode != null) {
            focusNode.requestFocus();
          }
        }
        return true;
      }
    }
    return false;
  }

  bool _hasAttachment(
    ValueNotifier<XFile?> picked,
    ValueNotifier<String?> existingUrl,
  ) =>
      picked.value != null || (existingUrl.value?.isNotEmpty ?? false);

  /// The document to save when editing. Returns null when the expiry date was
  /// cleared (pair with the matching `clear…` flag on [VehicleEntity.copyWith]),
  /// and drops the stored file when the attachment was removed.
  VehicleDocument? _editedDocument(
    VehicleDocument? existing,
    DateTime? expiryDate,
    String? attachmentUrl,
  ) {
    if (expiryDate == null) return null;
    return existing?.copyWith(
          expiryDate: expiryDate,
          attachmentUrl: attachmentUrl,
          clearAttachment: attachmentUrl == null,
        ) ??
        VehicleDocument(expiryDate: expiryDate, attachmentUrl: attachmentUrl);
  }

  /// The other vehicle already using the typed plate number, if any. Editing a
  /// vehicle without changing its plate is never stopped.
  Future<VehicleEntity?> _vehicleWithSamePlate() async {
    final plate = compactCode(_plateNumberController.text);
    final editing = widget.vehicle;
    if (editing != null && compactCode(editing.plateNumber) == plate) {
      return null;
    }

    final provider = context.read<VehicleProvider>();
    // Opened straight from its link, the list has not been loaded yet.
    if (provider.vehicles.isEmpty) await provider.fetchAllVehicles();
    return provider.vehicles
        .where(
          (v) => v.id != editing?.id && compactCode(v.plateNumber) == plate,
        )
        .firstOrNull;
  }

  Future<void> _saveVehicle() async {
    if (!_formKey.currentState!.validate()) {
      // Scroll to and focus the first invalid field
      await _scrollToFirstError();
      return;
    }

    final missingExpiry = [
      if (_hasAttachment(_isthimaraAttachment, _isthimaraAttachmentUrl) &&
          _registrationExpiryDate.value == null)
        'Isthimara',
      if (_hasAttachment(_insuranceAttachment, _insuranceAttachmentUrl) &&
          _insuranceExpiryDate.value == null)
        'Insurance',
      if (_hasAttachment(_fahasAttachment, _fahasAttachmentUrl) &&
          _fahasExpiryDate.value == null)
        'Fahas',
      if (_hasAttachment(
            _bahrainInsuranceAttachment,
            _bahrainInsuranceAttachmentUrl,
          ) &&
          _bahrainInsuranceExpiryDate.value == null)
        'Bahrain Insurance',
    ];
    if (missingExpiry.isNotEmpty) {
      AppSnackBar.showError(
        context,
        'Add an expiry date for ${missingExpiry.join(', ')} or remove the attached file.',
      );
      return;
    }

    final registered = await _vehicleWithSamePlate();
    if (!mounted) return;
    if (registered != null) {
      AppSnackBar.showError(
        context,
        'This vehicle is already registered: ${registered.make} '
        '${registered.model} has plate number ${registered.plateNumber}.',
      );
      return;
    }

    final existing = widget.vehicle;
    for (final (document, current, expiry) in [
      (
        'Isthimara',
        existing?.registration?.expiryDate,
        _registrationExpiryDate.value,
      ),
      (
        'Insurance',
        existing?.insurance?.expiryDate,
        _insuranceExpiryDate.value,
      ),
      ('Fahas', existing?.fahas?.expiryDate, _fahasExpiryDate.value),
      (
        'Bahrain Insurance',
        existing?.bahrainInsurance?.expiryDate,
        _bahrainInsuranceExpiryDate.value,
      ),
    ]) {
      if (expiry == null) continue;
      final allowed = await checkNotEarlierThanCurrent(
        context,
        document: document,
        current: current,
        expiry: expiry,
      );
      if (!allowed || !mounted) return;
    }

    // Show confirmation dialog with entered details
    final sections = <ConfirmDetailSection>[
      ConfirmDetailSection(
        title: 'Vehicle Details',
        icon: Icons.directions_car_outlined,
        entries: [
          ConfirmDetailEntry(label: 'Make', value: _selectedMake.value),
          ConfirmDetailEntry(label: 'Model', value: _selectedModel.value),
          ConfirmDetailEntry(
            label: 'Year',
            value: _selectedYear.value?.toString(),
          ),
          ConfirmDetailEntry(label: 'Color', value: _selectedColor.value),
          ConfirmDetailEntry(
            label: 'Plate Number',
            value: _plateNumberController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Type',
            value: _typeController.text.trim(),
          ),
          ConfirmDetailEntry(label: 'Fuel Type', value: _fuelType.value),
          ConfirmDetailEntry(
            label: 'Transmission',
            value: _transmission.value,
          ),
          ConfirmDetailEntry(label: 'Status', value: _status.value),
        ],
      ),
      ConfirmDetailSection(
        title: 'Specifications',
        icon: Icons.build_outlined,
        entries: [
          ConfirmDetailEntry(
            label: 'VIN Number',
            value: _vinNumberController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Engine No.',
            value: _engineNumberController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Department',
            value: _departmentController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'GVWR',
            value: _gvwrController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Tire Size',
            value: _tireSizeController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Purchase Price',
            value: _purchasePriceController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Purchase Date',
            value: formatDateForConfirmation(_purchaseDate.value),
          ),
          ConfirmDetailEntry(
            label: 'Current Odometer',
            value: _currentOdometerController.text.trim(),
          ),
        ],
      ),
      ConfirmDetailSection(
        title: 'Documents',
        icon: Icons.description_outlined,
        entries: [
          ConfirmDetailEntry(
            label: 'Insurance Expiry',
            value: formatDateForConfirmation(_insuranceExpiryDate.value),
          ),
          ConfirmDetailEntry(
            label: 'Isthimara Expiry',
            value: formatDateForConfirmation(_registrationExpiryDate.value),
          ),
          ConfirmDetailEntry(
            label: 'Fahas Expiry',
            value: formatDateForConfirmation(_fahasExpiryDate.value),
          ),
          ConfirmDetailEntry(
            label: 'Bahrain Ins. Expiry',
            value: formatDateForConfirmation(
              _bahrainInsuranceExpiryDate.value,
            ),
          ),
        ],
      ),
    ];

    final vehicleLabel =
        '${_selectedMake.value ?? ''} ${_selectedModel.value ?? ''} - ${_plateNumberController.text.trim()}'
            .trim();

    final confirmed = await showConfirmSaveDialog(
      context: context,
      title: widget.vehicle == null
          ? 'Confirm Add Vehicle'
          : 'Confirm Update Vehicle',
      entityName: vehicleLabel.isNotEmpty ? vehicleLabel : null,
      sections: sections,
    );
    if (confirmed != true) return;

    _loadingMessage = 'Saving details...';
    _isLoading.value = true;
    _isUploadingImage.value =
        _selectedImage.value != null; // Set uploading flag
    _uploadProgress.value = 0.0;
    debugPrint('VehicleFormScreen: Starting save process...');

    _failedUploads.clear();
    _uploadsOffline = false;

    try {
      await sl<ConnectionCheck>()();
      if (!mounted) return;
      final vehicleId = widget.vehicle?.id ?? const Uuid().v4();
      String? imageUrl = _currentImageUrl.value;

      if (_selectedImage.value != null) {
        if (mounted) {
          AppSnackBar.showInfo(context, 'Uploading image... Please wait.');
        }
        debugPrint('VehicleFormScreen: Uploading image...');
        imageUrl = await ImageService.instance.uploadVehicleImage(
          _selectedImage.value!,
          vehicleId,
          onProgress: (progress) {
            if (mounted) {
              _uploadProgress.value = progress;
            }
          },
        );
        debugPrint('VehicleFormScreen: Image upload finished. URL: $imageUrl');

        if (imageUrl == null && mounted) {
          AppSnackBar.showError(context, 'Image upload failed. Saving without new image.');
        }
        if (imageUrl == null) _failedUploads.add('Image');
        if (mounted) {
          _isUploadingImage.value = false;
        }
      }

      // Upload Isthimara if picked
      String? registrationUrl = _isthimaraAttachmentUrl.value;
      if (_isthimaraAttachment.value != null) {
        if (mounted) {
          AppSnackBar.showInfo(context, 'Uploading Isthimara...');
        }
        final url = await _uploadDocument(
          _isthimaraAttachment.value!,
          vehicleId,
          'registration',
          'Isthimara',
          _isUploadingIsthimara,
        );
        if (url != null) {
          registrationUrl = url;
        }
      }

      // Upload Bahrain Insurance if picked
      String? bahrainInsuranceUrl = _bahrainInsuranceAttachmentUrl.value;
      if (_bahrainInsuranceAttachment.value != null) {
        if (mounted) {
          AppSnackBar.showInfo(context, 'Uploading Bahrain Insurance...');
        }
        final url = await _uploadDocument(
          _bahrainInsuranceAttachment.value!,
          vehicleId,
          'bahrain_insurance',
          'Bahrain Insurance',
          _isUploadingBahrainInsurance,
        );
        if (url != null) {
          bahrainInsuranceUrl = url;
        }
      }

      // Upload Insurance if picked
      String? insuranceUrl = _insuranceAttachmentUrl.value;
      if (_insuranceAttachment.value != null) {
        if (mounted) {
          AppSnackBar.showInfo(context, 'Uploading Insurance...');
        }
        final url = await _uploadDocument(
          _insuranceAttachment.value!,
          vehicleId,
          'insurance',
          'Insurance',
          _isUploadingInsurance,
        );
        if (url != null) {
          insuranceUrl = url;
        }
      }

      // Upload Fahas if picked
      String? fahasUrl = _fahasAttachmentUrl.value;
      if (_fahasAttachment.value != null) {
        if (mounted) {
          AppSnackBar.showInfo(context, 'Uploading Fahas...');
        }
        final url = await _uploadDocument(
          _fahasAttachment.value!,
          vehicleId,
          'fahas',
          'Fahas',
          _isUploadingFahas,
        );
        if (url != null) {
          fahasUrl = url;
        }
      }

      final VehicleEntity vehicle;
      if (widget.vehicle != null) {
        // When editing, preserve fields like maintenance and maintenanceHistory
        vehicle = widget.vehicle!.copyWith(
          make: _selectedMake.value!,
          model: _selectedModel.value!,
          year: _selectedYear.value!,
          color: _selectedColor.value!,
          plateNumber: _plateNumberController.text,
          type: _typeController.text,
          imageUrl: imageUrl,
          insurance: _editedDocument(
            widget.vehicle!.insurance,
            _insuranceExpiryDate.value,
            insuranceUrl,
          ),
          clearInsurance: _insuranceExpiryDate.value == null,
          registration: _editedDocument(
            widget.vehicle!.registration,
            _registrationExpiryDate.value,
            registrationUrl,
          ),
          clearRegistration: _registrationExpiryDate.value == null,
          fahas: _editedDocument(
            widget.vehicle!.fahas,
            _fahasExpiryDate.value,
            fahasUrl,
          ),
          clearFahas: _fahasExpiryDate.value == null,
          vinNumber: _vinNumberController.text.isNotEmpty
              ? _vinNumberController.text
              : null,
          clearVinNumber: _vinNumberController.text.isEmpty,
          engineNumber: _engineNumberController.text.isNotEmpty
              ? _engineNumberController.text
              : null,
          clearEngineNumber: _engineNumberController.text.isEmpty,
          fuelType: _fuelType.value,
          transmission: _transmission.value,
          purchaseDate: _purchaseDate.value,
          clearPurchaseDate: _purchaseDate.value == null,
          purchasePrice: double.tryParse(_purchasePriceController.text),
          clearPurchasePrice: _purchasePriceController.text.isEmpty,
          purchaseOdometer: int.tryParse(_purchaseOdometerController.text),
          clearPurchaseOdometer: _purchaseOdometerController.text.isEmpty,
          // Not editable here: it is the latest accepted reading in the log,
          // and changes go through [_recordOdometerReading]. Write back the
          // stored value (or the one just recorded) so a typed number can
          // never reach the vehicle without validation.
          currentOdometer:
              _recordedOdometer ?? widget.vehicle!.currentOdometer,
          lastOdometerUpdateDate:
              _recordedOdometerAt ?? widget.vehicle!.lastOdometerUpdateDate,
          gvwr: _gvwrController.text.isNotEmpty ? _gvwrController.text : null,
          clearGvwr: _gvwrController.text.isEmpty,
          tireSize: _tireSizeController.text.isNotEmpty
              ? _tireSizeController.text
              : null,
          clearTireSize: _tireSizeController.text.isEmpty,
          department: _departmentController.text.isNotEmpty
              ? _departmentController.text
              : null,
          clearDepartment: _departmentController.text.isEmpty,
          status: _status.value,
          bahrainInsurance: _editedDocument(
            widget.vehicle!.bahrainInsurance,
            _bahrainInsuranceExpiryDate.value,
            bahrainInsuranceUrl,
          ),
          clearBahrainInsurance: _bahrainInsuranceExpiryDate.value == null,
        );
      } else {
        // When creating new, set maintenance to null and history to empty
        vehicle = VehicleEntity(
          id: vehicleId,
          make: _selectedMake.value!,
          model: _selectedModel.value!,
          year: _selectedYear.value!,
          color: _selectedColor.value!,
          plateNumber: _plateNumberController.text,
          type: _typeController.text,
          imageUrl: imageUrl,
          isActive: true,
          insurance: _insuranceExpiryDate.value != null
              ? VehicleDocument(
                  expiryDate: _insuranceExpiryDate.value!,
                  attachmentUrl: insuranceUrl,
                )
              : null,
          registration: _registrationExpiryDate.value != null
              ? VehicleDocument(
                  expiryDate: _registrationExpiryDate.value!,
                  attachmentUrl: registrationUrl,
                )
              : null,
          fahas: _fahasExpiryDate.value != null
              ? VehicleDocument(
                  expiryDate: _fahasExpiryDate.value!,
                  attachmentUrl: fahasUrl,
                )
              : null,
          maintenance: null,
          maintenanceHistory: [],
          vinNumber: _vinNumberController.text.isNotEmpty
              ? _vinNumberController.text
              : null,
          engineNumber: _engineNumberController.text.isNotEmpty
              ? _engineNumberController.text
              : null,
          fuelType: _fuelType.value,
          transmission: _transmission.value,
          purchaseDate: _purchaseDate.value,
          purchasePrice: double.tryParse(_purchasePriceController.text),
          purchaseOdometer: int.tryParse(_purchaseOdometerController.text),
          currentOdometer: int.tryParse(_currentOdometerController.text),
          gvwr: _gvwrController.text.isNotEmpty ? _gvwrController.text : null,
          tireSize: _tireSizeController.text.isNotEmpty
              ? _tireSizeController.text
              : null,
          department: _departmentController.text.isNotEmpty
              ? _departmentController.text
              : null,
          status: _status.value,
          bahrainInsurance: _bahrainInsuranceExpiryDate.value != null
              ? VehicleDocument(
                  expiryDate: _bahrainInsuranceExpiryDate.value!,
                  attachmentUrl: bahrainInsuranceUrl,
                )
              : null,
        );
      }

      debugPrint('VehicleFormScreen: Saving vehicle data to Firestore...');
      if (mounted) {
        AppSnackBar.showInfo(context, 'Saving vehicle details...');
      }

      if (!mounted) return;
      final provider = context.read<VehicleProvider>();
      if (widget.vehicle != null) {
        await provider.updateVehicle(vehicle);
        if (mounted) {
          final changeSummary = ChangeDiffHelper.describeVehicleChanges(
            widget.vehicle!,
            vehicle,
          );
          
          await ActivityLogger.log(
            context,
            title: 'Vehicle Updated',
            message: changeSummary != null
                ? 'Vehicle ${vehicle.make} ${vehicle.model} (${vehicle.plateNumber}) updated: $changeSummary.'
                : 'Vehicle ${vehicle.make} ${vehicle.model} (${vehicle.plateNumber}) has been updated.',
            relatedId: vehicleId,
          );
        }
      } else {
        await provider.addVehicle(vehicle);
        if (mounted) {
          await ActivityLogger.log(
            context,
            title: 'Vehicle Added',
            message: 'Vehicle ${vehicle.make} ${vehicle.model} (${vehicle.plateNumber}) has been added.',
            relatedId: vehicleId,
          );
        }
      }
      debugPrint('VehicleFormScreen: Save complete.');

      if (mounted) {
        context.pop(true);
        if (_failedUploads.isNotEmpty) {
          AppSnackBar.showError(
            context,
            '${_uploadsOffline ? 'No internet connection. ' : ''}'
            'Upload failed: ${_failedUploads.join(', ')}. '
            'The vehicle was saved without the new file'
            '${_failedUploads.length == 1 ? '' : 's'}.',
          );
        } else {
          AppSnackBar.showSuccess(
            context,
            'Vehicle details saved successfully.',
          );
        }
      }
    } on NetworkException {
      if (mounted) {
        AppSnackBar.showError(
          context,
          'No internet connection. The vehicle was not saved.',
        );
      }
    } catch (e) {
      debugPrint('Error saving vehicle: $e');
      if (mounted) {
        AppSnackBar.showError(context, 'Error saving vehicle: $e');
      }
    } finally {
      debugPrint('VehicleFormScreen: _isLoading = false');
      if (mounted) _isLoading.value = false;
    }
  }

  /// Everything the user can edit, for the unsaved-changes warning on back.
  List<Object?> _editableFields() => [
    _selectedMake,
    _selectedModel,
    _selectedYear,
    _selectedColor,
    _plateNumberController,
    _typeController,
    _selectedImage,
    _currentImageUrl,
    _insuranceExpiryDate,
    _insuranceAttachment,
    _insuranceAttachmentUrl,
    _registrationExpiryDate,
    _isthimaraAttachment,
    _isthimaraAttachmentUrl,
    _fahasExpiryDate,
    _fahasAttachment,
    _fahasAttachmentUrl,
    _bahrainInsuranceExpiryDate,
    _bahrainInsuranceAttachment,
    _bahrainInsuranceAttachmentUrl,
    _departmentController,
    _vinNumberController,
    _engineNumberController,
    _gvwrController,
    _tireSizeController,
    _purchasePriceController,
    _purchaseOdometerController,
    // On an existing vehicle the odometer is saved by its own dialog the
    // moment it is recorded, so it is never an unsaved change of this form.
    if (widget.vehicle == null) _currentOdometerController,
    _purchaseDate,
    _fuelType,
    _transmission,
    _status,
  ];

  @override
  Widget build(BuildContext context) {
    return UnsavedChangesGuard(
      key: _unsavedChangesKey,
      fields: _editableFields,
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final isAdmin = context.watch<AuthProvider>().user?.isAdmin ?? false;
    return Scaffold(
      appBar: ModernAppBar(
        title: widget.vehicle != null ? 'Edit Vehicle' : 'Add New Vehicle',
      ),
      body: ValueListenableBuilder<bool>(
        valueListenable: _isLoading,
        builder: (context, isLoading, _) {
          return isLoading
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 40.w),
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        _isUploadingImage,
                        _uploadProgress,
                      ]),
                      builder: (context, _) {
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_isUploadingImage.value) ...[
                              LinearProgressIndicator(
                                value: _uploadProgress.value,
                              ),
                              SizedBox(height: 16.h),
                              Text(
                                'Uploading Image: ${(_uploadProgress.value * 100).toInt()}%',
                                style: TextStyle(fontSize: 16.sp),
                              ),
                            ] else ...[
                              const CircularProgressIndicator(),
                              SizedBox(height: 16.h),
                              Text(
                                _loadingMessage,
                                style: TextStyle(fontSize: 16.sp),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: EdgeInsets.all(24.w),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildImagePicker(),
                        SizedBox(height: 24.h),
                        _buildSectionHeader('Basic Details'),
                        SizedBox(height: 16.h),
                        // Make & Model Row
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                key: _makeFieldKey,
                                child: _buildMakeDropdown(),
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              child: Container(
                                key: _modelFieldKey,
                                child: _buildModelDropdown(),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        // Year & Color Row
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                key: _yearFieldKey,
                                child: _buildYearDropdown(),
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              child: Container(
                                key: _colorFieldKey,
                                child: _buildColorDropdown(),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                key: _plateNumberFieldKey,
                                child: _buildTextField(
                                  'Plate Number',
                                  _plateNumberController,
                                  focusNode: _plateNumberFocusNode,
                                ),
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              child: Container(
                                key: _typeFieldKey,
                                child: _buildTypeDropdown(),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        Row(
                          children: [
                            Expanded(child: _buildStatusDropdown()),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        _buildTextField(
                          'Department',
                          _departmentController,
                          required: false,
                        ),

                        SizedBox(height: 32.h),
                        _buildSectionHeader('Vehicle Specifications'),
                        SizedBox(height: 16.h),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTextField(
                                'VIN Number',
                                _vinNumberController,
                                required: false,
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              child: _buildTextField(
                                'Engine Number',
                                _engineNumberController,
                                required: false,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        Row(
                          children: [
                            Expanded(child: _buildFuelTypeDropdown()),
                            SizedBox(width: 16.w),
                            Expanded(child: _buildTransmissionDropdown()),
                          ],
                        ),
                        SizedBox(height: 16.h),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTextField(
                                'GVWR',
                                _gvwrController,
                                required: false,
                              ),
                            ),
                            SizedBox(width: 16.w),
                            Expanded(
                              child: _buildTextField(
                                'Tire Size',
                                _tireSizeController,
                                required: false,
                              ),
                            ),
                          ],
                        ),

                        if (isAdmin) ...[
                          SizedBox(height: 32.h),
                          _buildSectionHeader('Purchase Information'),
                          SizedBox(height: 16.h),
                          ValueListenableBuilder<DateTime?>(
                            valueListenable: _purchaseDate,
                            builder: (context, date, _) {
                              return CustomDatePicker(
                                label: 'Purchase Date',
                                date: date,
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: date ?? DateTime.now(),
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime.now(),
                                  );
                                  if (picked != null) {
                                    _purchaseDate.value = picked;
                                  }
                                },
                                onClear: () => _purchaseDate.value = null,
                              );
                            },
                          ),
                          SizedBox(height: 16.h),
                          Row(
                            children: [
                              Expanded(
                                child: _buildTextField(
                                  'Purchase Price',
                                  _purchasePriceController,
                                  isNumber: true,
                                  allowDecimals: true,
                                  required: false,
                                ),
                              ),
                              SizedBox(width: 16.w),
                              Expanded(
                                child: _buildTextField(
                                  'Purchase Odometer',
                                  _purchaseOdometerController,
                                  isNumber: true,
                                  required: false,
                                  extraValidator: _validatePurchaseOdometer,
                                ),
                              ),
                            ],
                          ),
                        ],
                        // Open to every role; only the purchase fields above
                        // are admin-only.
                        SizedBox(height: 16.h),
                        if (widget.vehicle == null)
                          _buildTextField(
                            'Current Odometer',
                            _currentOdometerController,
                            isNumber: true,
                            required: false,
                            helperText: _currentOdometerHelper,
                            extraValidator: _validateCurrentOdometer,
                          )
                        else
                          _buildCurrentOdometerReadOnly(),

                        SizedBox(height: 32.h),
                        _buildSectionHeader('Documents (Expiry Dates)'),
                        SizedBox(height: 16.h),
                        ValueListenableBuilder<DateTime?>(
                          valueListenable: _registrationExpiryDate,
                          builder: (context, date, _) {
                            return CustomDatePicker(
                              label: 'Isthimara (Registration) Expiry',
                              date: date,
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: date ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2050),
                                );
                                if (picked != null) {
                                  _registrationExpiryDate.value = picked;
                                }
                              },
                              onClear: () =>
                                  _registrationExpiryDate.value = null,
                            );
                          },
                        ),
                        SizedBox(height: 16.h),
                        _buildAttachmentPicker(
                          label: 'Isthimara Scan / Copy',
                          pickedFileNotifier: _isthimaraAttachment,
                          existingUrlNotifier: _isthimaraAttachmentUrl,
                          expiryDateNotifier: _registrationExpiryDate,
                        ),
                        SizedBox(height: 16.h),
                        ValueListenableBuilder<DateTime?>(
                          valueListenable: _insuranceExpiryDate,
                          builder: (context, date, _) {
                            return CustomDatePicker(
                              label: 'Insurance Expiry',
                              date: date,
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: date ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2050),
                                );
                                if (picked != null) {
                                  _insuranceExpiryDate.value = picked;
                                }
                              },
                              onClear: () => _insuranceExpiryDate.value = null,
                            );
                          },
                        ),
                        SizedBox(height: 16.h),
                        _buildAttachmentPicker(
                          label: 'Insurance Scan / Copy',
                          pickedFileNotifier: _insuranceAttachment,
                          existingUrlNotifier: _insuranceAttachmentUrl,
                          expiryDateNotifier: _insuranceExpiryDate,
                        ),
                        SizedBox(height: 16.h),
                        ValueListenableBuilder<DateTime?>(
                          valueListenable: _fahasExpiryDate,
                          builder: (context, date, _) {
                            return CustomDatePicker(
                              label: 'Fahas Inspection Expiry',
                              date: date,
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: date ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2050),
                                );
                                if (picked != null) {
                                  _fahasExpiryDate.value = picked;
                                }
                              },
                              onClear: () => _fahasExpiryDate.value = null,
                            );
                          },
                        ),
                        SizedBox(height: 16.h),
                        _buildAttachmentPicker(
                          label: 'Fahas Scan / Copy',
                          pickedFileNotifier: _fahasAttachment,
                          existingUrlNotifier: _fahasAttachmentUrl,
                          expiryDateNotifier: _fahasExpiryDate,
                        ),
                        SizedBox(height: 16.h),
                        ValueListenableBuilder<DateTime?>(
                          valueListenable: _bahrainInsuranceExpiryDate,
                          builder: (context, date, _) {
                            return CustomDatePicker(
                              label: 'Bahrain Insurance Expiry',
                              date: date,
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: date ?? DateTime.now(),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2050),
                                );
                                if (picked != null) {
                                  _bahrainInsuranceExpiryDate.value = picked;
                                }
                              },
                              onClear: () =>
                                  _bahrainInsuranceExpiryDate.value = null,
                            );
                          },
                        ),
                        SizedBox(height: 16.h),
                        _buildAttachmentPicker(
                          label: 'Bahrain Insurance Scan / Copy',
                          pickedFileNotifier: _bahrainInsuranceAttachment,
                          existingUrlNotifier: _bahrainInsuranceAttachmentUrl,
                          expiryDateNotifier: _bahrainInsuranceExpiryDate,
                        ),

                        SizedBox(height: 32.h),
                        SizedBox(
                          width: double.infinity,
                          height: 50.h,
                          child: ElevatedButton(
                            onPressed: _saveVehicle,
                            child: Text(
                              'Save Vehicle',
                              style: TextStyle(fontSize: 16.sp),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
        },
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).primaryColor,
          ),
        ),
        Divider(thickness: 1.h),
      ],
    );
  }

  /// A reusable widget that lets the user optionally pick a document scan/image.
  Widget _buildAttachmentPicker({
    required String label,
    required ValueNotifier<XFile?> pickedFileNotifier,
    required ValueNotifier<String?> existingUrlNotifier,
    ValueNotifier<DateTime?>? expiryDateNotifier,
  }) {
    return ValueListenableBuilder<XFile?>(
      valueListenable: pickedFileNotifier,
      builder: (context, pickedFile, _) {
        return ValueListenableBuilder<String?>(
          valueListenable: existingUrlNotifier,
          builder: (context, existingUrl, _) {
            final hasExisting = existingUrl != null && existingUrl.isNotEmpty;
            final hasPicked = pickedFile != null;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.attach_file_rounded,
                      size: 16.sp,
                      color: Colors.grey[600],
                    ),
                    SizedBox(width: 6.w),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: Colors.grey[700],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    if (hasPicked || hasExisting)
                      IconButton(
                        icon: Icon(
                          Icons.close,
                          size: 16.sp,
                          color: Colors.redAccent,
                        ),
                        tooltip: 'Remove attachment',
                        constraints: const BoxConstraints(),
                        padding: EdgeInsets.zero,
                        onPressed: () {
                          pickedFileNotifier.value = null;
                          existingUrlNotifier.value = null;
                          if (expiryDateNotifier != null) {
                            expiryDateNotifier.value = null;
                          }
                        },
                      ),
                  ],
                ),
                SizedBox(height: 6.h),
                if (hasPicked)
                  _attachmentChip(
                    icon: Icons.insert_drive_file_outlined,
                    text: pickedFile.name,
                    color: Colors.green.shade700,
                  )
                else if (hasExisting)
                  _attachmentChip(
                    icon: Icons.cloud_done_outlined,
                    text: 'View existing scan',
                    color: Colors.blue.shade700,
                    onTap: () {
                      if (existingUrl.isNotEmpty) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => DocumentViewerScreen(
                              attachmentUrl: existingUrl,
                              title: label,
                            ),
                          ),
                        );
                      }
                    },
                  ),
                SizedBox(height: 6.h),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final result = await FilePicker.platform.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: ['jpg', 'png', 'jpeg', 'pdf'],
                        withData: kIsWeb,
                      );
                      if (result != null) {
                        final platformFile = result.files.single;
                        if (kIsWeb && platformFile.bytes != null) {
                          pickedFileNotifier.value = XFile.fromData(
                            platformFile.bytes!,
                            name: platformFile.name,
                          );
                        } else if (platformFile.path != null) {
                          pickedFileNotifier.value = XFile(platformFile.path!, name: platformFile.name);
                        }
                      }
                    } catch (e) {
                      debugPrint('Error picking file: $e');
                    }
                  },
                  icon: Icon(Icons.upload_file_rounded, size: 16.sp),
                  label: Text(
                    hasPicked || hasExisting
                        ? 'Change File'
                        : 'Upload Scan (Optional)',
                    style: TextStyle(fontSize: 12.sp),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12.w,
                      vertical: 8.h,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _attachmentChip({
    required IconData icon,
    required String text,
    required Color color,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6.r),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14.sp, color: color),
            SizedBox(width: 6.w),
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 11.sp,
                  color: color,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMakeDropdown() {
    return AnimatedBuilder(
      animation: Listenable.merge([_selectedMake, _allMakes]),
      builder: (context, _) {
        return AppDropdownFormField<String>(
          initialValue: _selectedMake.value,
          decoration: InputDecoration(
            labelText: 'Make',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
          ),
          items: _allMakes.value.map((make) {
            return DropdownMenuItem<String>(
              value: make.name,
              child: Text(make.name),
            );
          }).toList(),
          onChanged: (val) {
            _selectedMake.value = val;
            _selectedModel.value = null;
            _selectedYear.value = null;
            _selectedColor.value = null;
            _updateAvailableOptions(val);
          },
          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
        );
      },
    );
  }

  Widget _buildModelDropdown() {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _selectedMake,
        _selectedModel,
        _availableModels,
      ]),
      builder: (context, _) {
        return AppDropdownFormField<String>(
          initialValue: _selectedModel.value,
          decoration: InputDecoration(
            labelText: 'Model',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
            enabled: _selectedMake.value != null,
          ),
          items: _availableModels.value.map((model) {
            // Display generic 'Sedan' if type is missing, or show existing type
            final displayType = model.type.isNotEmpty ? model.type : '';
            final label = displayType.isNotEmpty
                ? '${model.name} ($displayType)'
                : model.name;

            return DropdownMenuItem<String>(
              value: model.name,
              child: Text(label),
            );
          }).toList(),
          onChanged: _selectedMake.value == null
              ? null
              : (val) {
                  _selectedModel.value = val;
                  // Auto-populate type
                  if (val != null) {
                    final selectedModelDetail = _availableModels.value
                        .firstWhere(
                          (m) => m.name == val,
                          orElse: () =>
                              VehicleModelDetailEntity(name: val, type: ''),
                        );
                    if (selectedModelDetail.type.isNotEmpty) {
                      _typeController.text = normalizeVehicleType(
                        selectedModelDetail.type,
                      );
                    }
                  }
                },
          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
        );
      },
    );
  }

  Widget _buildYearDropdown() {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _selectedMake,
        _selectedYear,
        _availableYears,
      ]),
      builder: (context, _) {
        return AppDropdownFormField<int>(
          initialValue: _selectedYear.value,
          decoration: InputDecoration(
            labelText: 'Year',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
            enabled: _selectedMake.value != null,
          ),
          items: _availableYears.value.map((year) {
            return DropdownMenuItem<int>(
              value: year,
              child: Text(year.toString()),
            );
          }).toList(),
          onChanged: _selectedMake.value == null
              ? null
              : (val) {
                  _selectedYear.value = val;
                },
          validator: (v) => v == null ? 'Required' : null,
        );
      },
    );
  }

  Widget _buildColorDropdown() {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _selectedMake,
        _selectedColor,
        _availableColors,
      ]),
      builder: (context, _) {
        return AppDropdownFormField<String>(
          initialValue: _selectedColor.value,
          decoration: InputDecoration(
            labelText: 'Color',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
            enabled: _selectedMake.value != null,
          ),
          items: _availableColors.value.map((color) {
            return DropdownMenuItem<String>(value: color, child: Text(color));
          }).toList(),
          onChanged: _selectedMake.value == null
              ? null
              : (val) {
                  _selectedColor.value = val;
                },
          validator: (v) => v == null || v.isEmpty ? 'Required' : null,
        );
      },
    );
  }

  // ... (ImagePicker, TextField, driverDropdown helpers essentially same as before but adjusted if needed)
  Widget _buildImagePicker() {
    return AnimatedBuilder(
      animation: Listenable.merge([_selectedImage, _currentImageUrl]),
      builder: (context, _) {
        return Center(
          child: GestureDetector(
            onTap: _pickImage,
            child: Container(
              width: 150.w,
              height: 150.w,
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(color: Colors.grey[400]!),
                image: _selectedImage.value != null
                    ? DecorationImage(
                        image: kIsWeb
                            ? NetworkImage(_selectedImage.value!.path)
                            : FileImage(File(_selectedImage.value!.path))
                                  as ImageProvider,
                        fit: BoxFit.cover,
                      )
                    : _currentImageUrl.value != null
                    ? DecorationImage(
                        image: NetworkImage(_currentImageUrl.value!),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child:
                  _selectedImage.value == null && _currentImageUrl.value == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.camera_alt,
                          size: 40.sp,
                          color: Colors.grey[600],
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          'Upload Image',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12.sp,
                          ),
                        ),
                      ],
                    )
                  : null,
            ),
          ),
        );
      },
    );
  }

  /// An amount such as 25000.50. Any other key leaves the text as it was.
  static final _twoDecimals = TextInputFormatter.withFunction(
    (oldValue, newValue) =>
        RegExp(r'^[0-9]*\.?[0-9]{0,2}$').hasMatch(newValue.text)
        ? newValue
        : oldValue,
  );

  Widget _buildTextField(
    String label,
    TextEditingController controller, {
    bool isNumber = false,
    bool allowDecimals = false,
    bool required = true,
    FocusNode? focusNode,
    String? helperText,
    String? Function(String?)? extraValidator,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: isNumber
          ? TextInputType.numberWithOptions(decimal: allowDecimals)
          : TextInputType.text,
      inputFormatters: !isNumber
          ? null
          : allowDecimals
          ? [_twoDecimals]
          : [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        helperMaxLines: 2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.r)),
      ),
      validator: (value) {
        if (required && (value == null || value.isEmpty)) {
          return 'Please enter $label';
        }
        return extraValidator?.call(value);
      },
    );
  }

  // ── Odometer sanity on the master form ───────────────────────────────────
  //
  // This screen can set the odometer to anything, which makes it the easiest
  // way to bypass the plausibility engine entirely. These checks cover what is
  // decidable here: the two fields must agree with each other, and neither may
  // rewrite history downwards once readings exist.

  /// Hard ceiling shared with [OdometerPolicy], repeated here because the form
  /// validates before any repository is reached.
  static const int _lifetimeMaxKm = 2000000;

  String? _validatePurchaseOdometer(String? value) {
    if (value == null || value.isEmpty) return null;
    final parsed = int.tryParse(value);
    if (parsed == null) return 'Invalid odometer';
    if (parsed > _lifetimeMaxKm) return 'Beyond any vehicle lifetime';

    final current = int.tryParse(_currentOdometerController.text);
    if (current != null && parsed > current) {
      return 'Cannot exceed the current odometer';
    }
    return null;
  }

  String? _validateCurrentOdometer(String? value) {
    if (value == null || value.isEmpty) {
      // Clearing would erase the latest accepted reading, same as lowering it.
      return widget.vehicle?.currentOdometer != null
          ? 'Cannot be cleared. Use Odometer Review to correct.'
          : null;
    }
    final parsed = int.tryParse(value);
    if (parsed == null) return 'Invalid odometer';
    if (parsed > _lifetimeMaxKm) return 'Beyond any vehicle lifetime';

    final purchase = int.tryParse(_purchaseOdometerController.text);
    if (purchase != null && parsed < purchase) {
      return 'Cannot be below the purchase odometer';
    }

    // On an existing vehicle the stored value is the latest accepted reading.
    // Editing it downwards here would contradict the log, so it is refused;
    // a genuine cluster replacement goes through the odometer review screen.
    final existing = widget.vehicle?.currentOdometer;
    if (existing != null && parsed < existing) {
      return 'Below the recorded $existing km. Use Odometer Review to correct.';
    }
    return null;
  }

  String? get _currentOdometerHelper {
    final existing = widget.vehicle?.currentOdometer;
    if (existing == null) return 'Sets the starting point for all future checks';
    return 'Recorded: $existing km. Mon & Thu readings are validated against this.';
  }

  /// The odometer on an existing vehicle is shown, not typed into.
  ///
  /// Typing a new value here used to overwrite the vehicle directly, skipping
  /// the plausibility checks and the review queue, so a mistyped jump of tens
  /// of thousands of km was saved as-is. Changes now go through the same
  /// [OdometerEntryDialog] as the dashboard's weekly update.
  Widget _buildCurrentOdometerReadOnly() {
    return TextFormField(
      controller: _currentOdometerController,
      readOnly: true,
      onTap: _recordOdometerReading,
      decoration: InputDecoration(
        labelText: 'Current Odometer',
        suffixText: 'KM',
        helperText:
            'Recorded value. Use Update to log a new reading — it is '
            'checked against this vehicle\'s history like the weekly update.',
        helperMaxLines: 2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.r)),
        suffixIcon: Padding(
          padding: EdgeInsets.only(right: 4.w),
          child: TextButton.icon(
            onPressed: _recordOdometerReading,
            icon: const Icon(Icons.speed_rounded, size: 18),
            label: const Text('Update'),
          ),
        ),
      ),
    );
  }

  Future<void> _recordOdometerReading() async {
    final vehicle = widget.vehicle;
    if (vehicle == null) return;

    final oldKm = _recordedOdometer ?? vehicle.currentOdometer ?? 0;
    final reading = await OdometerEntryDialog.show(
      context,
      vehicle: vehicle,
      source: OdometerSource.vehicleForm,
    );
    if (reading == null || !mounted) return;

    // The dialog has written the reading and refreshed the vehicle; mirror the
    // latest accepted value here. A reading held for review does not move it.
    final latest = context.read<OdometerProvider>().lastAcceptedFor(vehicle);
    if (latest != null) {
      _recordedOdometer = latest.value;
      _recordedOdometerAt = latest.readingAt;
      _currentOdometerController.text = latest.value.toString();
      context.read<VehicleProvider>().applyVehicleLocally(
        vehicle.copyWith(
          currentOdometer: latest.value,
          lastOdometerUpdateDate: latest.readingAt,
        ),
      );
    }

    await ActivityLogger.log(
      context,
      title: reading.needsReview
          ? 'Odometer Flagged for Review'
          : 'Odometer Updated',
      message:
          'Odometer recorded for ${vehicle.make} ${vehicle.model} '
          '(${vehicle.plateNumber}) from the vehicle form: '
          '$oldKm KM → ${reading.value} KM.'
          '${reading.needsReview ? ' Outside the plausible range — held for review.' : ''}',
      relatedId: vehicle.id,
    );

    if (!mounted) return;
    if (reading.needsReview) {
      AppSnackBar.showError(
        context,
        'Saved, but held for review before it affects maintenance alerts',
      );
    } else {
      AppSnackBar.showSuccess(context, 'Odometer updated successfully');
    }
  }


  Widget _buildTypeDropdown() {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _typeController,
      builder: (context, typeValue, _) {
        final val = typeValue.text.trim();
        return AppDropdownFormField<String>(
          // ignore: deprecated_member_use
          value: val.isEmpty ? null : val,
          focusNode: _typeFocusNode,
          decoration: InputDecoration(
            labelText: 'Type',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
          ),
          items: vehicleTypeOptions(val)
              .map((type) => DropdownMenuItem(value: type, child: Text(type)))
              .toList(),
          onChanged: (v) => _typeController.text = v ?? '',
          validator: (v) => v == null || v.isEmpty ? 'Please select Type' : null,
        );
      },
    );
  }

  Widget _buildFuelTypeDropdown() {
    return ValueListenableBuilder<String?>(
      valueListenable: _fuelType,
      builder: (context, val, _) {
        return AppDropdownFormField<String>(
          // ignore: deprecated_member_use
          value: val,
          decoration: InputDecoration(
            labelText: 'Fuel Type',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
          ),
          items: ['Petrol', 'Diesel', 'Electric', 'Hybrid', 'LPG', 'CNG']
              .map((type) => DropdownMenuItem(value: type, child: Text(type)))
              .toList(),
          onChanged: (v) => _fuelType.value = v,
        );
      },
    );
  }

  Widget _buildTransmissionDropdown() {
    return ValueListenableBuilder<String?>(
      valueListenable: _transmission,
      builder: (context, val, _) {
        return AppDropdownFormField<String>(
          // ignore: deprecated_member_use
          value: val,
          decoration: InputDecoration(
            labelText: 'Transmission',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
          ),
          items: ['Manual', 'Automatic']
              .map((type) => DropdownMenuItem(value: type, child: Text(type)))
              .toList(),
          onChanged: (v) => _transmission.value = v,
        );
      },
    );
  }

  Widget _buildStatusDropdown() {
    return ValueListenableBuilder<String>(
      valueListenable: _status,
      builder: (context, val, _) {
        return AppDropdownFormField<String>(
          // ignore: deprecated_member_use
          value: val,
          decoration: InputDecoration(
            labelText: 'Status',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8.r),
            ),
          ),
          items: ['Active', 'In-Shop', 'Out-of-Service', 'Retired']
              .map(
                (status) =>
                    DropdownMenuItem(value: status, child: Text(status)),
              )
              .toList(),
          onChanged: (v) => _status.value = v ?? 'Active',
        );
      },
    );
  }
}
