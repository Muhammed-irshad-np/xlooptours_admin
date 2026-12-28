import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:provider/provider.dart';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/services.dart';
import '../features/company/domain/entities/company_entity.dart';
import '../features/company/presentation/providers/company_provider.dart';
import '../features/customer/domain/entities/customer_entity.dart';
import '../features/customer/presentation/providers/customer_provider.dart';
import '../widgets/responsive_layout.dart';
import '../core/utils/activity_logger.dart';
import '../core/utils/change_diff_helper.dart';
import '../core/utils/phone_length.dart';
import '../core/utils/phone_parts.dart';
import '../core/widgets/confirm_save_dialog.dart';
import '../core/widgets/duplicate_check.dart';
import '../core/utils/capitalize_first_letter_formatter.dart';
import '../core/widgets/unsaved_changes_guard.dart';
import 'package:xloop_invoice/core/widgets/app_dropdown.dart';
import '../core/utils/has_letter.dart';

class CustomerFormScreen extends StatefulWidget {
  final CustomerEntity? customer;

  const CustomerFormScreen({super.key, this.customer});

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _unsavedChangesKey = GlobalKey<UnsavedChangesGuardState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _phoneController = TextEditingController();

  // Country Code
  String _countryCode = '+966';

  // Company Selection
  final ValueNotifier<CompanyEntity?> _selectedCompany = ValueNotifier(null);
  final ValueNotifier<List<CompanyEntity>> _availableCompanies = ValueNotifier(
    [],
  );
  final ValueNotifier<bool> _isLoadingCompanies = ValueNotifier(true);

  // Case Code Selection
  final ValueNotifier<List<String>> _assignedCaseCodes = ValueNotifier([]);
  final TextEditingController _newCaseCodeController = TextEditingController();
  final TextEditingController _searchCaseCodeController = TextEditingController();
  final ValueNotifier<String> _caseCodeQuery = ValueNotifier('');

