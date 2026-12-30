import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_colors.dart';
import 'error_dialog.dart';
import 'registration_api.dart';
import 'south_african_banks.dart';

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
    extends State<PlatformAdminSocietyOnboardingScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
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
  List<Map<String, dynamic>> _pastDueSubscriptions = [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isDiscoverable = false;
  bool _postalSameAsPhysical = false;
  int? _memberContributionDueDay;
  final Map<String, String> _billingIntervalsBySociety = {};
  String? _loadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    _feesEffectiveFrom.text = today;
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshOnResume());
    }
  }

  Future<void> _refreshOnResume() async {
    if (!mounted || _isLoading || _isSaving) return;
    final societies = List<Map<String, dynamic>>.of(_onboardingSocieties);
    setState(() => _isSaving = true);
    try {
      for (final society in societies) {
        if (society['has_open_subscription_checkout'] == true) {
          await widget.api.verifyPlatformAdminSocietySubscription(
            sessionToken: widget.sessionToken,
            societyId: '${society['society_id']}',
          );
        }
      }
      if (mounted) await _load();
    } on RegistrationApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in [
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
        widget.api.listPlatformAdminPastDueSubscriptions(widget.sessionToken),
      ]);
      if (!mounted) return;
      setState(() {
        _roles = results[0];
        _onboardingSocieties = results[1];
        _pastDueSubscriptions = results[2];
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
        _showError('Assign at least one role to each initial office holder.');
        return;
      }
      for (final role in officer.roles) {
        if (roleAssignments.containsKey(role)) {
          final roleName = _roleName(role);
          _showError('$roleName can only be assigned to one member.');
          return;
        }
        roleAssignments[role] = 'officer-$index';
      }
    }
    if (!roleAssignments.containsKey('chairperson') ||
        !roleAssignments.containsKey('treasurer')) {
      _showError('Assign both a Chairperson and a Treasurer.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.api.createPlatformAdminSociety(
        sessionToken: widget.sessionToken,
        society: {
          'societyName': _societyName.text.trim(),
          'registeredDetails': {
            'registrationNumber': _optional(_registrationNumber),
            'contactPersonName': _optional(_contactPerson),
            'contactEmail': _contactEmail.text.trim(),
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
          'memberContributionDueDay': _memberContributionDueDay!,
          'receivingAccount': {
            'bankName': _bankName.text.trim(),
            'accountName': _accountName.text.trim(),
            'accountNumber': _accountNumber.text.trim(),
            'branchCode': _optional(_branchCode),
          },
          'officeHolders': _officers
              .map(
                (officer) => {
                  'memberNumber': _optional(officer.memberNumber),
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
          'Society setup saved. Review it below; activation happens automatically once the subscription and required setup are confirmed.',
        );
      }
    } on RegistrationApiException catch (error) {
      if (mounted) _showError(error.message);
    } on FormatException {
      if (mounted) _showError('Enter valid fee amounts.');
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
      final result = await widget.api.activatePlatformAdminSociety(
        sessionToken: widget.sessionToken,
        societyId: '${society['society_id']}',
        reason: reason,
      );
      if (!mounted) return;
      if (result['status'] != 'active') {
        await _showActivationResult(
          success: false,
          message:
              'The server did not confirm activation for ${society['society_name']}. The Society remains in onboarding.',
        );
        return;
      }
      await _showActivationResult(
        success: true,
        message:
            '${society['society_name']} is now active. The server confirmed the activation.',
      );
      if (mounted) await _load();
    } on RegistrationApiException catch (error) {
      if (mounted) {
        await _showActivationResult(
          success: false,
          message:
              '${society['society_name']} was not activated. ${error.message}',
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _refreshSubscriptionStatus(Map<String, dynamic> society) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      if (society['has_open_subscription_checkout'] == true) {
        await widget.api.verifyPlatformAdminSocietySubscription(
          sessionToken: widget.sessionToken,
          societyId: '${society['society_id']}',
        );
      }
      if (mounted) await _load();
    } on RegistrationApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _subscribeToSociety(Map<String, dynamic> society) async {
    final societyId = '${society['society_id']}';
    final billingInterval =
        society['subscription_interval'] as String? ??
        _billingIntervalsBySociety[societyId];
    if (billingInterval == null) {
      _showError('Choose a monthly or annual application subscription plan.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final result = await widget.api
          .startPlatformAdminSocietySubscriptionCheckout(
            sessionToken: widget.sessionToken,
            societyId: societyId,
            billingInterval: billingInterval,
          );
      if (!mounted) return;
      final authorizationUrl = result['authorization_url'] as String?;
      if (authorizationUrl == null || authorizationUrl.isEmpty) {
        _showError('The server did not return a Paystack checkout page.');
        return;
      }

      final checkoutUri = Uri.tryParse(authorizationUrl);
      if (checkoutUri == null ||
          checkoutUri.scheme != 'https' ||
          checkoutUri.host.isEmpty) {
        _showError('The server returned an invalid Paystack checkout URL.');
        return;
      }

      final opened = await launchUrl(
        checkoutUri,
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      if (!opened) {
        _showError('Could not open the Paystack checkout page.');
        return;
      }
      if (mounted) await _load();
    } on RegistrationApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showActivationResult({
    required bool success,
    required String message,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('society-activation-result'),
        icon: Icon(
          success ? Icons.check_circle_outline : Icons.error_outline,
          color: success ? AppColors.forest : Colors.red,
          size: 36,
        ),
        title: Text(
          success ? 'Society activated successfully' : 'Activation failed',
        ),
        content: Text(message),
        actions: [
          FilledButton(
            key: const Key('dismiss-society-activation-result'),
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateMemberNumber(
    Map<String, dynamic> society,
    Map<String, dynamic> officer,
  ) async {
    final update = await showDialog<_MemberNumberUpdate>(
      context: context,
      builder: (context) => _SocietyMemberNumberDialog(
        memberName: '${officer['given_name']} ${officer['surname']}'.trim(),
        currentMemberNumber: officer['member_number'] as String?,
      ),
    );
    if (update == null) return;

    setState(() => _isSaving = true);
    try {
      final result = await widget.api.updatePlatformAdminOnboardingMemberNumber(
        sessionToken: widget.sessionToken,
        societyId: '${society['society_id']}',
        memberId: '${officer['member_id']}',
        memberNumber: update.memberNumber,
        reason: update.reason,
      );
      if (!mounted) return;
      await _load();
      if (mounted) {
        _showMessage(
          result['updated'] == true
              ? 'Official member number saved.'
              : 'That member number was already up to date.',
        );
      }
    } on RegistrationApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _updateContactEmail(Map<String, dynamic> society) async {
    final update = await showDialog<_SocietyContactEmailUpdate>(
      context: context,
      builder: (context) => _SocietyContactEmailDialog(
        currentEmail: society['contact_email'] as String?,
      ),
    );
    if (update == null) return;

    setState(() => _isSaving = true);
    try {
      await widget.api.updatePlatformAdminSocietyContactEmail(
        sessionToken: widget.sessionToken,
        societyId: '${society['society_id']}',
        contactEmail: update.contactEmail,
        reason: update.reason,
      );
      if (!mounted) return;
      await _load();
      if (mounted) _showMessage('Society representative email saved.');
    } on RegistrationApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _updateContributionDueDay(Map<String, dynamic> society) async {
    final update = await showDialog<_ContributionDueDayUpdate>(
      context: context,
      builder: (context) => _SocietyContributionDueDayDialog(
        currentDueDay: (society['contribution_due_day'] as num?)?.toInt() ?? 25,
        isConfirmed: society['contribution_due_day_confirmed'] == true,
      ),
    );
    if (update == null) return;

    setState(() => _isSaving = true);
    try {
      await widget.api.updatePlatformAdminSocietyContributionDueDay(
        sessionToken: widget.sessionToken,
        societyId: '${society['society_id']}',
        memberContributionDueDay: update.day,
        reason: update.reason,
      );
      if (!mounted) return;
      await _load();
      if (mounted) {
        _showMessage('Society-agreed member contribution deadline saved.');
      }
    } on RegistrationApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _resetForm() {
    for (final controller in [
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
    _memberContributionDueDay = null;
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

  void _showError(String message) {
    showAppErrorDialog(context, message);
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
    bool required = true,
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
            (value) => required && (value == null || value.trim().isEmpty)
                ? 'Required'
                : null,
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
                      const Text(
                        'The app assigns each Society a unique internal code automatically.',
                        style: TextStyle(color: AppColors.muted, fontSize: 10),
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
                        label: 'Society representative email (required for subscription billing)',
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
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: DropdownButtonFormField<int>(
                          key: const Key('onboard-contribution-due-day'),
                          initialValue: _memberContributionDueDay,
                          decoration: const InputDecoration(
                            labelText:
                                'Member contribution deadline (day of month)',
                          ),
                          items: List.generate(
                            31,
                            (index) => DropdownMenuItem(
                              value: index + 1,
                              child: Text('Day ${index + 1}'),
                            ),
                          ),
                          onChanged: (value) =>
                              setState(() => _memberContributionDueDay = value),
                          validator: (value) => value == null
                              ? 'Choose the agreed due day.'
                              : null,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          'Monthly due records are generated automatically. If the chosen day is not in a shorter month, the deadline is that month’s final day.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: DropdownButtonFormField<String>(
                          key: const Key('onboard-bank-name'),
                          initialValue: _bankName.text.isEmpty
                              ? null
                              : _bankName.text,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Receiving bank',
                            counterText: '',
                          ),
                          items: southAfricanBanks
                              .map(
                                (bank) => DropdownMenuItem(
                                  value: bank,
                                  child: Text(bank),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            _bankName.text = value ?? '';
                          },
                          validator: (value) =>
                              value == null ? 'Select a bank.' : null,
                        ),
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
                        'Enter one Society member record per officer. Member numbers may be added later in review, but every initial officer needs an official number before activation. Officer roles do not create app logins or membership access.',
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
                _sectionTitle('Society subscriptions needing attention'),
                if (_isLoading)
                  const Center(child: CircularProgressIndicator())
                else if (_pastDueSubscriptions.isEmpty)
                  const Text(
                    'No Society subscriptions are past due.',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  )
                else
                  ..._pastDueSubscriptions.map(_buildPastDueSubscription),
              ],
            ),
    );
  }

  Widget _buildPastDueSubscription(Map<String, dynamic> subscription) {
    final societyName = '${subscription['society_name'] ?? 'Society'}';
    final societyCode = '${subscription['society_code'] ?? ''}';
    final billingInterval =
        '${subscription['billing_interval'] ?? ''}' == 'annual'
        ? 'Annual'
        : 'Monthly';
    final lastPaidAt = subscription['last_paid_at'] as String?;
    final nextPaymentDate = subscription['next_payment_date'] as String?;
    final contactEmail = subscription['contact_email'] as String?;
    return Card(
      key: Key('past-due-subscription-${subscription['society_id']}'),
      color: AppColors.white,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
        title: Text(societyName),
        subtitle: Text(
          [
            '$billingInterval application subscription · past due',
            if (societyCode.isNotEmpty) 'Code: $societyCode',
            if (lastPaidAt != null) 'Last paid: ${lastPaidAt.substring(0, 10)}',
            if (nextPaymentDate != null)
              'Payment date: ${nextPaymentDate.substring(0, 10)}',
            if (contactEmail != null && contactEmail.isNotEmpty)
              'Contact: $contactEmail',
            'Society access remains active.',
          ].join('\n'),
        ),
        isThreeLine: true,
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
              label: 'Member number (optional)',
              maxLength: 80,
              required: false,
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
    final societyId = '${society['society_id']}';
    final assignments = society['office_assignments'] is List
        ? (society['office_assignments'] as List)
        : const [];
    final assignedRoles = assignments
        .whereType<Map>()
        .map((assignment) => assignment['role_code'])
        .whereType<String>()
        .toSet();
    final initialOfficers = society['initial_officers'] is List
        ? (society['initial_officers'] as List).whereType<Map>().toList()
        : const <Map>[];
    final allMembersHaveNumbers =
        initialOfficers.isNotEmpty &&
        initialOfficers.every(
          (officer) => '${officer['member_number'] ?? ''}'.trim().isNotEmpty,
        );
    final hasFeeSchedule = society['has_fee_schedule'] == true;
    final dueDayConfirmed = society['contribution_due_day_confirmed'] == true;
    final hasPaidSubscription = society['has_paid_subscription'] == true;
    final selectedInterval =
        society['subscription_interval'] as String? ??
        _billingIntervalsBySociety[societyId];
    final hasOpenCheckout = society['has_open_subscription_checkout'] == true;
    final contactEmail = '${society['contact_email'] ?? ''}'.trim();
    final hasContactEmail = contactEmail.isNotEmpty;
    final canAttemptActivation =
        assignedRoles.contains('chairperson') &&
        assignedRoles.contains('treasurer') &&
        society['has_receiving_account'] == true &&
        allMembersHaveNumbers &&
        dueDayConfirmed &&
        hasFeeSchedule &&
        hasPaidSubscription;
    final activationReady = canAttemptActivation;
    final initialPaymentReceived =
        society['subscription_initial_payment_at'] != null;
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
            ListTile(
              key: Key('onboarding-contact-email-$societyId'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Society representative email'),
              subtitle: Text(
                hasContactEmail ? contactEmail : 'Required to create checkout',
              ),
              trailing: TextButton(
                key: Key('set-onboarding-contact-email-$societyId'),
                onPressed:
                    _isSaving || hasOpenCheckout || initialPaymentReceived
                    ? null
                    : () => _updateContactEmail(society),
                child: Text(hasContactEmail ? 'Edit' : 'Set email'),
              ),
            ),
            const SizedBox(height: 8),
            ...initialOfficers.map((officer) {
              final roleNames = officer['role_names'] is List
                  ? (officer['role_names'] as List).whereType<String>().join(
                      ', ',
                    )
                  : '';
              final hasNumber = '${officer['member_number'] ?? ''}'
                  .trim()
                  .isNotEmpty;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${officer['given_name']} ${officer['surname']}'),
                subtitle: Text(
                  '$roleNames · ${hasNumber ? officer['member_number'] : 'Official member number required'}',
                ),
                trailing: TextButton(
                  key: Key(
                    'set-onboarding-member-number-${officer['member_id']}',
                  ),
                  onPressed: _isSaving
                      ? null
                      : () => _updateMemberNumber(
                          society,
                          Map<String, dynamic>.from(officer),
                        ),
                  child: Text(hasNumber ? 'Edit' : 'Add number'),
                ),
              );
            }),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Member contribution deadline: day ${society['contribution_due_day']} each month',
              ),
              subtitle: Text(
                dueDayConfirmed ? 'Confirmed with the Society' : 'Confirm the agreed day with the Society before activation',
              ),
              trailing: TextButton(
                key: Key('set-contribution-due-day-$societyId'),
                onPressed: _isSaving
                    ? null
                    : () => _updateContributionDueDay(society),
                child: Text(dueDayConfirmed ? 'Edit' : 'Confirm'),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: Key('subscription-plan-$societyId'),
              initialValue: selectedInterval,
              decoration: const InputDecoration(
                labelText: 'Application subscription plan',
              ),
              items: const [
                DropdownMenuItem(
                  value: 'monthly',
                  child: Text('R399 per month'),
                ),
                DropdownMenuItem(
                  value: 'annually',
                  child: Text('R4,788 per year'),
                ),
              ],
              onChanged: hasPaidSubscription || hasOpenCheckout
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(
                        () => _billingIntervalsBySociety[societyId] = value,
                      );
                    },
            ),
            Text(
              'Subscription: ${society['subscription_status'] ?? 'plan not selected'}'
              '${society['subscription_next_payment_date'] == null ? '' : ' · next renewal ${society['subscription_next_payment_date']}'}'
              '${society['subscription_will_not_renew'] == true ? ' · will not renew' : ''}',
              style: const TextStyle(color: AppColors.muted, fontSize: 10),
            ),
            if (!hasPaidSubscription) ...[
              const SizedBox(height: 6),
              const Text(
                'Paystack checkout securely collects the card details used for recurring subscription payments.',
                style: TextStyle(color: AppColors.muted, fontSize: 10),
              ),
              if (!hasContactEmail)
                const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Set the Society representative email before subscribing.',
                    style: TextStyle(color: AppColors.muted, fontSize: 10),
                  ),
                ),
              if (!initialPaymentReceived)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: Key('subscription-subscribe-$societyId'),
                    onPressed:
                        _isSaving ||
                            selectedInterval == null ||
                            !hasContactEmail
                        ? null
                        : () => _subscribeToSociety(society),
                    icon: const Icon(Icons.credit_card),
                    label: const Text('Subscribe'),
                  ),
                )
              else
                const Text(
                  'First payment confirmed; waiting for Paystack subscription setup.',
                  style: TextStyle(color: AppColors.muted, fontSize: 10),
                ),
              TextButton.icon(
                key: Key('refresh-subscription-$societyId'),
                onPressed: _isSaving
                    ? null
                    : () => _refreshSubscriptionStatus(society),
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh payment status'),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              !assignedRoles.contains('chairperson') ||
                      !assignedRoles.contains('treasurer')
                  ? 'Activation requires a Chairperson and Treasurer.'
                  : society['has_receiving_account'] != true
                  ? 'Add receiving bank details before activation.'
                  : !allMembersHaveNumbers
                  ? 'Assign an official member number to every initial office holder before activation.'
                  : !dueDayConfirmed
                  ? 'Confirm the Society-agreed monthly contribution deadline before activation.'
                  : !hasFeeSchedule
                  ? 'Add a member-fee schedule before activation.'
                  : !hasPaidSubscription
                  ? 'A confirmed first application-subscription payment is required before activation.'
                  : 'All activation requirements are confirmed. Activation is automatic. Member fees start on ${society['fees_effective_from']}.',
              style: TextStyle(
                color: activationReady ? AppColors.forest : AppColors.muted,
                fontSize: 10,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: Key('activate-society-${society['society_id']}'),
                onPressed: _isSaving || !canAttemptActivation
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

class _MemberNumberUpdate {
  const _MemberNumberUpdate({required this.memberNumber, required this.reason});

  final String memberNumber;
  final String reason;
}

class _SocietyMemberNumberDialog extends StatefulWidget {
  const _SocietyMemberNumberDialog({
    required this.memberName,
    required this.currentMemberNumber,
  });

  final String memberName;
  final String? currentMemberNumber;

  @override
  State<_SocietyMemberNumberDialog> createState() =>
      _SocietyMemberNumberDialogState();
}

class _SocietyMemberNumberDialogState
    extends State<_SocietyMemberNumberDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _memberNumber = TextEditingController(
    text: widget.currentMemberNumber ?? '',
  );
  final _reason = TextEditingController();

  @override
  void dispose() {
    _memberNumber.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Official member number for ${widget.memberName}'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('onboarding-member-number-input'),
              controller: _memberNumber,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Official member number',
                border: OutlineInputBorder(),
              ),
              validator: (value) => (value?.trim().isEmpty ?? true)
                  ? 'Enter the official member number.'
                  : null,
            ),
            TextFormField(
              key: const Key('onboarding-member-number-reason'),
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
          key: const Key('save-onboarding-member-number'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _MemberNumberUpdate(
                memberNumber: _memberNumber.text.trim(),
                reason: _reason.text.trim(),
              ),
            );
          },
          child: const Text('Save number'),
        ),
      ],
    );
  }
}

class _ContributionDueDayUpdate {
  const _ContributionDueDayUpdate({required this.day, required this.reason});

  final int day;
  final String reason;
}

class _SocietyContactEmailUpdate {
  const _SocietyContactEmailUpdate({
    required this.contactEmail,
    required this.reason,
  });

  final String contactEmail;
  final String reason;
}

class _SocietyContactEmailDialog extends StatefulWidget {
  const _SocietyContactEmailDialog({required this.currentEmail});

  final String? currentEmail;

  @override
  State<_SocietyContactEmailDialog> createState() =>
      _SocietyContactEmailDialogState();
}

class _SocietyContactEmailDialogState
    extends State<_SocietyContactEmailDialog> {
  final _formKey = GlobalKey<FormState>();
  final _contactEmail = TextEditingController();
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _contactEmail.text = widget.currentEmail ?? '';
  }

  @override
  void dispose() {
    _contactEmail.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Society representative email'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('onboarding-contact-email-input'),
              controller: _contactEmail,
              keyboardType: TextInputType.emailAddress,
              maxLength: 254,
              decoration: const InputDecoration(
                labelText: 'Contact email',
                counterText: '',
              ),
              validator: _emailValidator,
            ),
            TextFormField(
              key: const Key('onboarding-contact-email-reason'),
              controller: _reason,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Reason for changing the contact email',
                counterText: '',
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
          key: const Key('save-onboarding-contact-email'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _SocietyContactEmailUpdate(
                contactEmail: _contactEmail.text.trim().toLowerCase(),
                reason: _reason.text.trim(),
              ),
            );
          },
          child: const Text('Save email'),
        ),
      ],
    );
  }
}

class _SocietyContributionDueDayDialog extends StatefulWidget {
  const _SocietyContributionDueDayDialog({
    required this.currentDueDay,
    required this.isConfirmed,
  });

  final int currentDueDay;
  final bool isConfirmed;

  @override
  State<_SocietyContributionDueDayDialog> createState() =>
      _SocietyContributionDueDayDialogState();
}

class _SocietyContributionDueDayDialogState
    extends State<_SocietyContributionDueDayDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late int _dueDay = widget.currentDueDay;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isConfirmed
            ? 'Update member contribution deadline'
            : 'Confirm member contribution deadline',
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Choose the monthly due day agreed with the Society. Days 29–31 fall on the final day of shorter months.',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: const Key('review-contribution-due-day'),
              initialValue: _dueDay,
              decoration: const InputDecoration(
                labelText: 'Due day each month',
              ),
              items: List.generate(
                31,
                (index) => DropdownMenuItem(
                  value: index + 1,
                  child: Text('Day ${index + 1}'),
                ),
              ),
              onChanged: (value) {
                if (value != null) setState(() => _dueDay = value);
              },
            ),
            TextFormField(
              key: const Key('contribution-due-day-reason'),
              controller: _reason,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Reason for confirming or changing the deadline',
                counterText: '',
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
          key: const Key('save-contribution-due-day'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _ContributionDueDayUpdate(
                day: _dueDay,
                reason: _reason.text.trim(),
              ),
            );
          },
          child: const Text('Save deadline'),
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
  if (email.isEmpty) {
    return 'Enter the Society representative email address.';
  }
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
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
