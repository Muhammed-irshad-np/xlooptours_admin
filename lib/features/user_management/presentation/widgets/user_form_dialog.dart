import 'package:flutter/material.dart';
import 'package:xloop_invoice/core/utils/app_snack_bar.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../../../core/rbac/rbac_manager.dart';
import '../../../../core/utils/activity_logger.dart';
import '../../../../core/utils/input_validators.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../employee/domain/entities/employee_entity.dart';
import '../../../employee/presentation/providers/employee_provider.dart';
import '../../domain/entities/managed_user_entity.dart';
import '../providers/user_management_provider.dart';
import '../../../../core/widgets/confirm_save_dialog.dart';
import '../../../../core/utils/capitalize_first_letter_formatter.dart';
import 'package:xloop_invoice/core/widgets/app_dropdown.dart';

class UserFormDialog extends StatefulWidget {
  final ManagedUserEntity? userToEdit;

  const UserFormDialog({super.key, this.userToEdit});

  @override
  State<UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<UserFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _emailController;

  /// The login email filled in from the linked employee, if any.
  String _suggestedEmail = '';
  late TextEditingController _nameController;
  late TextEditingController _passwordController;
  String? _selectedRoleId;
  String? _selectedEmployeeId;
  /// Display name the admin typed, restored when the employee is unlinked.
  String? _ownName;
  bool _isActive = true;
  bool _obscurePassword = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final user = widget.userToEdit;
    _emailController = TextEditingController(text: user?.email ?? '');
    _nameController = TextEditingController(text: user?.displayName ?? '');
    _passwordController = TextEditingController();
    _selectedRoleId = user?.roleId;
    _selectedEmployeeId = user?.employeeId;
    _ownName = user?.ownDisplayName ??
        (user != null && !user.hasEmployeeLink ? user.displayName : null);
    _isActive = user?.isActive ?? true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final emp = context.read<EmployeeProvider>();
      if (emp.employees.isEmpty) {
        emp.fetchAllEmployees();
      }
    });
  }

  /// True when the user being edited is the account currently signed in.
  bool get _isEditingSelf {
    final user = widget.userToEdit;
    final me = context.read<AuthProvider>().user;
    if (user == null || me == null) return false;
    if (me.id == user.uid) return true;
    final myEmail = me.email?.trim().toLowerCase();
    return myEmail != null &&
        myEmail.isNotEmpty &&
        myEmail == user.email.trim().toLowerCase();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _nameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Employee link only attaches HR identity (photo, name).
  /// Login email is separate: it is the Firebase Auth username.
  /// We prefill name/email from employee as a convenience when creating —
  /// admin can still change the login email before saving.
  /// An email the admin typed is kept; one we suggested follows the employee.
  void _suggestEmail(String email) {
    final current = _emailController.text.trim();
    if (current.isNotEmpty && current != _suggestedEmail) return;
    _suggestedEmail = email;
    _emailController.text = email;
  }

  void _onEmployeeSelected(String? employeeId, List<EmployeeEntity> employees) {
    setState(() => _selectedEmployeeId = employeeId);
    if (employeeId == null) {
      // Unlinking drops the employee's name in favour of the admin's own.
      final own = _ownNameOrNull;
      if (own != null) _nameController.text = own;
      if (widget.userToEdit == null) _suggestEmail('');
      return;
    }
    if (widget.userToEdit != null)
      return; // editing: don't overwrite login email

    EmployeeEntity? match;
    for (final e in employees) {
      if (e.id == employeeId) {
        match = e;
        break;
      }
    }
    if (match == null) return;
    _nameController.text = match.fullName;
    _suggestEmail(match.email.trim().toLowerCase());
  }

  String? _selectedEmployeeContactEmail(List<EmployeeEntity> employees) {
    if (_selectedEmployeeId == null) return null;
    for (final e in employees) {
      if (e.id == _selectedEmployeeId) {
        final mail = e.email.trim();
        return mail.isEmpty ? null : mail;
      }
    }
    return null;
  }

  String? _employeeName(List<EmployeeEntity> employees) {
    if (_selectedEmployeeId == null) return null;
    for (final e in employees) {
      if (e.id == _selectedEmployeeId) return e.fullName;
    }
    return widget.userToEdit?.employeeName;
  }

  String? get _ownNameOrNull {
    final own = _ownName?.trim() ?? '';
    return own.isEmpty ? null : own;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    // Build role name for display
    final roles = context.read<UserManagementProvider>().roles;
    String roleName = _selectedRoleId ?? '';
    for (final r in roles) {
      if (r.id == _selectedRoleId) {
        roleName = r.name;
        break;
      }
    }

    final employees = context.read<EmployeeProvider>().employees;
    final empName = _employeeName(employees);

    // Show confirmation dialog with user details
    final sections = <ConfirmDetailSection>[
      ConfirmDetailSection(
        title: 'User Details',
        icon: Icons.person_outline,
        entries: [
          ConfirmDetailEntry(
            label: 'Display Name',
            value: _nameController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Login Email',
            value: _emailController.text.trim(),
          ),
          ConfirmDetailEntry(
            label: 'Role',
            value: roleName,
          ),
          if (empName != null)
            ConfirmDetailEntry(
              label: 'Linked Employee',
              value: empName,
            ),
          if (widget.userToEdit != null)
            ConfirmDetailEntry(
              label: 'Status',
              value: _isActive ? 'Active' : 'Inactive',
            ),
        ],
      ),
    ];

    final confirmed = await showConfirmSaveDialog(
      context: context,
      title: widget.userToEdit == null
          ? 'Confirm Create User'
          : 'Confirm Update User',
      entityName: _nameController.text.trim(),
      sections: sections,
    );
    if (confirmed != true) return;

    if (!mounted) return;
    setState(() => _isSubmitting = true);

    final provider = context.read<UserManagementProvider>();
    final employeeName = empName;
    bool success;

    if (widget.userToEdit != null) {
      String roleName = _selectedRoleId!;
      for (final r in provider.roles) {
        if (r.id == _selectedRoleId) {
          roleName = r.name;
          break;
        }
      }

      final roleId = RbacManager.normalizeRoleId(_selectedRoleId);
      String? photoUrl = widget.userToEdit!.photoUrl;
      for (final e in employees) {
        if (e.id == _selectedEmployeeId) {
          photoUrl = e.imageUrl;
          break;
        }
      }
      if (_selectedEmployeeId == null) photoUrl = null;

      // Login email is never taken from the employee link. It only changes
      // through _LoginEmailFixSection, which keeps _emailController in sync.
      final updatedUser = ManagedUserEntity(
        uid: widget.userToEdit!.uid,
        email: _emailController.text.trim(),
        displayName: _nameController.text.trim(),
        roleId: roleId,
        roleName: roleName,
        isActive: _isActive,
        createdAt: widget.userToEdit!.createdAt,
        createdBy: widget.userToEdit!.createdBy,
        employeeId: _selectedEmployeeId,
        employeeName: employeeName,
        ownDisplayName: _ownNameOrNull,
        photoUrl: photoUrl,
        lastLoginAt: widget.userToEdit!.lastLoginAt,
        lastActiveAt: widget.userToEdit!.lastActiveAt,
        lastLogoutAt: widget.userToEdit!.lastLogoutAt,
        sessionActive: widget.userToEdit!.sessionActive,
        loginCount: widget.userToEdit!.loginCount,
      );
      success = await provider.editUser(updatedUser);
    } else {
      success = await provider.createNewUser(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
        displayName: _nameController.text.trim(),
        roleId: RbacManager.normalizeRoleId(_selectedRoleId),
        employeeId: _selectedEmployeeId,
        employeeName: employeeName,
        ownDisplayName: _ownNameOrNull,
      );
    }

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (success) {
        final emailVal = _emailController.text.trim();
        final uidVal = widget.userToEdit?.uid;
        await ActivityLogger.log(
          context,
          title: widget.userToEdit != null ? 'User Updated' : 'User Created',
          message: widget.userToEdit != null
              ? 'User $emailVal has been updated.'
              : 'User $emailVal has been created.',
          relatedId: uidVal,
        );
        if (mounted) {
          Navigator.pop(context);
          AppSnackBar.showSuccess(context, widget.userToEdit != null ? 'User updated successfully' : 'User created successfully');
        }
      } else {
        AppSnackBar.showError(context, provider.errorMessage ?? 'An error occurred');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.userToEdit != null;
    final roles = context.watch<UserManagementProvider>().roles;
    final employeeProvider = context.watch<EmployeeProvider>();
    // External staff are contracted third parties — they never get an app
    // login, so they are not offered here.
    final employees = employeeProvider.employees
        .where((e) => e.isActive && e.isInternal)
        .toList()
      ..sort((a, b) => a.fullName.compareTo(b.fullName));

    // Employees already linked to another login (exclude current user when editing)
    final linkedElsewhere = <String>{};
    for (final u in context.watch<UserManagementProvider>().users) {
      if (u.employeeId == null || u.employeeId!.isEmpty) continue;
      if (isEditing && u.uid == widget.userToEdit!.uid) continue;
      linkedElsewhere.add(u.employeeId!);
    }

    final selectableEmployees = employees
        .where(
          (e) => !linkedElsewhere.contains(e.id) || e.id == _selectedEmployeeId,
        )
        .toList();

    // Logins are only issued to company employees, so a link is mandatory.
    // Legacy accounts created before this rule can still be edited unlinked.
    final employeeRequired = !isEditing ||
        (widget.userToEdit!.employeeId?.isNotEmpty ?? false);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
      child: Container(
        width: 480.w,
        padding: EdgeInsets.all(24.w),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isEditing ? 'Edit User' : 'Create New User',
                      style: GoogleFonts.notoSans(
                        fontSize: 18.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0B0F1A),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(),
                SizedBox(height: 12.h),

                // Link to employee
                Text(
                  employeeRequired
                      ? 'Link to employee *'
                      : 'Link to employee',
                  style: GoogleFonts.notoSans(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                ),
                SizedBox(height: 8.h),
                AppDropdownFormField<String?>(
                  // ignore: deprecated_member_use
                  value: _selectedEmployeeId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Employee',
                    errorMaxLines: 3,
                    hintText: 'Select an employee',
                    prefixIcon: const Icon(Icons.badge_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    helperText:
                        'Photo & name come from the employee. Login email is separate.',
                  ),
                  items: [
                    if (!employeeRequired)
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('— Not linked —'),
                      ),
                    ...selectableEmployees.map((e) {
                      final label = e.email.isNotEmpty
                          ? '${e.fullName} (${e.position}) · ${e.email}'
                          : '${e.fullName} (${e.position})';
                      return DropdownMenuItem<String?>(
                        value: e.id,
                        child: Text(label, overflow: TextOverflow.ellipsis),
                      );
                    }),
                  ],
                  onChanged: (val) =>
                      _onEmployeeSelected(val, selectableEmployees),
                  validator: (val) {
                    if (!employeeRequired || (val != null && val.isNotEmpty)) {
                      return null;
                    }
                    if (!employeeProvider.isLoading &&
                        selectableEmployees.isEmpty) {
                      return 'No unlinked employees available. Add the employee first.';
                    }
                    return 'Select an employee to link';
                  },
                ),
                if (employeeProvider.isLoading)
                  Padding(
                    padding: EdgeInsets.only(top: 8.h),
                    child: const LinearProgressIndicator(minHeight: 2),
                  ),
                Builder(
                  builder: (_) {
                    final contact = _selectedEmployeeContactEmail(
                      selectableEmployees,
                    );
                    if (contact == null) return const SizedBox.shrink();
                    return Padding(
                      padding: EdgeInsets.only(top: 6.h),
                      child: Text(
                        'Employee contact email: $contact',
                        style: GoogleFonts.notoSans(
                          fontSize: 11.sp,
                          color: const Color(0xFF94A3B8),
                        ),
                      ),
                    );
                  },
                ),
                SizedBox(height: 16.h),

                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  inputFormatters: const [CapitalizeFirstLetterFormatter()],
                  onChanged: (val) => _ownName = val,
                  decoration: InputDecoration(
                    labelText: 'Display name',
                    errorMaxLines: 3,
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                  ),
                  validator: (val) =>
                      InputValidators.personName(val, label: 'Display name'),
                ),
                SizedBox(height: 16.h),

                if (!isEditing)
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Login email (username)',
                      errorMaxLines: 3,
                      helperMaxLines: 3,
                      prefixIcon: const Icon(Icons.email_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      helperText:
                          'What they type at login. Linking an employee only fills this if empty — it is not the employee contact email.',
                    ),
                    validator: (val) =>
                        InputValidators.email(val, label: 'Login email'),
                  )
                else
                  _LoginEmailFixSection(
                    uid: widget.userToEdit!.uid,
                    currentEmail: _emailController.text.trim(),
                    onEmailChanged: (email) =>
                        setState(() => _emailController.text = email),
                  ),
                SizedBox(height: 16.h),

                if (!isEditing) ...[
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      errorMaxLines: 3,
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                    ),
                    validator: InputValidators.password,
                  ),
                  SizedBox(height: 16.h),
                ],

                AppDropdownFormField<String>(
                  // ignore: deprecated_member_use
                  value: _selectedRoleId,
                  decoration: InputDecoration(
                    labelText: 'Role',
                    prefixIcon: const Icon(Icons.admin_panel_settings_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                  ),
                  items: roles.map((role) {
                    return DropdownMenuItem<String>(
                      value: role.id,
                      child: Text(role.name),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => _selectedRoleId = val),
                  validator: (val) => val == null ? 'Select a role' : null,
                ),
                SizedBox(height: 16.h),

                if (isEditing) ...[
                  SwitchListTile(
                    title: const Text('Active Account'),
                    subtitle: Text(
                      _isEditingSelf
                          ? 'You cannot disable your own account'
                          : _isActive
                              ? 'User can sign in'
                              : 'Account is deactivated',
                    ),
                    value: _isActive,
                    activeThumbColor: const Color(0xFF13B1F2),
                    onChanged: _isEditingSelf
                        ? null
                        : (val) => setState(() => _isActive = val),
                  ),
                  SizedBox(height: 8.h),
                ],

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    SizedBox(width: 12.w),
                    ElevatedButton(
                      onPressed: _isSubmitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF13B1F2),
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(
                          horizontal: 24.w,
                          vertical: 12.h,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                      ),
                      child: _isSubmitting
                          ? SizedBox(
                              width: 20.w,
                              height: 20.h,
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(isEditing ? 'Save Changes' : 'Create User'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows stored login email and lets admin fix it if it was wrongly
/// overwritten when linking an employee (Auth password login is unchanged).
class _LoginEmailFixSection extends StatefulWidget {
  final String uid;
  final String currentEmail;

  /// Called with the saved email so the parent form shows and saves it.
  final ValueChanged<String> onEmailChanged;

  const _LoginEmailFixSection({
    required this.uid,
    required this.currentEmail,
    required this.onEmailChanged,
  });

  @override
  State<_LoginEmailFixSection> createState() => _LoginEmailFixSectionState();
}

class _LoginEmailFixSectionState extends State<_LoginEmailFixSection> {
  late final TextEditingController _controller;
  bool _expanded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final email = _controller.text.trim().toLowerCase();
    if (!InputValidators.isValidEmail(email)) {
      AppSnackBar.showWarning(context, 'Enter a valid login email');
      return;
    }
    if (email == widget.currentEmail.trim().toLowerCase()) {
      AppSnackBar.showWarning(context, 'This is already the login email');
      return;
    }
    setState(() => _saving = true);
    final ok = await context.read<UserManagementProvider>().changeLoginEmail(
      uid: widget.uid,
      newEmail: email,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    final provider = context.read<UserManagementProvider>();
    if (ok) {
      widget.onEmailChanged(email);
      AppSnackBar.showSuccess(context, 'Login email updated in User Management');
      setState(() => _expanded = false);
    } else {
      AppSnackBar.showError(context, provider.errorMessage ?? 'Failed to update');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Login email (username)',
            style: GoogleFonts.notoSans(
              fontSize: 12.sp,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF64748B),
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            widget.currentEmail,
            style: GoogleFonts.notoSans(
              fontSize: 14.sp,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            'This is their sign-in username. Use @ on the user list (or expand below) to change it in Firebase Auth.',
            style: GoogleFonts.notoSans(
              fontSize: 11.sp,
              color: const Color(0xFF94A3B8),
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? 'Cancel' : 'Change login email',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (_expanded) ...[
            TextFormField(
              controller: _controller,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'New login email',
                hintText: 'Enter your new email address',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8.r),
                ),
              ),
            ),
            SizedBox(height: 8.h),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF13B1F2),
                  foregroundColor: Colors.white,
                ),
                child: _saving
                    ? SizedBox(
                        width: 18.w,
                        height: 18.h,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Update login email'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
