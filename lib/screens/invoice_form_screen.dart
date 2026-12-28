import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:xloop_invoice/services/storage_service.dart';
import '../features/invoice/domain/entities/invoice_entity.dart';
import '../features/invoice/presentation/providers/invoice_provider.dart';
import '../features/company/domain/entities/company_entity.dart';
import '../features/invoice/domain/entities/line_item_entity.dart';

import '../widgets/line_item_row_widget.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/custom_date_picker.dart';
import '../core/widgets/confirm_save_dialog.dart';
import '../core/widgets/unsaved_changes_guard.dart';
import 'package:xloop_invoice/core/widgets/app_dropdown.dart';

class InvoiceFormScreen extends StatefulWidget {
  final InvoiceEntity? invoiceToEdit;

  const InvoiceFormScreen({super.key, this.invoiceToEdit});

  @override
  State<InvoiceFormScreen> createState() => _InvoiceFormScreenState();
}

class _InvoiceFormScreenState extends State<InvoiceFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _unsavedChangesKey = GlobalKey<UnsavedChangesGuardState>();
  final _contractRefController = TextEditingController();
  final _taxRateController = TextEditingController(
    text: '5',
  ); // Updated default valid tax rate
  final _discountController = TextEditingController(text: '0');
  final _paymentTermsController = TextEditingController();
  final List<String> _paymentTermsOptions = const [
    'Advance 100% Cash',
    'Advance 100% Bank Transfer',
    '30 Days',
    '15 Days',
  ];
  final ValueNotifier<String> _selectedPaymentTermsOption = ValueNotifier(
    'Advance 100% Cash',
  );
  final ValueNotifier<bool> _useCustomPaymentTerms = ValueNotifier(false);

  final ValueNotifier<DateTime> _selectedDate = ValueNotifier(DateTime.now());
  final ValueNotifier<CompanyEntity?> _selectedCompany = ValueNotifier(null);
  final ValueNotifier<List<LineItemEntity>> _lineItems = ValueNotifier([]);
  final _storageService = StorageService();

  @override
  void initState() {
    super.initState();
    if (widget.invoiceToEdit != null) {
      _loadInvoice(widget.invoiceToEdit!);
    } else {
      _loadDraft();
    }

    // Add listeners for auto-save
    _contractRefController.addListener(_saveDraft);
    _taxRateController.addListener(_saveDraft);
    _discountController.addListener(_saveDraft);
    _paymentTermsController.addListener(_saveDraft);
  }

  Future<void> _loadDraft() async {
    final draft = await _storageService.getInvoiceDraft();
    if (draft != null && mounted) {
      // Migrate old default 15% WHT to new default 5% WHT
      final migratedDraft = draft.taxRate == 15.0
          ? InvoiceEntity(
              id: draft.id,
              date: draft.date,
              invoiceNumber: draft.invoiceNumber,
              contractReference: draft.contractReference,
              paymentTerms: draft.paymentTerms,
              company: draft.company,
              lineItems: draft.lineItems,
              taxRate: 5.0,
              discount: draft.discount,
            )
          : draft;
      _loadInvoice(migratedDraft);
      AppSnackBar.showInfo(context, 'Draft restored');
    } else {
      _resetForm();
    }
  }

  void _loadInvoice(InvoiceEntity invoice) {
    _selectedDate.value = invoice.date;
    _contractRefController.text = invoice.contractReference;
    _taxRateController.text = invoice.taxRate % 1 == 0
        ? invoice.taxRate.toInt().toString()
        : invoice.taxRate.toString();
    _discountController.text = invoice.discount % 1 == 0
        ? invoice.discount.toInt().toString()
        : invoice.discount.toString();
    _selectedCompany.value = invoice.company;
    _lineItems.value = List.from(invoice.lineItems);

    if (_paymentTermsOptions.contains(invoice.paymentTerms)) {
      _selectedPaymentTermsOption.value = invoice.paymentTerms;
      _paymentTermsController.text = invoice.paymentTerms;
      _useCustomPaymentTerms.value = false;
    } else {
      _useCustomPaymentTerms.value = true;
      _paymentTermsController.text = invoice.paymentTerms;
    }
  }

  void _resetForm() {
    _selectedDate.value = DateTime.now();
    _contractRefController.clear();
    _taxRateController.text = '5';
    _discountController.text = '0';
    _selectedCompany.value = null;
    _selectedPaymentTermsOption.value = _paymentTermsOptions.first;
    _paymentTermsController.text = _selectedPaymentTermsOption.value;
    _useCustomPaymentTerms.value = false;
    _lineItems.value = [
      LineItemEntity(
        description: 'TRANSPORTATION CHARGES',
        unit: '1',
        unitType: 'LOT',
        referenceCode: '',
        subtotalAmount: 0.0,
        totalAmount: 0.0,
      ),
    ];
  }

  Future<void> _saveDraft() async {
    if (widget.invoiceToEdit != null) {
      return; // Don't save draft if editing existing invoice
    }

    final invoice = InvoiceEntity(
      date: _selectedDate.value,
      invoiceNumber: 'DRAFT',
      contractReference: _contractRefController.text,
      paymentTerms: _useCustomPaymentTerms.value
          ? _paymentTermsController.text
          : _selectedPaymentTermsOption.value,
      taxRate: double.tryParse(_taxRateController.text) ?? 5.0,
      discount: double.tryParse(_discountController.text) ?? 0.0,
      company: _selectedCompany.value,
      lineItems: _lineItems.value,
    );

    await _storageService.saveInvoiceDraft(invoice);
  }

  Future<void> _clearForm() async {
    await _storageService.clearInvoiceDraft();
    _resetForm();
    if (mounted) {
      AppSnackBar.showInfo(context, 'Form cleared');
    }
  }

  @override
  void dispose() {
    _contractRefController.removeListener(_saveDraft);
    _taxRateController.removeListener(_saveDraft);
    _discountController.removeListener(_saveDraft);
    _paymentTermsController.removeListener(_saveDraft);
    _contractRefController.dispose();
    _taxRateController.dispose();
    _discountController.dispose();
    _paymentTermsController.dispose();
    _selectedPaymentTermsOption.dispose();
    _useCustomPaymentTerms.dispose();
    _selectedDate.dispose();
    _selectedCompany.dispose();
    _lineItems.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.value,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      _selectedDate.value = picked;
      _saveDraft();
    }
  }

  Future<void> _selectCompany() async {
    final companyEntity = await context.push<CompanyEntity>(
      '/companies?selection=true',
    );

    if (companyEntity != null) {
      _selectedCompany.value = companyEntity;
      _saveDraft();
    }
  }

  void _addLineItem() {
    _lineItems.value = List.from(_lineItems.value)
      ..add(
        LineItemEntity(
          description: 'TRANSPORTATION CHARGES',
          unit: '1',
          unitType: 'LOT',
          referenceCode: '',
          subtotalAmount: 0.0,
          totalAmount: 0.0,
        ),
      );
  }

  void _removeLineItem(int index) {
    final newList = List<LineItemEntity>.from(_lineItems.value);
    newList.removeAt(index);
    _lineItems.value = newList;
    _saveDraft();
  }

  void _updateLineItem(int index, LineItemEntity item) {
    final newList = List<LineItemEntity>.from(_lineItems.value);
    newList[index] = item;
    _lineItems.value = newList;
    _saveDraft();
  }

  List<LineItemEntity> _getActiveLineItems() {
    return _lineItems.value.where((item) => item.subtotalAmount > 0).toList();
  }

  void _previewInvoice() async {
    if (!_formKey.currentState!.validate()) {
      AppSnackBar.showError(context, 'Please fill all required fields');
      return;
    }

    if (_selectedCompany.value == null) {
      AppSnackBar.showError(context, 'Please select a company');
      return;
    }

    final validItems = _getActiveLineItems();
    if (validItems.isEmpty) {
      AppSnackBar.showError(context, 'Please add at least one line item');
      return;
    }

    // Create invoice for preview only (no save)
    final invoice = InvoiceEntity(
      id: 'preview-${DateTime.now().millisecondsSinceEpoch}', // Temporary ID for preview
      date: _selectedDate.value,
      invoiceNumber: 'PREVIEW', // Temporary number for preview
      contractReference: _contractRefController.text,
      paymentTerms: _useCustomPaymentTerms.value
          ? _paymentTermsController.text
          : _selectedPaymentTermsOption.value,
      taxRate: double.tryParse(_taxRateController.text) ?? 5.0,
      discount: double.tryParse(_discountController.text) ?? 0.0,
      company: _selectedCompany.value,
      lineItems: validItems,
    );

    // Navigate to PDF preview
    if (mounted) {
      context.push('/preview', extra: invoice);
    }
  }

  void _generatePDF() async {
    if (!_formKey.currentState!.validate()) {
      AppSnackBar.showError(context, 'Please fill all required fields');
      return;
    }

    if (_selectedCompany.value == null) {
      AppSnackBar.showError(context, 'Please select a company');
      return;
    }

    final validItems = _getActiveLineItems();
    if (validItems.isEmpty) {
      AppSnackBar.showError(context, 'Please add at least one line item');
      return;
    }

    // Show confirmation dialog with invoice details
    final subtotal = validItems.fold<double>(
      0,
      (sum, item) => sum + item.subtotalAmount,
    );
    final taxRate = double.tryParse(_taxRateController.text) ?? 5.0;
    final discount = double.tryParse(_discountController.text) ?? 0.0;
    final paymentTerms = _useCustomPaymentTerms.value
        ? _paymentTermsController.text
        : _selectedPaymentTermsOption.value;

    final sections = <ConfirmDetailSection>[
      ConfirmDetailSection(
        title: 'Invoice Details',
        icon: Icons.receipt_long_outlined,
        entries: [
          ConfirmDetailEntry(
            label: 'Company',
            value: _selectedCompany.value?.companyName,
          ),
          ConfirmDetailEntry(
            label: 'Date',
            value: formatDateForConfirmation(_selectedDate.value),
          ),
          ConfirmDetailEntry(
            label: 'Contract Ref.',
            value: _contractRefController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Payment Terms',
            value: paymentTerms,
          ),
        ],
      ),
      ConfirmDetailSection(
        title: 'Line Items (${validItems.length})',
        icon: Icons.list_alt_outlined,
        entries: [
          for (final item in validItems)
            ConfirmDetailEntry(
              label: item.description.length > 30
                  ? '${item.description.substring(0, 30)}...'
                  : item.description,
              value:
                  '${item.unit} ${item.unitType} = ${item.subtotalAmount.toStringAsFixed(2)}',
            ),
        ],
      ),
      ConfirmDetailSection(
        title: 'Totals',
        icon: Icons.calculate_outlined,
        entries: [
          ConfirmDetailEntry(
            label: 'Subtotal',
            value: subtotal.toStringAsFixed(2),
          ),
          ConfirmDetailEntry(
            label: 'WHT Rate',
            value: '${taxRate.toStringAsFixed(1)}%',
          ),
          if (discount > 0)
            ConfirmDetailEntry(
              label: 'Discount',
              value: discount.toStringAsFixed(2),
            ),
        ],
      ),
    ];

    final confirmed = await showConfirmSaveDialog(
      context: context,
      title: widget.invoiceToEdit == null
          ? 'Confirm Generate Invoice'
          : 'Confirm Update Invoice',
      entityName: _selectedCompany.value?.companyName,
      sections: sections,
      confirmButtonText: 'Confirm & Generate',
    );
    if (confirmed != true) return;

    try {
      final invoiceProvider = context.read<InvoiceProvider>();
      // Generate invoice number
      final invoiceNumber = await invoiceProvider.generateInvoiceNumber();

      final invoice = InvoiceEntity(
        id: DateTime.now().millisecondsSinceEpoch
            .toString(), // Generate unique ID
        date: _selectedDate.value,
        invoiceNumber: invoiceNumber,
        contractReference: _contractRefController.text,
        paymentTerms: _useCustomPaymentTerms.value
            ? _paymentTermsController.text
            : _selectedPaymentTermsOption.value,
        taxRate: double.tryParse(_taxRateController.text) ?? 5.0,
        discount: double.tryParse(_discountController.text) ?? 0.0,
        company: _selectedCompany.value,
        lineItems: validItems,
      );

      // Save to database
      if (widget.invoiceToEdit != null) {
        // Update existing invoice
        final updatedInvoice = InvoiceEntity(
          id: widget.invoiceToEdit!.id,
          date: invoice.date,
          invoiceNumber: invoice.invoiceNumber,
          contractReference: invoice.contractReference,
          paymentTerms: invoice.paymentTerms,
          taxRate: invoice.taxRate,
          discount: invoice.discount,
          company: invoice.company,
          lineItems: invoice.lineItems,
        );
        await invoiceProvider.updateInvoice(updatedInvoice);
      } else {
        // Insert new invoice
        await invoiceProvider.addInvoice(invoice);
      }

      // Clear draft after successful generation
      await _storageService.clearInvoiceDraft();
      _resetForm();
      _unsavedChangesKey.currentState?.markClean();

      // Navigate to PDF preview
      if (mounted) {
        context.push('/preview', extra: invoice);
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, 'Error generating invoice: $e');
      }
    }
  }

  /// Everything the user can edit, for the unsaved-changes warning on back.
  List<Object?> _editableFields() => [
    _selectedDate,
    _contractRefController,
    _taxRateController,
    _discountController,
    _useCustomPaymentTerms,
    _selectedPaymentTermsOption,
    _paymentTermsController,
    _selectedCompany.value?.id,
    _lineItems,
  ];

  @override
  Widget build(BuildContext context) {
    // A new invoice is auto-saved as a draft, so only edits can be lost.
    return UnsavedChangesGuard(
      key: _unsavedChangesKey,
      enabled: widget.invoiceToEdit != null,
      fields: _editableFields,
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final dateFormat = DateFormat('dd-MM-yyyy');
    final currencyFormat = NumberFormat.currency(
      symbol: 'SR ',
      decimalDigits: 2,
    );

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        title: Text(
          widget.invoiceToEdit != null ? 'Edit Invoice' : 'Create Invoice',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.clear_all, color: Colors.red),
            label: const Text(
              'Clear All',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
            ),
            onPressed: _clearForm,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: ResponsiveLayout(
              mobile: SingleChildScrollView(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    _buildInvoiceDetailsSection(dateFormat),
                    const SizedBox(height: 20),
                    _buildBillToSection(),
                    const SizedBox(height: 20),
                    _buildLineItemsSection(),
                    const SizedBox(height: 20),
                    _buildSummarySection(currencyFormat),
                    const SizedBox(height: 32),
                    _buildActionButtons(),
                  ],
                ),
              ),
              desktop: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left Column: Form Fields
                  Expanded(
                    flex: 2,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        children: [
                          AnimatedBuilder(
                            animation: Listenable.merge([
                              _selectedDate,
                              _selectedPaymentTermsOption,
                              _useCustomPaymentTerms,
                            ]),
                            builder: (context, _) {
                              return _buildSectionCard(
                                title: 'Invoice Details',
                                icon: Icons.receipt_long,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          children: [
                                            CustomDatePicker(
                                              label: 'Date',
                                              date: _selectedDate.value,
                                              onTap: _selectDate,
                                            ),
                                            const SizedBox(height: 16),
                                            TextFormField(
                                              controller:
                                                  _contractRefController,
                                              decoration: _buildInputDecoration(
                                                'Contract Reference',
                                                Icons.description_outlined,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: TextFormField(
                                                    controller:
                                                        _taxRateController,
                                                    keyboardType:
                                                        const TextInputType.numberWithOptions(
                                                          decimal: true,
                                                        ),
                                                    inputFormatters: [
                                                      FilteringTextInputFormatter.allow(
                                                        RegExp(r'^\d*\.?\d*'),
                                                      ),
                                                    ],
                                                    decoration:
                                                        _buildInputDecoration(
                                                          'WHT Rate (%)',
                                                          Icons.percent,
                                                        ).copyWith(
                                                          hintText: '5.0',
                                                        ),
                                                    validator: (value) {
                                                      if (value == null ||
                                                          value.isEmpty) {
                                                        return 'Required';
                                                      }
                                                      if (double.tryParse(
                                                            value,
                                                          ) ==
                                                          null) {
                                                        return 'Invalid';
                                                      }
                                                      return null;
                                                    },
                                                  ),
                                                ),
                                                const SizedBox(width: 16),
                                                Expanded(
                                                  child: TextFormField(
                                                    controller:
                                                        _discountController,
                                                    keyboardType:
                                                        const TextInputType.numberWithOptions(
                                                          decimal: true,
                                                        ),
                                                    inputFormatters: [
                                                      FilteringTextInputFormatter.allow(
                                                        RegExp(r'^\d*\.?\d*'),
                                                      ),
                                                    ],
                                                    decoration:
                                                        _buildInputDecoration(
                                                          'Discount (%)',
                                                          Icons.money_off,
                                                        ).copyWith(
                                                          hintText: '0.0',
                                                        ),
                                                    onChanged: (value) {},
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 16),
                                            AppDropdownFormField<String>(
                                              initialValue:
                                                  _selectedPaymentTermsOption
                                                      .value,
                                              decoration: _buildInputDecoration(
                                                'Payment Terms',
                                                Icons.payment,
                                              ),
                                              items: _paymentTermsOptions
                                                  .map(
                                                    (option) =>
                                                        DropdownMenuItem(
                                                          value: option,
                                                          child: Text(option),
                                                        ),
                                                  )
                                                  .toList(),
                                              onChanged:
                                                  _useCustomPaymentTerms.value
                                                  ? null
                                                  : (value) {
                                                      if (value == null) return;
                                                      _selectedPaymentTermsOption
                                                              .value =
                                                          value;
                                                      _paymentTermsController
                                                              .text =
                                                          value;
                                                    },
                                            ),
                                            if (_useCustomPaymentTerms
                                                .value) ...[
                                              const SizedBox(height: 8),
                                              TextFormField(
                                                controller:
                                                    _paymentTermsController,
                                                decoration:
                                                    _buildInputDecoration(
                                                      'Custom Payment Terms',
                                                      Icons.edit_outlined,
                                                    ),
                                                validator: (value) {
                                                  if (_useCustomPaymentTerms
                                                          .value &&
                                                      (value == null ||
                                                          value
                                                              .trim()
                                                              .isEmpty)) {
                                                    return 'Enter payment terms';
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ],
                                            CheckboxListTile(
                                              contentPadding: EdgeInsets.zero,
                                              title: const Text(
                                                'Use custom payment terms',
                                              ),
                                              value:
                                                  _useCustomPaymentTerms.value,
                                              activeColor: Theme.of(
                                                context,
                                              ).primaryColor,
                                              onChanged: (value) {
                                                _useCustomPaymentTerms.value =
                                                    value ?? false;
                                                if (_useCustomPaymentTerms
                                                    .value) {
                                                  _paymentTermsController
                                                      .clear();
                                                } else {
                                                  _paymentTermsController.text =
                                                      _selectedPaymentTermsOption
                                                          .value;
                                                }
                                              },
                                              controlAffinity:
                                                  ListTileControlAffinity
                                                      .leading,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 20),
                          _buildBillToSection(),
                          const SizedBox(height: 20),
                          _buildLineItemsSection(isDesktop: true),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 24),
                  // Right Column: Summary & Actions
                  Expanded(
                    flex: 1,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        children: [
                          _buildSummarySection(currencyFormat),
                          const SizedBox(height: 20),
                          _buildActionButtons(isVertical: true),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInvoiceDetailsSection(DateFormat dateFormat) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _selectedDate,
        _selectedPaymentTermsOption,
        _useCustomPaymentTerms,
      ]),
      builder: (context, _) {
        return _buildSectionCard(
          title: 'Invoice Details',
          icon: Icons.receipt_long,
          children: [
            CustomDatePicker(
              label: 'Date',
              date: _selectedDate.value,
              onTap: _selectDate,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _contractRefController,
              decoration: _buildInputDecoration(
                'Contract Reference',
                Icons.description_outlined,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _taxRateController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    decoration: _buildInputDecoration(
                      'WHT Rate (%)',
                      Icons.percent,
                    ).copyWith(hintText: '5.0'),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Required';
                      }
                      if (double.tryParse(value) == null) {
                        return 'Invalid';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextFormField(
                    controller: _discountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    decoration: _buildInputDecoration(
                      'Discount (%)',
                      Icons.money_off,
                    ).copyWith(hintText: '0.0'),
                    onChanged: (value) {},
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppDropdownFormField<String>(
              initialValue: _selectedPaymentTermsOption.value,
              decoration: _buildInputDecoration('Payment Terms', Icons.payment),
              items: _paymentTermsOptions
                  .map(
                    (option) =>
                        DropdownMenuItem(value: option, child: Text(option)),
                  )
                  .toList(),
              onChanged: _useCustomPaymentTerms.value
                  ? null
                  : (value) {
                      if (value == null) return;
                      _selectedPaymentTermsOption.value = value;
                      _paymentTermsController.text = value;
                    },
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use custom payment terms'),
              value: _useCustomPaymentTerms.value,
              activeColor: Theme.of(context).primaryColor,
              onChanged: (value) {
                _useCustomPaymentTerms.value = value ?? false;
                if (_useCustomPaymentTerms.value) {
                  _paymentTermsController.clear();
                } else {
                  _paymentTermsController.text =
                      _selectedPaymentTermsOption.value;
                }
              },
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (_useCustomPaymentTerms.value) ...[
              const SizedBox(height: 8),
              TextFormField(
                controller: _paymentTermsController,
                decoration: _buildInputDecoration(
                  'Custom Payment Terms',
                  Icons.edit_outlined,
                ),
                validator: (value) {
                  if (_useCustomPaymentTerms.value &&
                      (value == null || value.trim().isEmpty)) {
                    return 'Enter payment terms';
                  }
                  return null;
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildLineItemsSection({bool isDesktop = false}) {
    return ValueListenableBuilder<List<LineItemEntity>>(
      valueListenable: _lineItems,
      builder: (context, lineItemsList, _) {
        return _buildSectionCard(
          title: 'Line Items',
          icon: Icons.list_alt,
          action: FilledButton.icon(
            onPressed: _addLineItem,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add Item'),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          children: [
            if (lineItemsList.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Text('No items added yet'),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 600;
                  final itemWidth = isWide
                      ? (constraints.maxWidth - 16) / 2
                      : constraints.maxWidth;

                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: List.generate(lineItemsList.length, (index) {
                      return SizedBox(
                        width: itemWidth,
                        child: LineItemRowWidget(
                          item: lineItemsList[index],
                          index: index,
                          onChanged: (item) => _updateLineItem(index, item),
                          onDelete: () => _removeLineItem(index),
                        ),
                      );
                    }),
                  );
                },
              ),
            if (lineItemsList.isNotEmpty) ...[
              const SizedBox(height: 16),
              Center(
                child: OutlinedButton.icon(
                  onPressed: _addLineItem,
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Add Another Item'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildBillToSection() {
    return ValueListenableBuilder<CompanyEntity?>(
      valueListenable: _selectedCompany,
      builder: (context, selectedCompanyVal, _) {
        return _buildSectionCard(
          title: 'Bill To',
          icon: Icons.business,
          action: TextButton.icon(
            onPressed: _selectCompany,
            icon: const Icon(Icons.business, size: 20),
            label: Text(
              selectedCompanyVal == null ? 'Select Company' : 'Change',
            ),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          ),
          children: [
            if (selectedCompanyVal != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[200]!),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selectedCompanyVal.companyName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildCustomerInfoRow(
                      Icons.location_on_outlined,
                      '${selectedCompanyVal.streetAddress}, Building ${selectedCompanyVal.buildingNumber}',
                    ),
                    _buildCustomerInfoRow(
                      Icons.map_outlined,
                      '${selectedCompanyVal.district}, ${selectedCompanyVal.city}, ${selectedCompanyVal.postalCode}',
                    ),
                    _buildCustomerInfoRow(
                      Icons.public,
                      selectedCompanyVal.country ?? '',
                    ),
                    const Divider(height: 24),
                    if (selectedCompanyVal.email != null &&
                        selectedCompanyVal.email!.isNotEmpty)
                      _buildCustomerInfoRow(
                        Icons.email_outlined,
                        selectedCompanyVal.email!,
                      ),
                    _buildCustomerInfoRow(
                      Icons.numbers,
                      'Tax No: ${selectedCompanyVal.taxRegistrationNumber ?? 'N/A'}',
                    ),
                    if (selectedCompanyVal.usesCaseCode)
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: _buildCustomerInfoRow(
                          Icons.work_outline,
                          'Uses ${selectedCompanyVal.caseCodeLabel ?? 'Case Codes'}',
                        ),
                      ),
                  ],
                ),
              ),
            ] else
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24.0),
                  child: Column(
                    children: [
                      Icon(
                        Icons.business_outlined,
                        size: 48,
                        color: Colors.grey[300],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No company selected',
                        style: TextStyle(color: Colors.grey[500]),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildSummarySection(NumberFormat currencyFormat) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _selectedDate,
        _contractRefController,
        _paymentTermsController,
        _selectedPaymentTermsOption,
        _useCustomPaymentTerms,
        _taxRateController,
        _discountController,
        _selectedCompany,
        _lineItems,
      ]),
      builder: (context, _) {
        final invoice = InvoiceEntity(
          date: _selectedDate.value,
          invoiceNumber: 'Preview',
          contractReference: _contractRefController.text.trim(),
          paymentTerms: _useCustomPaymentTerms.value
              ? _paymentTermsController.text.trim()
              : _selectedPaymentTermsOption.value,
          taxRate: double.tryParse(_taxRateController.text) ?? 5.0,
          discount: double.tryParse(_discountController.text) ?? 0.0,
          company: _selectedCompany.value,
          lineItems: _getActiveLineItems(),
        );

        return Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.grey[200]!),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Payment Summary',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                _buildSummaryRow(
                  'Subtotal',
                  currencyFormat.format(invoice.subtotalAmount),
                ),
                _buildSummaryRow(
                  'Total Discount',
                  '-${currencyFormat.format(invoice.totalDiscount)}',
                  color: Colors.orange[700],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8.0),
                  child: Divider(),
                ),
                _buildSummaryRow(
                  'Total Amount',
                  currencyFormat.format(invoice.totalAmount),
                  isBold: true,
                ),
                _buildSummaryRow(
                  'WHT (${invoice.taxRate}%)',
                  currencyFormat.format(invoice.taxAmount),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue[50],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue[100]!),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Text(
                          'Grand Total',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          currencyFormat.format(invoice.grandTotal),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionButtons({bool isVertical = false}) {
    final buttons = [
      OutlinedButton.icon(
        onPressed: _previewInvoice,
        icon: const Icon(Icons.visibility_outlined),
        label: const Text(
          'Preview',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          side: const BorderSide(color: Colors.black87),
          foregroundColor: Colors.black87,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      const SizedBox(width: 16, height: 16),
      ElevatedButton.icon(
        onPressed: _generatePDF,
        icon: const Icon(Icons.check_circle_outline),
        label: const Text(
          'Generate Invoice',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: Colors.black87,
          foregroundColor: Colors.white,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ];

    if (isVertical) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: buttons,
      );
    }

    return Row(
      children: [
        Expanded(child: buttons[0]),
        const SizedBox(width: 16),
        Expanded(child: buttons[2]),
      ],
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
    Widget? action,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon, color: Colors.blue[700], size: 24),
                    const SizedBox(width: 12),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
                if (action != null) action,
              ],
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20, color: Colors.grey[600]),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey[300]!),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey[300]!),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.blue, width: 2),
      ),
      filled: true,
      fillColor: Colors.grey[50],
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  Widget _buildCustomerInfoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey[600]),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: Colors.grey[700], fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isBold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: isBold ? 16 : 14,
              color: Colors.grey[700],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              fontSize: isBold ? 16 : 14,
              color: color ?? Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
