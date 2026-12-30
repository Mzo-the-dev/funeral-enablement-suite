import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_colors.dart';
import 'error_dialog.dart';
import 'registration_api.dart';
import 'south_african_banks.dart';

class PaymentMethodSelectionScreen extends StatelessWidget {
  const PaymentMethodSelectionScreen({
    super.key,
    required this.api,
    required this.spaceId,
    required this.sessionToken,
  });

  final RegistrationApi api;
  final String spaceId;
  final String sessionToken;

  Future<void> _open(BuildContext context, Widget screen) async {
    final changed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute<bool>(builder: (_) => screen));
    if (changed == true && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Record a Payment'),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.ink,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Choose how you want to record your contribution.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 16),
          _PaymentChoiceButton(
            key: const Key('pay-society-account-option'),
            title: 'Pay Society Account',
            subtitle: 'View account details and pay through your bank',
            onPressed: () => _open(
              context,
              PaySocietyAccountScreen(
                api: api,
                spaceId: spaceId,
                sessionToken: sessionToken,
              ),
            ),
          ),
          const SizedBox(height: 10),
          _PaymentChoiceButton(
            key: const Key('upload-payment-proof-option'),
            title: 'Upload Receipt/Proof of payment',
            subtitle: 'Submit a receipt for review by your Society',
            onPressed: () => _open(
              context,
              UploadPaymentProofScreen(
                api: api,
                spaceId: spaceId,
                sessionToken: sessionToken,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentChoiceButton extends StatelessWidget {
  const _PaymentChoiceButton({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onPressed,
  });

  final String title;
  final String subtitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.forest,
        side: const BorderSide(color: AppColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 10,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward, size: 19),
        ],
      ),
    );
  }
}

class PaySocietyAccountScreen extends StatefulWidget {
  const PaySocietyAccountScreen({
    super.key,
    required this.api,
    required this.spaceId,
    required this.sessionToken,
  });

  final RegistrationApi api;
  final String spaceId;
  final String sessionToken;

