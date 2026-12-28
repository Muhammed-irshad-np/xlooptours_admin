import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:provider/provider.dart';
import '../features/auth/presentation/providers/auth_provider.dart';
import '../core/utils/activity_logger.dart';
import '../features/company/domain/entities/company_entity.dart';
import '../features/company/domain/services/company_search.dart';
import '../features/company/presentation/providers/company_provider.dart';
import '../widgets/responsive_layout.dart';

class CompaniesScreen extends StatefulWidget {
  final Function(CompanyEntity)? onCompanySelected;
  final bool isSelectionMode;

  const CompaniesScreen({
    super.key,
    this.onCompanySelected,
    this.isSelectionMode = false,
  });

  @override
  State<CompaniesScreen> createState() => _CompaniesScreenState();
}

class _CompaniesScreenState extends State<CompaniesScreen> {
  bool _showInactive = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CompanyProvider>().loadCompanies();
    });
  }

  Future<void> _deleteCompany(CompanyEntity company) async {
    final isAdmin = context.read<AuthProvider>().user?.isAdmin ?? false;
    if (!isAdmin) {
      AppSnackBar.showWarning(context, 'Only admins can delete companies.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Company'),
        content: Text(
          'Are you sure you want to delete ${company.companyName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final success = await context.read<CompanyProvider>().deleteCompany(
        company.id,
      );
      if (!mounted) return;
      if (success) {
        await ActivityLogger.log(
          context,
          title: 'Company Deleted',
          message: 'Company ${company.companyName} has been deleted.',
          relatedId: company.id,
        );
      } else {
        final error = context.read<CompanyProvider>().errorMessage;
        AppSnackBar.showError(context, 'Failed to delete company: $error');
      }
    }
  }

  Future<void> _toggleCompanyStatus(
    CompanyEntity company,
    bool isActive,
  ) async {
    final updatedCompany = CompanyEntity(
      id: company.id,
      companyName: company.companyName,
      email: company.email,
      country: company.country,
      vatRegisteredInKSA: company.vatRegisteredInKSA,
      taxRegistrationNumber: company.taxRegistrationNumber,
      city: company.city,
      streetAddress: company.streetAddress,
      buildingNumber: company.buildingNumber,
      district: company.district,
      addressAdditionalNumber: company.addressAdditionalNumber,
      postalCode: company.postalCode,
      usesCaseCode: company.usesCaseCode,
      caseCodeLabel: company.caseCodeLabel,
      caseCodes: company.caseCodes,
      status: isActive ? 'ACTIVE' : 'INACTIVE',
      createdAt: company.createdAt,
    );

    if (mounted) {
      final success = await context.read<CompanyProvider>().updateCompany(
        updatedCompany,
      );
      if (!mounted) return;
      if (success) {
        await ActivityLogger.log(
          context,
          title: 'Company Status Updated',
          message:
              'Company ${company.companyName} is now ${updatedCompany.status}.',
          relatedId: company.id,
        );
      } else {
        final error = context.read<CompanyProvider>().errorMessage;
        AppSnackBar.showError(context, 'Failed to update status: $error');
      }
    }
  }

  Future<void> _navigateToForm(CompanyEntity? company) async {
    final result = await context.push<CompanyEntity>(
      '/companies/form',
      extra: company,
    );

    if (result != null && mounted) {
      context.read<CompanyProvider>().loadCompanies();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSuperAdmin = context.watch<AuthProvider>().user?.isSuperAdmin ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Companies'),
        actions: [
          Row(
            children: [
              Text(
                'Show Inactive',
                style: TextStyle(fontSize: 10, color: Colors.grey[600]),
              ),
              Transform.scale(
                scale: 0.7,
                child: Switch(
                  value: _showInactive,
                  onChanged: (val) {
                    setState(() {
                      _showInactive = val;
                    });
                  },
                ),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _navigateToForm(null),
            tooltip: 'Add Company',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchField(),
          Expanded(child: _buildCompanies(isSuperAdmin)),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Search by company name, ID, VAT number, email...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: 'Clear search',
                  onPressed: () => setState(() {
                    _searchController.clear();
                    _searchQuery = '';
                  }),
                ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
        ),
        onChanged: (value) => setState(() => _searchQuery = value.trim()),
      ),
    );
  }

  Widget _buildCompanies(bool isSuperAdmin) {
    return Consumer<CompanyProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading && provider.companies.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.errorMessage != null && provider.companies.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Error: ${provider.errorMessage}',
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: provider.loadCompanies,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }

          final companies = provider.companies;
          final filteredCompanies = companies.where((c) {
            // A search covers both statuses, so an inactive company is found
            // too instead of being added a second time.
            if (_searchQuery.isNotEmpty) {
              return companyMatchesSearch(c, _searchQuery);
            }
            if (_showInactive) return c.status == 'INACTIVE';
            return c.status == 'ACTIVE';
          }).toList();

          if (filteredCompanies.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.business, size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(
                    companies.isEmpty
                        ? 'No companies yet'
                        : _searchQuery.isNotEmpty
                        ? 'No companies match your search'
                        : 'No companies match the filter',
                    style: const TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  const SizedBox(height: 8),
                  if (companies.isEmpty)
                    ElevatedButton.icon(
                      onPressed: () => _navigateToForm(null),
                      icon: const Icon(Icons.add),
                      label: const Text('Add First Company'),
                    ),
                ],
              ),
            );
          }

          return ResponsiveLayout(
            mobile: ListView.builder(
              itemCount: filteredCompanies.length,
              padding: const EdgeInsets.all(8),
              itemBuilder: (context, index) =>
                  _buildCompanyCard(filteredCompanies[index], isSuperAdmin),
            ),
            desktop: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 400,
                childAspectRatio: 1.3,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
              ),
              itemCount: filteredCompanies.length,
              itemBuilder: (context, index) =>
                  _buildCompanyCard(filteredCompanies[index], isSuperAdmin),
            ),
          );
        },
    );
  }

  Widget _buildCompanyCard(CompanyEntity company, bool isSuperAdmin) {
    bool isActive = company.status == 'ACTIVE';

    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          if (widget.isSelectionMode) {
            Navigator.pop(context, company);
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Left: Logo
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.business,
                      color: Colors.blue,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Middle: Company Info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          company.companyName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        if (company.city != null ||
                            company.streetAddress != null)
                          Text(
                            '${company.streetAddress ?? ''}${company.streetAddress != null && company.city != null ? ', ' : ''}${company.city ?? ''}',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (company.usesCaseCode)
                          Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${company.caseCodes.length} Case Codes',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.deepOrange,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Top Right: Menu
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.remove_red_eye,
                          color: Colors.blue,
                        ),
                        onPressed: () => _showDetails(company),
                        tooltip: 'View Details',
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert),
                        onSelected: (value) async {
                          if (value == 'edit') {
                            _navigateToForm(company);
                          } else if (value == 'delete') {
                            _deleteCompany(company);
                          } else if (value == 'copy_link') {
                            final String link =
                                '${Uri.base.origin}/register?companyId=${company.id}';

                            await Clipboard.setData(ClipboardData(text: link));
                            if (mounted) {
                              AppSnackBar.showSuccess(context, 'Registration link copied to clipboard!');
                            }
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'copy_link',
                            child: Row(
                              children: [
                                Icon(Icons.link, size: 20),
                                SizedBox(width: 8),
                                Text('Copy Link'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit, size: 20),
                                SizedBox(width: 8),
                                Text('Edit'),
                              ],
                            ),
                          ),
                          if (isSuperAdmin)
                            const PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete, color: Colors.red, size: 20),
                                  SizedBox(width: 8),
                                  Text(
                                    'Delete',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),

              const Spacer(),
              const Divider(height: 24),

              // Bottom Section: Status Toggle
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? Colors.green.withOpacity(0.1)
                          : Colors.grey.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: isActive ? Colors.green : Colors.grey,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isActive ? 'Active' : 'Inactive',
                          style: TextStyle(
                            color: isActive
                                ? Colors.green[700]
                                : Colors.grey[600],
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 24,
                    child: Switch(
                      value: isActive,
                      activeThumbColor: Colors.white,
                      activeTrackColor: Colors.green,
                      inactiveThumbColor: Colors.white,
                      inactiveTrackColor: Colors.grey[300],
                      trackOutlineColor: WidgetStateProperty.all(
                        Colors.transparent,
                      ),
                      onChanged: (val) => _toggleCompanyStatus(company, val),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetails(CompanyEntity company) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          width: 500,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Company Details',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(height: 32),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildDetailRow(
                        'Company Name',
                        company.companyName,
                        Icons.business,
                      ),
                      if (company.email != null)
                        _buildDetailRow('Email', company.email!, Icons.email),
                      _buildDetailRow(
                        'VAT Treatment',
                        company.vatRegisteredInKSA
                            ? 'VAT registered in KSA'
                            : 'Not VAT registered in KSA',
                        Icons.receipt_long,
                      ),
                      if (company.taxRegistrationNumber != null)
                        _buildDetailRow(
                          'VAT Number',
                          company.taxRegistrationNumber!,
                          Icons.receipt,
                        ),
                      // The address, in the order of the company form.
                      _buildDetailRow(
                        'Country',
                        company.country ?? '',
                        Icons.flag,
                      ),
                      _buildDetailRow(
                        'City',
                        company.city ?? '',
                        Icons.location_city,
                      ),
                      _buildDetailRow(
                        'Street address',
                        company.streetAddress ?? '',
                        Icons.location_on,
                      ),
                      _buildDetailRow(
                        'Building number',
                        company.buildingNumber ?? '',
                        Icons.home,
                      ),
                      _buildDetailRow(
                        'District',
                        company.district ?? '',
                        Icons.map,
                      ),
                      _buildDetailRow(
                        'Address additional number',
                        company.addressAdditionalNumber ?? '',
                        Icons.add_location_alt,
                      ),
                      _buildDetailRow(
                        'Postal code',
                        company.postalCode ?? '',
                        Icons.local_post_office,
                      ),
                      if (company.usesCaseCode)
                        _buildDetailRow(
                          'Case Code Label',
                          company.caseCodeLabel ?? '',
                          Icons.label_outline,
                        ),
                      if (company.usesCaseCode)
                        _buildDetailRow(
                          'Case Codes',
                          company.caseCodes.join(', '),
                          Icons.list,
                        ),
                      _buildDetailRow(
                        'Status',
                        company.status,
                        Icons.info_outline,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.grey),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
