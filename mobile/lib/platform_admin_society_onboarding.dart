import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'registration_api.dart';

class PlatformAdminSocietyOnboardingScreen extends StatefulWidget {
  const PlatformAdminSocietyOnboardingScreen({
    super.key,
    required this.api,
    required this.sessionToken,
  });

  final RegistrationApi api;
  final String sessionToken;

  @override
  State<PlatformAdminSocietyOnboardingScreen> createState() =>
      _PlatformAdminSocietyOnboardingScreenState();
}

class _PlatformAdminSocietyOnboardingScreenState
    extends State<PlatformAdminSocietyOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _societyCode = TextEditingController();
  final _societyName = TextEditingController();
  final _registrationNumber = TextEditingController();
  final _contactPerson = TextEditingController();
  final _contactEmail = TextEditingController();
  final _contactPhone = TextEditingController();
  final _physicalLine1 = TextEditingController();
  final _physicalLine2 = TextEditingController();
  final _physicalLocality = TextEditingController();
  final _physicalProvince = TextEditingController();
  final _physicalPostalCode = TextEditingController();
  final _spaceName = TextEditingController();
  final _spaceDescription = TextEditingController();
  final _monthlyFee = TextEditingController();
  final _joiningFee = TextEditingController();
  final _feesEffectiveFrom = TextEditingController();
  final _bankName = TextEditingController();
  final _accountName = TextEditingController();
  final _accountNumber = TextEditingController();
  final _branchCode = TextEditingController();
  final _reason = TextEditingController();
  final _postalLine1 = TextEditingController();
  final _postalLine2 = TextEditingController();
  final _postalLocality = TextEditingController();
  final _postalProvince = TextEditingController();
  final _postalPostalCode = TextEditingController();

  final List<_OfficerDraft> _officers = [_OfficerDraft()];
  List<Map<String, dynamic>> _roles = [];
  List<Map<String, dynamic>> _onboardingSocieties = [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isDiscoverable = false;
  bool _postalSameAsPhysical = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    _feesEffectiveFrom.text = today;
    _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _societyCode,
      _societyName,
      _registrationNumber,
      _contactPerson,
      _contactEmail,
      _contactPhone,
      _physicalLine1,
      _physicalLine2,
      _physicalLocality,
      _physicalProvince,
      _physicalPostalCode,
      _spaceName,
      _spaceDescription,
      _monthlyFee,
      _joiningFee,
      _feesEffectiveFrom,
      _bankName,
      _accountName,
      _accountNumber,
      _branchCode,
      _reason,
      _postalLine1,
      _postalLine2,
      _postalLocality,
      _postalProvince,
      _postalPostalCode,
    ]) {
      controller.dispose();
    }
    for (final officer in _officers) {
      officer.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        widget.api.listPlatformAdminOfficeRoles(widget.sessionToken),
        widget.api.listPlatformAdminOnboardingSocieties(widget.sessionToken),
      ]);
      if (!mounted) return;
      setState(() {
        _roles = results[0];
        _onboardingSocieties = results[1];
      });
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _createSociety() async {
    if (!_formKey.currentState!.validate()) return;
    final roleAssignments = <String, String>{};
    for (var index = 0; index < _officers.length; index++) {
      final officer = _officers[index];
      if (officer.roles.isEmpty) {
        _showMessage('Assign at least one role to each initial office holder.');
        return;
      }
      for (final role in officer.roles) {
        if (roleAssignments.containsKey(role)) {
          final roleName = _roleName(role);
          _showMessage('$roleName can only be assigned to one member.');
          return;
        }
        roleAssignments[role] = 'officer-$index';
      }
    }
    if (!roleAssignments.containsKey('chairperson') ||
        !roleAssignments.containsKey('treasurer')) {
      _showMessage('Assign both a Chairperson and a Treasurer.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.api.createPlatformAdminSociety(
        sessionToken: widget.sessionToken,
        society: {
          'societyCode': _societyCode.text.trim(),
          'societyName': _societyName.text.trim(),
          'registeredDetails': {
            'registrationNumber': _optional(_registrationNumber),
            'contactPersonName': _optional(_contactPerson),
            'contactEmail': _optional(_contactEmail),
            'contactPhone': _optional(_contactPhone),
            'physicalAddress': {
              'line1': _optional(_physicalLine1),
              'line2': _optional(_physicalLine2),
              'locality': _optional(_physicalLocality),
              'province': _optional(_physicalProvince),
              'postalCode': _optional(_physicalPostalCode),
              'countryCode': 'ZA',
            },
            'postalAddressSameAsPhysical': _postalSameAsPhysical,
            'postalAddress': {
              'line1': _optional(_postalLine1),
              'line2': _optional(_postalLine2),
              'locality': _optional(_postalLocality),
              'province': _optional(_postalProvince),
              'postalCode': _optional(_postalPostalCode),
              'countryCode': 'ZA',
            },
          },
          'spaceName': _spaceName.text.trim(),
          'publicDescription': _optional(_spaceDescription),
          'isDiscoverable': _isDiscoverable,
          'monthlyContributionAmount': double.parse(_monthlyFee.text.trim()),
          'joiningFeeAmount': double.parse(_joiningFee.text.trim()),
          'feesEffectiveFrom': _feesEffectiveFrom.text.trim(),
          'receivingAccount': {
            'bankName': _bankName.text.trim(),
            'accountName': _accountName.text.trim(),
            'accountNumber': _accountNumber.text.trim(),
            'branchCode': _optional(_branchCode),
          },
          'officeHolders': _officers
              .map(
                (officer) => {
                  'memberNumber': officer.memberNumber.text.trim(),
                  'givenName': officer.givenName.text.trim(),
                  'surname': officer.surname.text.trim(),
                  'joinedAt': officer.joinedAt.text.trim(),
                  'roleCodes': officer.roles.toList()..sort(),
                },
              )
              .toList(),
          'reason': _reason.text.trim(),
        },
      );
      if (!mounted) return;
      _resetForm();
      await _load();
      if (mounted) {
        _showMessage(
          'Society created in onboarding. Review it below before activation.',
        );
      }
    } on RegistrationApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } on FormatException {
      if (mounted) _showMessage('Enter valid fee amounts.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _activateSociety(Map<String, dynamic> society) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) =>
          _SocietyActivationDialog(societyName: '${society['society_name']}'),
    );
    if (reason == null) return;

    setState(() => _isSaving = true);
    try {
      await widget.api.activatePlatformAdminSociety(
        sessionToken: widget.sessionToken,
        societyId: '${society['society_id']}',
        reason: reason,
      );
      if (mounted) {
        _showMessage('Society activated.');
        await _load();
      }
    } on RegistrationApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _resetForm() {
    for (final controller in [
      _societyCode,
      _societyName,
      _registrationNumber,
      _contactPerson,
      _contactEmail,
      _contactPhone,
      _physicalLine1,
      _physicalLine2,
      _physicalLocality,
      _physicalProvince,
      _physicalPostalCode,
      _spaceName,
      _spaceDescription,
      _monthlyFee,
      _joiningFee,
      _bankName,
      _accountName,
      _accountNumber,
      _branchCode,
      _reason,
      _postalLine1,
      _postalLine2,
      _postalLocality,
      _postalProvince,
      _postalPostalCode,
    ]) {
      controller.clear();
    }
    _feesEffectiveFrom.text = DateTime.now().toIso8601String().substring(0, 10);
    for (final officer in _officers) {
      officer.dispose();
    }
    _officers
      ..clear()
      ..add(_OfficerDraft());
    _postalSameAsPhysical = false;
    _isDiscoverable = false;
  }

  void _addOfficer() {
    setState(() => _officers.add(_OfficerDraft()));
  }

  void _removeOfficer(int index) {
    if (_officers.length <= 1) return;
    setState(() => _officers.removeAt(index).dispose());
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _roleName(String code) {
    for (final role in _roles) {
      if (role['role_code'] == code) return '${role['display_name']}';
    }
    return code;
  }

  String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String label,
    int maxLength = 160,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        key: key,
        controller: controller,
        maxLength: maxLength,
        keyboardType: keyboardType,
        decoration: InputDecoration(labelText: label, counterText: ''),
        validator:
            validator ??
            (value) =>
                value == null || value.trim().isEmpty ? 'Required' : null,
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      title,
      style: const TextStyle(
        color: AppColors.ink,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Society onboarding'),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.ink,
      ),
      body: _isLoading && _roles.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Only an active platform admin can create or activate a Society. Setup creates the Society and Space in onboarding, adds initial officer roster records and roles, and does not create user accounts or grant login access.',
                  style: TextStyle(color: AppColors.muted, fontSize: 11),
                ),
                if (_loadError != null) ...[
                  const SizedBox(height: 8),
                  Text(_loadError!, style: const TextStyle(color: Colors.red)),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle('Society identity'),
                      _field(
                        key: const Key('onboard-society-code'),
                        controller: _societyCode,
                        label: 'Society code',
                        maxLength: 80,
                      ),
                      _field(
                        key: const Key('onboard-society-name'),
                        controller: _societyName,
                        label: 'Registered/display name',
                      ),
                      _field(
                        key: const Key('onboard-registration-number'),
                        controller: _registrationNumber,
                        label: 'Registration number (optional)',
                        maxLength: 80,
                        validator: _maxLengthValidator(80),
                      ),
                      _field(
                        key: const Key('onboard-contact-person'),
                        controller: _contactPerson,
                        label: 'Primary contact person (optional)',
                        validator: _maxLengthValidator(160),
                      ),
                      _field(
                        key: const Key('onboard-contact-email'),
                        controller: _contactEmail,
                        label: 'Contact email (optional)',
                        keyboardType: TextInputType.emailAddress,
                        validator: _emailValidator,
                      ),
                      _field(
                        key: const Key('onboard-contact-phone'),
                        controller: _contactPhone,
                        label: 'Contact phone (optional)',
                        keyboardType: TextInputType.phone,
                        validator: _phoneValidator,
                      ),
                      _field(
                        key: const Key('onboard-physical-line1'),
                        controller: _physicalLine1,
                        label: 'Physical address line 1 (optional)',
                        maxLength: 200,
                        validator: _maxLengthValidator(200),
                      ),
                      _field(
                        key: const Key('onboard-physical-line2'),
                        controller: _physicalLine2,
                        label: 'Physical address line 2',
                        maxLength: 200,
                        validator: _maxLengthValidator(200),
                      ),
                      _field(
                        key: const Key('onboard-physical-locality'),
                        controller: _physicalLocality,
                        label: 'Town / locality',
                        maxLength: 120,
                        validator: _maxLengthValidator(120),
                      ),
                      _field(
                        key: const Key('onboard-physical-province'),
                        controller: _physicalProvince,
                        label: 'Province',
                        maxLength: 120,
                        validator: _maxLengthValidator(120),
                      ),
                      _field(
                        key: const Key('onboard-physical-postal'),
                        controller: _physicalPostalCode,
                        label: 'Physical postal code',
                        maxLength: 16,
                        validator: _maxLengthValidator(16),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Postal address is the same as physical',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: _postalSameAsPhysical,
                        onChanged: (value) =>
                            setState(() => _postalSameAsPhysical = value),
                      ),
                      if (!_postalSameAsPhysical) ...[
                        _field(
                          key: const Key('onboard-postal-line1'),
                          controller: _postalLine1,
                          label: 'Postal address line 1 (optional)',
                          maxLength: 200,
                          validator: _maxLengthValidator(200),
                        ),
                        _field(
                          key: const Key('onboard-postal-line2'),
                          controller: _postalLine2,
                          label: 'Postal address line 2',
                          maxLength: 200,
                          validator: _maxLengthValidator(200),
                        ),
                        _field(
                          key: const Key('onboard-postal-locality'),
                          controller: _postalLocality,
                          label: 'Postal town / locality',
                          maxLength: 120,
                          validator: _maxLengthValidator(120),
                        ),
                        _field(
                          key: const Key('onboard-postal-province'),
                          controller: _postalProvince,
                          label: 'Postal province',
                          maxLength: 120,
                          validator: _maxLengthValidator(120),
                        ),
                        _field(
                          key: const Key('onboard-postal-code'),
                          controller: _postalPostalCode,
                          label: 'Postal postal code',
                          maxLength: 16,
                          validator: _maxLengthValidator(16),
                        ),
                      ],
                      _sectionTitle('Society Space'),
                      _field(
                        key: const Key('onboard-space-name'),
                        controller: _spaceName,
                        label: 'Space display name',
                      ),
                      _field(
                        key: const Key('onboard-space-description'),
                        controller: _spaceDescription,
                        label: 'Public description (optional)',
                        maxLength: 500,
                        validator: _maxLengthValidator(500),
                      ),
                      SwitchListTile(
                        key: const Key('onboard-space-discoverable'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'List this Space in public discovery after activation',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: _isDiscoverable,
                        onChanged: (value) =>
                            setState(() => _isDiscoverable = value),
                      ),
                      _sectionTitle('Initial fees and receiving account'),
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              key: const Key('onboard-monthly-fee'),
                              controller: _monthlyFee,
                              label: 'Monthly contribution (R)',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              validator: _amountValidator,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _field(
                              key: const Key('onboard-joining-fee'),
                              controller: _joiningFee,
                              label: 'Joining fee (R)',
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              validator: _amountValidator,
                            ),
                          ),
                        ],
                      ),
                      _field(
                        key: const Key('onboard-fees-effective-date'),
                        controller: _feesEffectiveFrom,
                        label: 'Fees effective date (YYYY-MM-DD)',
                        maxLength: 10,
                        validator: _dateValidator,
                      ),
                      _field(
                        key: const Key('onboard-bank-name'),
                        controller: _bankName,
                        label: 'Receiving bank',
                        maxLength: 120,
                      ),
                      _field(
                        key: const Key('onboard-account-name'),
                        controller: _accountName,
                        label: 'Receiving account name',
                      ),
                      _field(
                        key: const Key('onboard-account-number'),
                        controller: _accountNumber,
                        label: 'Receiving account number',
                        maxLength: 34,
                        keyboardType: TextInputType.number,
                        validator: _accountNumberValidator,
                      ),
                      _field(
                        key: const Key('onboard-branch-code'),
                        controller: _branchCode,
                        label: 'Branch code (optional)',
                        maxLength: 12,
                        validator: _branchCodeValidator,
                      ),
                      _sectionTitle('Initial office holders'),
                      const Text(
                        'Enter one Society member record per officer. An officer role does not create an app login or membership access.',
                        style: TextStyle(color: AppColors.muted, fontSize: 10),
                      ),
                      const SizedBox(height: 8),
                      ..._officers.asMap().entries.map(
                        (entry) => _buildOfficerCard(entry.key, entry.value),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('add-onboarding-officer'),
                          onPressed: _addOfficer,
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Add office holder'),
                        ),
                      ),
                      _field(
                        key: const Key('onboard-reason'),
                        controller: _reason,
                        label: 'Reason for this onboarding action',
                        maxLength: 500,
                        validator: (value) {
                          if (value == null || value.trim().length < 10) {
                            return 'Enter a reason of at least 10 characters.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const Key('create-onboarding-society'),
                          onPressed: _isSaving ? null : _createSociety,
                          icon: const Icon(Icons.domain_add),
                          label: Text(
                            _isSaving
                                ? 'Saving…'
                                : 'Create Society in onboarding',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _sectionTitle('Societies awaiting activation'),
                if (_isLoading)
                  const Center(child: CircularProgressIndicator())
                else if (_onboardingSocieties.isEmpty)
                  const Text(
                    'No Societies are awaiting activation.',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  )
                else
                  ..._onboardingSocieties.map(_buildPendingSociety),
              ],
            ),
    );
  }

  Widget _buildOfficerCard(int index, _OfficerDraft officer) {
    return Card(
      key: Key('onboarding-officer-$index'),
      color: AppColors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Office holder ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (_officers.length > 1)
                  IconButton(
                    key: Key('remove-onboarding-officer-$index'),
                    onPressed: () => _removeOfficer(index),
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remove office holder',
                  ),
              ],
            ),
            _field(
              key: Key('officer-member-number-$index'),
              controller: officer.memberNumber,
              label: 'Member number',
              maxLength: 80,
            ),
            Row(
              children: [
                Expanded(
                  child: _field(
                    key: Key('officer-given-name-$index'),
                    controller: officer.givenName,
                    label: 'First name',
                    maxLength: 120,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _field(
                    key: Key('officer-surname-$index'),
                    controller: officer.surname,
                    label: 'Surname',
                    maxLength: 120,
                  ),
                ),
              ],
            ),
            _field(
              key: Key('officer-joined-at-$index'),
              controller: officer.joinedAt,
              label: 'Member start date (YYYY-MM-DD)',
              maxLength: 10,
              validator: _dateValidator,
            ),
            const Text(
              'Assign roles',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            Wrap(
              spacing: 5,
              children: _roles.map((role) {
                final code = '${role['role_code']}';
                return FilterChip(
                  key: Key('officer-role-$index-$code'),
                  label: Text('${role['display_name']}'),
                  selected: officer.roles.contains(code),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      officer.roles.add(code);
                    } else {
                      officer.roles.remove(code);
                    }
                  }),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingSociety(Map<String, dynamic> society) {
    final assignments = society['office_assignments'] is List
        ? (society['office_assignments'] as List)
        : const [];
    final assignedRoles = assignments
        .whereType<Map>()
        .map((assignment) => assignment['role_code'])
        .whereType<String>()
        .toSet();
    final canActivate =
        assignedRoles.contains('chairperson') &&
        assignedRoles.contains('treasurer') &&
        society['has_receiving_account'] == true;
    return Card(
      color: AppColors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${society['society_name']} · ${society['society_code']}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              '${society['space_name']} · ${assignments.length} role assignment(s)',
              style: const TextStyle(color: AppColors.muted, fontSize: 10),
            ),
            const SizedBox(height: 8),
            Text(
              canActivate
                  ? 'Chairperson, Treasurer, fees, and receiving account are set.'
                  : 'Activation requires a Chairperson, Treasurer, receiving account, and fee schedule.',
              style: TextStyle(
                color: canActivate ? AppColors.forest : AppColors.muted,
                fontSize: 10,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: Key('activate-society-${society['society_id']}'),
                onPressed: _isSaving || !canActivate
                    ? null
                    : () => _activateSociety(society),
                child: const Text('Review and activate'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfficerDraft {
  _OfficerDraft()
    : joinedAt = TextEditingController(
        text: DateTime.now().toIso8601String().substring(0, 10),
      );

  final memberNumber = TextEditingController();
  final givenName = TextEditingController();
  final surname = TextEditingController();
  final TextEditingController joinedAt;
  final Set<String> roles = {};

  void dispose() {
    memberNumber.dispose();
    givenName.dispose();
    surname.dispose();
    joinedAt.dispose();
  }
}

class _SocietyActivationDialog extends StatefulWidget {
  const _SocietyActivationDialog({required this.societyName});

  final String societyName;

  @override
  State<_SocietyActivationDialog> createState() =>
      _SocietyActivationDialogState();
}

class _SocietyActivationDialogState extends State<_SocietyActivationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Activate ${widget.societyName}?'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Activation makes the Society Space available according to its discoverability setting. Confirm that its details and officers have been reviewed.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('society-activation-reason'),
              controller: _reason,
              maxLength: 500,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Reason (at least 10 characters)',
                border: OutlineInputBorder(),
              ),
              validator: (value) => (value?.trim().length ?? 0) < 10
                  ? 'Enter a reason of at least 10 characters.'
                  : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('confirm-society-activation'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, _reason.text.trim());
          },
          child: const Text('Activate Society'),
        ),
      ],
    );
  }
}