  @override
  State<PaySocietyAccountScreen> createState() =>
      _PaySocietyAccountScreenState();
}

class _PaySocietyAccountScreenState extends State<PaySocietyAccountScreen> {
  Map<String, dynamic> _details = {};
  Map<String, dynamic> _account = {};
  Map<String, dynamic> _contribution = {};
  bool _isLoading = true;
  bool _isStartingPayment = false;
  bool _isCheckingStatus = false;
  String? _error;
  String? _paymentAttemptId;
  String? _paymentUrl;
  String? _paymentStatus;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final details = await widget.api.getSocietyPaymentDetails(
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
      );
      if (!mounted) return;
      setState(() {
        _details = details;
        _account = _asMap(details['bank_account']);
        _contribution = _asMap(details['next_contribution']);
      });
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _startPayment() async {
    final contributionId = _contribution['contribution_id'] as String?;
    if (contributionId == null) return;
    setState(() => _isStartingPayment = true);
    try {
      final response = await widget.api.initiateSocietyPayment(
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
        contributionId: contributionId,
      );
      final paymentId = response['payment_attempt_id'] as String?;
      final paymentUrl = response['payment_url'] as String?;
      if (paymentId == null || paymentUrl == null) {
        throw const RegistrationApiException(
          'The server did not return a valid payment link.',
        );
      }
      if (!mounted) return;
      setState(() {
        _paymentAttemptId = paymentId;
        _paymentUrl = paymentUrl;
        _paymentStatus = 'pending';
      });
      await _openPaymentUrl();
    } on RegistrationApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isStartingPayment = false);
    }
  }

  Future<void> _openPaymentUrl() async {
    final paymentUrl = _paymentUrl;
    if (paymentUrl == null) return;
    final opened = await launchUrl(
      Uri.parse(paymentUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      _showMessage('Could not open the Paystack payment page on this device.');
    }
  }

  Future<void> _checkPaymentStatus() async {
    final paymentId = _paymentAttemptId;
    if (paymentId == null) return;
    setState(() => _isCheckingStatus = true);
    try {
      final response = await widget.api.verifySocietyPayment(
        spaceId: widget.spaceId,
        paymentAttemptId: paymentId,
        sessionToken: widget.sessionToken,
      );
      if (mounted) {
        setState(() => _paymentStatus = response['status'] as String?);
      }
    } on RegistrationApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isCheckingStatus = false);
    }
  }

  void _showMessage(String message) {
    showAppErrorDialog(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final monthlyAmount = _details['monthly_contribution'];
    final amountRemaining = _contribution['amount_remaining'];
    final providerReady = _details['paystack_available'] == true;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Pay Society Account'),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.ink,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _LoadError(message: _error!, onRetry: _loadDetails)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_account.isEmpty)
                  _PaymentPanel(
                    child: const Text(
                      'The Society has not added its receiving bank details yet.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  )
                else
                  _PaymentPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Society bank details',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _PaymentDetailRow(
                          label: 'Bank name',
                          value: '${_account['bank_name'] ?? ''}',
                        ),
                        _PaymentDetailRow(
                          label: 'Account name',
                          value: '${_account['account_name'] ?? ''}',
                        ),
                        _PaymentDetailRow(
                          label: 'Account number',
                          value: '${_account['account_number'] ?? ''}',
                        ),
                        if (_account['branch_code'] != null)
                          _PaymentDetailRow(
                            label: 'Branch code',
                            value: '${_account['branch_code']}',
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                _PaymentPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Contribution',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _PaymentDetailRow(
                        label: 'Monthly contribution',
                        value: _formatMoney(monthlyAmount),
                      ),
                      _PaymentDetailRow(
                        label: 'Period',
                        value: _periodLabel(_contribution['period_start']),
                      ),
                      _PaymentDetailRow(
                        label: 'Amount due',
                        value: _formatMoney(amountRemaining),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_paymentStatus != null) ...[
                  _PaymentStatusMessage(status: _paymentStatus!),
                  const SizedBox(height: 10),
                ],
                if (_paymentStatus == 'received' ||
                    _paymentStatus == 'received_unapplied')
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.white,
                    ),
                    child: const Text('Done'),
                  ),
                if (_paymentAttemptId != null) ...[
                  OutlinedButton.icon(
                    onPressed: _isCheckingStatus ? null : _checkPaymentStatus,
                    icon: _isCheckingStatus
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: const Text('Refresh payment status'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _openPaymentUrl,
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Reopen payment page'),
                  ),
                ] else
                  FilledButton(
                    key: const Key('paystack-pay-button'),
                    onPressed:
                        providerReady &&
                            _account.isNotEmpty &&
                            _contribution.isNotEmpty &&
                            !_isStartingPayment
                        ? _startPayment
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _isStartingPayment
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : const Text('Pay'),
                  ),
                if (!providerReady)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Online Paystack payments are not enabled for this Society yet. You can still transfer to the account above and submit proof for review.',
                      style: TextStyle(color: AppColors.muted, fontSize: 10),
                    ),
                  ),
                if (_contribution.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'There is no outstanding contribution available to pay.',
                      style: TextStyle(color: AppColors.muted, fontSize: 10),
                    ),
                  ),
              ],
            ),
    );
  }
}

class UploadPaymentProofScreen extends StatefulWidget {
  const UploadPaymentProofScreen({
    super.key,
    required this.api,
    required this.spaceId,
    required this.sessionToken,
  });

  final RegistrationApi api;
  final String spaceId;
  final String sessionToken;

  @override
  State<UploadPaymentProofScreen> createState() =>
      _UploadPaymentProofScreenState();
}