  final ValueNotifier<bool> _isSaving = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _loadCompanies();
    _newCaseCodeController.addListener(_updateCaseCodePreview);
    if (widget.customer != null) {
      final customer = widget.customer!;
      // Customers saved before the name was split only have name, so
      // fall back to splitting it at the first space.
      final nameParts = customer.name.trim().split(RegExp(r'\s+'));
      _firstNameController.text = customer.firstName ?? nameParts.first;
      _lastNameController.text =
          customer.lastName ?? nameParts.skip(1).join(' ');
      
      // Parse phone number to extract country code and actual number
      final phone = splitStoredPhone(customer.phone, defaultCode: _countryCode);
      _countryCode = phone.code;
      _phoneController.text = phone.number;
      
      _assignedCaseCodes.value = List.from(customer.assignedCaseCodes);
    }
  }

  void _updateCaseCodePreview() {
    final text = _newCaseCodeController.text.toUpperCase();
    final selection = _newCaseCodeController.selection;

    final newText = text.replaceAllMapped(
      RegExp(r'([A-Z])([0-9])'),
      (match) => '${match.group(1)}-${match.group(2)}',
    );

    if (newText != _newCaseCodeController.text) {
      int newOffset = selection.baseOffset;
      if (newText.length > text.length && selection.isValid) {
        if (selection.baseOffset == text.length) {
          newOffset = newText.length;
        } else {
          newOffset += 1;
        }
      }

      _newCaseCodeController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(
          offset: newOffset.clamp(0, newText.length),
        ),
      );
    }
  }

  Future<void> _loadCompanies() async {
    try {
      if (mounted) {
        await context.read<CompanyProvider>().loadCompanies();
        if (!mounted) return;
        final companies = context.read<CompanyProvider>().companies;
        _availableCompanies.value = companies;
        _isLoadingCompanies.value = false;

        // If editing, set the selected company
        if (widget.customer != null && widget.customer!.companyId != null) {
          try {
            _selectedCompany.value = companies.firstWhere(
              (c) => c.id == widget.customer!.companyId,
            );
          } catch (e) {
            // Company might have been deleted
            debugPrint(
              'Associated company not found: ${widget.customer!.companyId}',
            );
          }
        }
        _unsavedChangesKey.currentState?.markClean();
      }
    } catch (e) {
      debugPrint('Error loading companies: $e');
      if (mounted) {
        _isLoadingCompanies.value = false;
      }
    }
  }

  String get _fullName =>
      '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'
          .trim();

  /// The number to save, without the leading 0 of 0501234567.
  String get _phoneNumber =>
      withoutLeadingZero(_countryCode, _phoneController.text.trim());

  /// A number already on the record is left alone, so an older one with the
  /// wrong length doesn't block unrelated edits.
  String? _validatePhone(String? value) {
    if (value == null || value.trim().isEmpty) return 'Enter mobile number';
    final saved = widget.customer;
    if (saved != null) {
      final phone = splitStoredPhone(saved.phone);
      if (phone.code == _countryCode && phone.number == value.trim()) {
        return null;
      }
    }
    return phoneLengthError(_countryCode, value);
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _newCaseCodeController.dispose();
    _searchCaseCodeController.dispose();
    _caseCodeQuery.dispose();
    _selectedCompany.dispose();
    _availableCompanies.dispose();
    _isLoadingCompanies.dispose();
    _assignedCaseCodes.dispose();
    _isSaving.dispose();
    super.dispose();
  }

  /// Asks before saving a customer whose name and phone number both match
  /// another customer. Editing without changing either never asks.
  Future<bool> _confirmNotDuplicate() async {
    final name = _fullName;
    final phone = compactCode('$_countryCode ${_phoneController.text}');
    bool matches(CustomerEntity c) =>
        sameText(c.name, name) && compactCode(c.phone) == phone;

    final editing = widget.customer;
    if (editing != null && matches(editing)) return true;

    final provider = context.read<CustomerProvider>();
    // Opened straight from its link, the list has not been loaded yet.
    if (provider.customers.isEmpty) await provider.fetchAllCustomers();
    if (!mounted) return false;

    final existing = provider.customers
        .where((c) => c.id != editing?.id && matches(c))
        .firstOrNull;
    if (existing == null) return true;

    final company = existing.companyName;
    return confirmSaveDuplicate(
      context,
      title: 'Customer already exists',
      message:
          '${existing.name} (${existing.phone})'
          '${company == null || company.isEmpty ? '' : ' from $company'} '
          'is already a customer. Do you want to continue?',
    );
  }

  Future<void> _saveCustomer() async {
    if (_formKey.currentState!.validate() && !_isSaving.value) {
      if (!await _confirmNotDuplicate() || !mounted) return;

      // Show confirmation dialog with entered details
      final sections = <ConfirmDetailSection>[
        ConfirmDetailSection(
          title: 'Customer Details',
          icon: Icons.person_outline,
          entries: [
            ConfirmDetailEntry(
              label: 'Name',
              value: _fullName,
            ),
            ConfirmDetailEntry(
              label: 'Phone',
              value: '$_countryCode $_phoneNumber',
            ),
          ],
        ),
        ConfirmDetailSection(
          title: 'Company',
          icon: Icons.business_outlined,
          entries: [
            ConfirmDetailEntry(
              label: 'Company',
              value: _selectedCompany.value?.companyName,
            ),
            if (_selectedCompany.value?.usesCaseCode == true &&
                _assignedCaseCodes.value.isNotEmpty)
              ConfirmDetailEntry(
                label: 'Case Codes',
                value: _assignedCaseCodes.value.join(', '),
              ),
          ],
        ),
      ];

      final confirmed = await showConfirmSaveDialog(
        context: context,
        title: widget.customer == null
            ? 'Confirm Add Customer'
            : 'Confirm Update Customer',
        entityName: _fullName,
        sections: sections,
      );
      if (confirmed != true) return;

      _isSaving.value = true;

      try {
        final phoneWithCode = '$_countryCode $_phoneNumber';

        // Check if we need to update company with new case codes
        if (_selectedCompany.value != null && _selectedCompany.value!.usesCaseCode) {
          final inputCodes = _assignedCaseCodes.value;
          final currentCompanyCodes = Set<String>.from(_selectedCompany.value!.caseCodes);
          bool companyUpdated = false;

          for (var code in inputCodes) {
            if (!currentCompanyCodes.contains(code)) {
              currentCompanyCodes.add(code);
              companyUpdated = true;
            }
          }

          if (companyUpdated) {
            final updatedCompany = _selectedCompany.value!.copyWith(
              caseCodes: currentCompanyCodes.toList(),
            );
            if (mounted) {
              await context.read<CompanyProvider>().updateCompany(updatedCompany);
            }
          }
        }

        final customer = CustomerEntity(
          id:
              widget.customer?.id ??
              DateTime.now().millisecondsSinceEpoch.toString(),
          name: _fullName,
          firstName: _firstNameController.text.trim(),
          lastName: _lastNameController.text.trim(),
          phone: phoneWithCode,
          companyId: _selectedCompany.value?.id,
          companyName: _selectedCompany.value?.companyName,
          assignedCaseCodes: _selectedCompany.value?.usesCaseCode == true
              ? _assignedCaseCodes.value
              : [],
          // Not on this form, so carry them over instead of resetting them.
          email: widget.customer?.email,
          status: widget.customer?.status ?? 'ACTIVE',
          createdAt: widget.customer?.createdAt ?? DateTime.now(),
        );

        debugPrint('Saving customer: ${customer.name}');

        if (mounted) {
          if (widget.customer != null) {
            await context.read<CustomerProvider>().updateCustomer(customer);
            if (mounted) {
              final changeSummary = ChangeDiffHelper.describeCustomerChanges(
                widget.customer!,
                customer,
              );
              
              await ActivityLogger.log(
                context,
                title: 'Customer Updated',
                message: changeSummary != null
                    ? 'Customer ${customer.name} updated: $changeSummary.'
                    : 'Customer ${customer.name} has been updated.',
                relatedId: customer.id,
              );
            }
          } else {
            await context.read<CustomerProvider>().addCustomer(customer);
            if (mounted) {
              await ActivityLogger.log(
                context,
                title: 'Customer Added',
                message: 'Customer ${customer.name} has been added.',
                relatedId: customer.id,
              );
            }
          }
        }

        if (mounted) {
          Navigator.pop(context, customer);
        }
      } catch (e) {
        debugPrint('Error saving customer: $e');
        if (mounted) {
          AppSnackBar.showError(context, 'Error saving customer: $e');
        }
      } finally {
        if (mounted) {
          _isSaving.value = false;
        }
      }
    }
  }

  void _addCaseCode() {
    final typed = _newCaseCodeController.text.trim();
    if (typed.isEmpty) return;

    bool matches(String code) => code.toLowerCase() == typed.toLowerCase();

    if (_assignedCaseCodes.value.any(matches)) {
      // The text stays so the user can see and correct what they typed.
      AppSnackBar.showWarning(
        context,
        'Case code $typed is already assigned to this customer.',
      );
      return;
    }

    // Reuse the company's own spelling instead of adding a second version.
    final existing = _selectedCompany.value?.caseCodes
        .where(matches)
        .firstOrNull;
    _assignedCaseCodes.value = [
      ..._assignedCaseCodes.value,
      existing ?? typed,
    ];
    _newCaseCodeController.clear();
    if (existing != null) {
      AppSnackBar.showWarning(
        context,
        'Case code $existing already exists for this company, so it was '
        'selected in the list.',
      );
    }
  }

  void _toggleCaseCode(String code, bool? selected) {
    if (selected == true) {
      if (!_assignedCaseCodes.value.contains(code)) {
        _assignedCaseCodes.value = [..._assignedCaseCodes.value, code];
      }
    } else {
      _assignedCaseCodes.value = _assignedCaseCodes.value
          .where((c) => c != code)
          .toList();
    }
  }

  /// Everything the user can edit, for the unsaved-changes warning on back.
  List<Object?> _editableFields() => [
    _firstNameController,
    _lastNameController,
    _countryCode,
    _phoneController,
    _selectedCompany.value?.id,
    _assignedCaseCodes,
    _newCaseCodeController,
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.customer == null ? 'Add Customer' : 'Edit Customer'),
      ),
      body: ValueListenableBuilder<bool>(
        valueListenable: _isLoadingCompanies,
        builder: (context, isLoadingCompanies, _) {
          return isLoadingCompanies
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: _formKey,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 800),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            ResponsiveLayout(
                              mobile: Column(
                                children: [
                                  _buildPersonalDetailsSection(),
                                  const SizedBox(height: 16),
                                  _buildCompanySection(),
                                ],
                              ),
                              desktop: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _buildPersonalDetailsSection(),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(child: _buildCompanySection()),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              child: ValueListenableBuilder<bool>(
                                valueListenable: _isSaving,
                                builder: (context, isSaving, _) {
                                  return ElevatedButton(
                                    onPressed: isSaving ? null : _saveCustomer,
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 16,
                                      ),
                                    ),
                                    child: isSaving
                                        ? const SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Text('Save Customer'),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
        },
      ),
    );
  }

  Widget _buildPersonalDetailsSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Personal Details',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _firstNameController,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: const [CapitalizeFirstLetterFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'First Name *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Enter first name';
                      }
                      return hasLetter(value)
                          ? null
                          : 'First name must contain at least one letter';
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextFormField(
                    controller: _lastNameController,
                    textCapitalization: TextCapitalization.words,
                    inputFormatters: const [CapitalizeFirstLetterFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Last Name',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (value) =>
                        value == null || value.trim().isEmpty || hasLetter(value)
                        ? null
                        : 'Last name must contain at least one letter',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phoneController,
              decoration: InputDecoration(
                labelText: 'Mobile Number *',
                border: const OutlineInputBorder(),
                prefixIcon: InkWell(
                  onTap: () {
                    showCountryPicker(
                      context: context,
                      showPhoneCode: true,
                      onSelect: (Country country) {
                        setState(() {
                          _countryCode = '+${country.phoneCode}';
                        });
                      },
                      countryListTheme: CountryListThemeData(
                        borderRadius: BorderRadius.circular(20),
                        inputDecoration: const InputDecoration(
                          labelText: 'Search',
                          hintText: 'Start typing to search',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _countryCode,
                          style: const TextStyle(
                            fontSize: 15,
                            color: Color(0xFF334155),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_drop_down,
                          color: Colors.grey[600],
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: _validatePhone,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompanySection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Company Association',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ValueListenableBuilder<List<CompanyEntity>>(
              valueListenable: _availableCompanies,
              builder: (context, availableCompanies, _) {
                return ValueListenableBuilder<CompanyEntity?>(
                  valueListenable: _selectedCompany,
                  builder: (context, selectedCompany, _) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppDropdownFormField<CompanyEntity>(
                          initialValue: selectedCompany,
                          decoration: const InputDecoration(
                            labelText: 'Select Company',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.business),
                            helperText:
                                'Select "None" for independent travelers',
                          ),
                          items: [
                            const DropdownMenuItem<CompanyEntity>(
                              value: null,
                              child: Text('None / Independent'),
                            ),
                            ...availableCompanies.map((company) {
                              return DropdownMenuItem<CompanyEntity>(
                                value: company,
                                child: Text(company.companyName),
                              );
                            }),
                          ],
                          onChanged: (CompanyEntity? newValue) {
                            _selectedCompany.value = newValue;
                            // Clear assigned case codes if company changes or is removed
                            if (newValue == null || !newValue.usesCaseCode) {
                              _assignedCaseCodes.value = [];
                            }
                            _searchCaseCodeController.clear();
                            _caseCodeQuery.value = '';
                          },
                        ),

                        if (selectedCompany != null &&
                            selectedCompany.usesCaseCode) ...[
                          const SizedBox(height: 24),
                          const Divider(),
                          const SizedBox(height: 8),
                          Text(
                            'Assigned Case Codes (${selectedCompany.caseCodeLabel ?? 'Code'})',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _newCaseCodeController,
                            decoration: InputDecoration(
                              labelText: 'Add New Case Code',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.confirmation_number_outlined),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.add_circle, color: Colors.blue),
                                onPressed: _addCaseCode,
                              ),
                            ),
                            textCapitalization: TextCapitalization.characters,
                            onFieldSubmitted: (_) => _addCaseCode(),
                          ),
                          const SizedBox(height: 12),
                          if (selectedCompany.caseCodes.isEmpty)
                            const Text(
                              'This company has no predefined case codes.',
                              style: TextStyle(color: Colors.grey),
                            ),

                          ValueListenableBuilder<List<String>>(
                            valueListenable: _assignedCaseCodes,
                            builder: (context, assignedCaseCodes, _) {
                              // Combine company case codes with any new ones added during this session
                              final allCodes = (Set<String>.from(selectedCompany.caseCodes)
                                ..addAll(assignedCaseCodes)).toList()
                                ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
                              
                              if (allCodes.isEmpty) {
                                return const SizedBox.shrink();
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _searchCaseCodeController,
                                    decoration: const InputDecoration(
                                      labelText: 'Search Case Codes',
                                      hintText: 'Type to filter...',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.search),
                                    ),
                                    onChanged: (val) => _caseCodeQuery.value = val,
                                  ),
                                  const SizedBox(height: 12),
                                  ValueListenableBuilder<String>(
                                    valueListenable: _caseCodeQuery,
                                    builder: (context, query, _) {
                                      final filteredCodes = allCodes
                                          .where((code) => code.toLowerCase().contains(query.toLowerCase()))
                                          .toList();
                                      
                                      if (filteredCodes.isEmpty) {
                                        return const Padding(
                                          padding: EdgeInsets.symmetric(vertical: 8.0),
                                          child: Text(
                                            'No matching case codes found.',
                                            style: TextStyle(
                                              color: Colors.grey,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                        );
                                      }
                                      
                                      return Column(
                                        children: filteredCodes.map((code) {
                                          return CheckboxListTile(
                                            title: Text(code),
                                            value: assignedCaseCodes.contains(code),
                                            onChanged: (bool? value) =>
                                                _toggleCaseCode(code, value),
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                          );
                                        }).toList(),
                                      );
                                    },
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ],
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