FormFieldValidator<String> _maxLengthValidator(int maxLength) {
  return (value) {
    if ((value?.trim().length ?? 0) > maxLength) {
      return 'Use $maxLength characters or fewer.';
    }
    return null;
  };
}

String? _emailValidator(String? value) {
  final email = value?.trim() ?? '';
  if (email.isNotEmpty &&
      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? _phoneValidator(String? value) {
  final phone = value?.trim() ?? '';
  if (phone.isNotEmpty && !RegExp(r'^\+?[0-9 ()-]{7,32}$').hasMatch(phone)) {
    return 'Enter a valid contact number.';
  }
  return null;
}

String? _amountValidator(String? value) {
  final amount = double.tryParse(value?.trim() ?? '');
  if (amount == null || amount < 0 || amount > 1000000) {
    return 'Enter an amount from R0 to R1,000,000.';
  }
  if (RegExp(r'\.\d{3,}$').hasMatch(value!.trim())) {
    return 'Use no more than two decimal places.';
  }
  return null;
}

String? _dateValidator(String? value) {
  final date = value?.trim() ?? '';
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
      DateTime.tryParse(date) == null) {
    return 'Use a valid YYYY-MM-DD date.';
  }
  return null;
}

String? _accountNumberValidator(String? value) {
  final account = value?.trim() ?? '';
  if (account.length < 4 ||
      account.length > 34 ||
      !RegExp(r'^\d+$').hasMatch(account)) {
    return 'Enter an account number containing 4–34 digits.';
  }
  return null;
}

String? _branchCodeValidator(String? value) {
  final branch = value?.trim() ?? '';
  if (branch.isNotEmpty && !RegExp(r'^[A-Za-z0-9 -]{3,12}$').hasMatch(branch)) {
    return 'Enter a valid 3–12 character branch code.';
  }
  return null;
}
