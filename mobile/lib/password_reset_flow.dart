import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'registration_api.dart';

class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen({super.key, required this.api});

  final RegistrationApi api;

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final _identityFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  final _identityController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isSubmitting = false;
  bool _codeRequested = false;
  bool _isComplete = false;
  String? _developmentCode;
  String? _message;
  String? _errorMessage;

  @override
  void dispose() {
    _identityController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_isSubmitting ||
        !(_identityFormKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.api.requestPasswordReset(
        _identityController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _codeRequested = true;
        _developmentCode = result['otpForDevelopment'] as String?;
        _message = result['message'] as String? ?? 'If an active account with a verified contact exists, a reset code has been requested.';
      });
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _completeReset() async {
    if (_isSubmitting || !(_resetFormKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.api.confirmPasswordReset(
        identity: _identityController.text.trim(),
        code: _codeController.text.trim(),
        newPassword: _passwordController.text,
      );
      if (!mounted) return;
      setState(() {
        _isComplete = true;
        _message =
            result['message'] as String? ??
            'Password updated. Sign in with your new password.';
      });
    } on RegistrationApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _copyDevelopmentCode() async {
    final code = _developmentCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) setState(() => _message = 'Development code copied.');
  }

  void _useAnotherAccount() {
    setState(() {
      _codeRequested = false;
      _developmentCode = null;
      _message = null;
      _errorMessage = null;
      _codeController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Forgot password')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isComplete ? 'Password updated' : 'Reset your password',
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isComplete
                        ? 'You can now sign in with your new password.'
                        : 'Enter your username or verified email to request a reset code.',
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _message!,
                      key: const Key('password-reset-message'),
                      style: TextStyle(color: colors.primary),
                    ),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      key: const Key('password-reset-error'),
                      style: TextStyle(color: colors.error),
                    ),
                  ],
                  if (_isComplete) ...[
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('password-reset-back-to-login'),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Back to sign in'),
                    ),
                  ] else ...[
                    const SizedBox(height: 24),
                    Form(
                      key: _identityFormKey,
                      child: TextFormField(
                        key: const Key('password-reset-identity'),
                        controller: _identityController,
                        readOnly: _codeRequested,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'Username or verified email',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final identity = value?.trim() ?? '';
                          if (identity.length < 3) {
                            return 'Enter your username or email';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!_codeRequested)
                      FilledButton(
                        key: const Key('request-password-reset-code'),
                        onPressed: _isSubmitting ? null : _requestCode,
                        child: Text(
                          _isSubmitting ? 'Requesting code…' : 'Request code',
                        ),
                      )
                    else ...[
                      if (_developmentCode != null)
                        Card(
                          key: const Key(
                            'password-reset-development-code-card',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Local development code',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      SelectableText(
                                        _developmentCode!,
                                        key: const Key(
                                          'password-reset-development-code',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Copy code',
                                  onPressed: _copyDevelopmentCode,
                                  icon: const Icon(Icons.copy),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Form(
                        key: _resetFormKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              key: const Key('password-reset-code'),
                              controller: _codeController,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              decoration: const InputDecoration(
                                labelText: 'Six-digit reset code',
                                border: OutlineInputBorder(),
                                counterText: '',
                              ),
                              validator: (value) {
                                if (!RegExp(r'^\d{6}$').hasMatch(value ?? '')) {
                                  return 'Enter the six-digit code';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const Key('password-reset-new-password'),
                              controller: _passwordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'New password',
                                helperText: 'Use at least 8 characters.',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if ((value ?? '').length < 8) {
                                  return 'Use at least 8 characters';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const Key('password-reset-confirm-password'),
                              controller: _confirmPasswordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Confirm new password',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if (value != _passwordController.text) {
                                  return 'Passwords do not match';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              key: const Key('confirm-password-reset'),
                              onPressed: _isSubmitting ? null : _completeReset,
                              child: Text(
                                _isSubmitting
                                    ? 'Updating password…'
                                    : 'Update password',
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _isSubmitting ? null : _useAnotherAccount,
                        child: const Text('Use another account'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