class _UploadPaymentProofScreenState extends State<UploadPaymentProofScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _amountController = TextEditingController();
  Map<String, dynamic> _contribution = {};
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;
  Uint8List? _imageBytes;
  String? _imageMimeType;
  String? _imageName;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final details = await widget.api.getSocietyPaymentDetails(
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
      );
      final contribution = _asMap(details['next_contribution']);
      if (!mounted) return;
      setState(() {
        _contribution = contribution;
        _amountController.text = '${contribution['amount_remaining'] ?? ''}';
      });
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 82,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final mimeType = lookupMimeType(file.name, headerBytes: bytes);
      if (mimeType != 'image/jpeg' &&
          mimeType != 'image/png' &&
          mimeType != 'image/webp') {
        _showMessage('Choose a JPEG, PNG, or WebP image.');
        return;
      }
      if (bytes.length > 5 * 1024 * 1024) {
        _showMessage('The receipt image must be 5 MB or smaller.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageMimeType = mimeType;
        _imageName = file.name;
      });
    } on Exception catch (error) {
      if (mounted) _showMessage('Could not open the camera or photos: $error');
    }
  }

  Future<void> _submit() async {
    final contributionId = _contribution['contribution_id'] as String?;
    final imageBytes = _imageBytes;
    final mimeType = _imageMimeType;
    final amount = double.tryParse(_amountController.text.trim());
    if (contributionId == null) {
      _showMessage(
        'There is no outstanding contribution to attach this proof to.',
      );
      return;
    }
    if (imageBytes == null || mimeType == null) {
      _showMessage('Choose or take a photo of your payment proof first.');
      return;
    }
    if (amount == null || amount <= 0) {
      _showMessage('Enter a valid payment amount.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await widget.api.submitSocietyPaymentProof(
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
        contributionId: contributionId,
        amount: amount,
        imageBase64: base64Encode(imageBytes),
        imageMimeType: mimeType,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Proof submitted'),
          content: const Text(
            'Your payment proof is pending Society review. This does not mark the contribution as paid.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on RegistrationApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showMessage(String message) {
    showAppErrorDialog(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Upload Payment Proof'),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.ink,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _LoadError(message: _error!, onRetry: _loadDetails)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _PaymentPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Contribution period',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _PaymentDetailRow(
                        label: 'Period',
                        value: _periodLabel(_contribution['period_start']),
                      ),
                      _PaymentDetailRow(
                        label: 'Outstanding',
                        value: _formatMoney(_contribution['amount_remaining']),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('payment-proof-amount'),
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Amount paid (R)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('payment-proof-camera'),
                        onPressed: () => _pickImage(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Take photo'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('payment-proof-gallery'),
                        onPressed: () => _pickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Choose image'),
                      ),
                    ),
                  ],
                ),
                if (_imageBytes != null) ...[
                  const SizedBox(height: 10),
                  _PaymentPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_imageName != null)
                          Text(
                            _imageName!,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 10,
                            ),
                          ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(
                            _imageBytes!,
                            height: 200,
                            width: double.infinity,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  key: const Key('submit-payment-proof'),
                  onPressed: _isSubmitting || _contribution.isEmpty
                      ? null
                      : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.white,
                          ),
                        )
                      : const Text('Submit'),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Proofs remain pending until an authorised Society officer reviews them.',
                    style: TextStyle(color: AppColors.muted, fontSize: 10),
                  ),
                ),
              ],
            ),
    );
  }
}

class SocietyPaymentAccountSettingsScreen extends StatefulWidget {
  const SocietyPaymentAccountSettingsScreen({
    super.key,
    required this.api,
    required this.spaceId,
    required this.sessionToken,
  });

  final RegistrationApi api;
  final String spaceId;
  final String sessionToken;

  @override
  State<SocietyPaymentAccountSettingsScreen> createState() =>
      _SocietyPaymentAccountSettingsScreenState();
}

class _SocietyPaymentAccountSettingsScreenState
    extends State<SocietyPaymentAccountSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _accountName = TextEditingController();
  final _accountNumber = TextEditingController();
  final _branchCode = TextEditingController();
  String? _selectedBank;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _accountName.dispose();
    _accountNumber.dispose();
    _branchCode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final details = await widget.api.getSocietyPaymentDetails(
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
      );
      final account = _asMap(details['bank_account']);
      if (!mounted) return;
      final bankName = account['bank_name'] as String?;
      _selectedBank = bankName?.isNotEmpty == true ? bankName : null;
      _accountName.text = '${account['account_name'] ?? ''}';
      _accountNumber.text = '${account['account_number'] ?? ''}';
      _branchCode.text = '${account['branch_code'] ?? ''}';
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      await widget.api.updateSocietyPaymentDetails(
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
        account: {
          'bankName': _selectedBank?.trim() ?? '',
          'accountName': _accountName.text.trim(),
          'accountNumber': _accountNumber.text.trim(),
          'branchCode': _branchCode.text.trim(),
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } on RegistrationApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMessage(String message) {
    showAppErrorDialog(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Society Receiving Account'),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.ink,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _LoadError(message: _error!, onRetry: _load)
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'These details are shown to Society members for contribution payments. Only the Chairperson or Treasurer can change them.',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: DropdownButtonFormField<String>(
                      key: const Key('society-bank-name'),
                      initialValue: _selectedBank,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Bank name',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        ...southAfricanBanks.map(
                          (bank) =>
                              DropdownMenuItem(value: bank, child: Text(bank)),
                        ),
                        if (_selectedBank != null &&
                            !southAfricanBanks.contains(_selectedBank))
                          DropdownMenuItem(
                            value: _selectedBank,
                            child: Text('$_selectedBank (currently saved)'),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _selectedBank = value),
                      validator: (value) =>
                          value == null ? 'Select a bank.' : null,
                    ),
                  ),
                  _accountField(
                    key: const Key('society-account-name'),
                    controller: _accountName,
                    label: 'Account name',
                    maxLength: 160,
                  ),
                  _accountField(
                    key: const Key('society-account-number'),
                    controller: _accountNumber,
                    label: 'Account number',
                    maxLength: 34,
                    keyboardType: TextInputType.number,
                  ),
                  _accountField(
                    key: const Key('society-branch-code'),
                    controller: _branchCode,
                    label: 'Branch code (optional)',
                    maxLength: 12,
                    required: false,
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    key: const Key('save-society-payment-account'),
                    onPressed: _isSaving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : const Text('Save bank details'),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _accountField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required int maxLength,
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
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (required && text.isEmpty) return 'This field is required.';
          if (required && text.length < 4 && label == 'Account number') {
            return 'Enter a valid account number.';
          }
          return null;
        },
      ),
    );
  }
}

class SocietyPaymentProofReviewPanel extends StatefulWidget {
  const SocietyPaymentProofReviewPanel({
    super.key,
    required this.api,
    required this.spaceId,
    required this.sessionToken,
    this.onReviewed,
  });

  final RegistrationApi api;
  final String spaceId;
  final String sessionToken;
  final VoidCallback? onReviewed;

  @override
  State<SocietyPaymentProofReviewPanel> createState() =>
      _SocietyPaymentProofReviewPanelState();
}

class _SocietyPaymentProofReviewPanelState
    extends State<SocietyPaymentProofReviewPanel> {
  List<Map<String, dynamic>> _proofs = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final proofs = await widget.api.listPendingSocietyPaymentProofs(
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
      );
      if (mounted) setState(() => _proofs = proofs);
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _review(Map<String, dynamic> proof) async {
    final reviewed = await showDialog<bool>(
      context: context,
      builder: (_) => _PaymentProofReviewDialog(
        api: widget.api,
        spaceId: widget.spaceId,
        sessionToken: widget.sessionToken,
        proof: proof,
      ),
    );
    if (reviewed == true && mounted) {
      await _load();
      widget.onReviewed?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PaymentPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Payment proofs awaiting review',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                key: const Key('refresh-payment-proofs'),
                onPressed: _isLoading ? null : _load,
                icon: const Icon(Icons.refresh, size: 18),
                tooltip: 'Refresh',
              ),
            ],
          ),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Text(_error!, style: const TextStyle(color: AppColors.muted))
          else if (_proofs.isEmpty)
            const Text(
              'No payment proofs are waiting for review.',
              style: TextStyle(color: AppColors.muted, fontSize: 10),
            )
          else
            ..._proofs.map((proof) {
              final proofId = proof['payment_proof_id'] as String? ?? '';
              return Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${proof['given_name'] ?? ''} ${proof['surname'] ?? ''} · ${proof['member_number'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatMoney(proof['amount'])} · ${_periodLabel(proof['period_start'])}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 10,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: Key('review-payment-proof-$proofId'),
                        onPressed: () => _review(proof),
                        child: const Text('Review proof'),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _PaymentProofReviewDialog extends StatefulWidget {
  const _PaymentProofReviewDialog({
    required this.api,
    required this.spaceId,
    required this.sessionToken,
    required this.proof,
  });

  final RegistrationApi api;
  final String spaceId;
  final String sessionToken;
  final Map<String, dynamic> proof;

  @override
  State<_PaymentProofReviewDialog> createState() =>
      _PaymentProofReviewDialogState();
}

class _PaymentProofReviewDialogState extends State<_PaymentProofReviewDialog> {
  Uint8List? _image;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    try {
      final response = await widget.api.getSocietyPaymentProofImage(
        spaceId: widget.spaceId,
        paymentProofId: '${widget.proof['payment_proof_id']}',
        sessionToken: widget.sessionToken,
      );
      final encoded = response['image_base64'] as String?;
      if (encoded == null) {
        throw const RegistrationApiException(
          'The server did not return the proof image.',
        );
      }
      if (mounted) setState(() => _image = base64Decode(encoded));
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException {
      if (mounted) {
        setState(() => _error = 'The proof image could not be read.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _decide(String decision) async {
    setState(() => _isSubmitting = true);
    try {
      await widget.api.reviewSocietyPaymentProof(
        spaceId: widget.spaceId,
        paymentProofId: '${widget.proof['payment_proof_id']}',
        sessionToken: widget.sessionToken,
        decision: decision,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on RegistrationApiException catch (error) {
      if (mounted) showAppErrorDialog(context, error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        '${widget.proof['given_name'] ?? ''} ${widget.proof['surname'] ?? ''}',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_formatMoney(widget.proof['amount'])} · ${_periodLabel(widget.proof['period_start'])}',
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
              const SizedBox(height: 10),
              if (_isLoading)
                const Center(child: CircularProgressIndicator())
              else if (_error != null)
                Text(_error!)
              else if (_image != null)
                Image.memory(_image!, fit: BoxFit.contain),
              const SizedBox(height: 10),
              TextField(
                key: const Key('payment-proof-review-note'),
                controller: _noteController,
                maxLength: 500,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Review note (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('reject-payment-proof'),
          onPressed: _isSubmitting || _isLoading || _error != null
              ? null
              : () => _decide('reject'),
          child: const Text('Reject'),
        ),
        FilledButton(
          key: const Key('approve-payment-proof'),
          onPressed: _isSubmitting || _isLoading || _error != null
              ? null
              : () => _decide('approve'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.forest,
            foregroundColor: AppColors.white,
          ),
          child: const Text('Approve payment'),
        ),
      ],
    );
  }
}

class _PaymentStatusMessage extends StatelessWidget {
  const _PaymentStatusMessage({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final message = switch (status) {
      'received' => 'Payment confirmed by Paystack.',
      'received_unapplied' => 'Paystack confirms receipt, but the contribution needs Society reconciliation.',
      'pending' ||
      'initiating' => 'Payment is pending confirmation from Paystack.',
      'unsettled' => 'Paystack has not confirmed receipt. Please contact the Society Treasurer.',
      'failed' => 'The payment request failed. You can try again.',
      'expired' => 'The payment request expired.',
      'cancelled' => 'The payment request was cancelled.',
      _ => 'Payment status: $status',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF1EC),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(message, style: const TextStyle(fontSize: 11)),
    );
  }
}

class _PaymentPanel extends StatelessWidget {
  const _PaymentPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}

class _PaymentDetailRow extends StatelessWidget {
  const _PaymentDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          SizedBox(
            width: 126,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 10),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: const TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

Map<String, dynamic> _asMap(dynamic value) =>
    value is Map ? value.cast<String, dynamic>() : <String, dynamic>{};

String _formatMoney(dynamic amount) {
  final value = amount is num ? amount : num.tryParse('$amount');
  return value == null ? 'Not configured' : 'R${value.toStringAsFixed(2)}';
}

String _periodLabel(dynamic value) {
  final date = value == null ? null : DateTime.tryParse('$value');
  if (date == null) return 'No period available';
  return '${_monthName(date.month)} ${date.year}';
}

String _monthName(int month) => switch (month) {
  1 => 'January',
  2 => 'February',
  3 => 'March',
  4 => 'April',
  5 => 'May',
  6 => 'June',
  7 => 'July',
  8 => 'August',
  9 => 'September',
  10 => 'October',
  11 => 'November',
  12 => 'December',
  _ => '',
};
