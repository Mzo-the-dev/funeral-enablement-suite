import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'error_dialog.dart';
import 'registration_api.dart';

class PlatformAdminSpaceManagementScreen extends StatelessWidget {
  const PlatformAdminSpaceManagementScreen({
    required this.api,
    required this.sessionToken,
    super.key,
  });

  final RegistrationApi api;
  final String sessionToken;

  @override
  Widget build(BuildContext context) {
    final categories = [
      (
        title: 'Society',
        subtitle: 'View registered Societies and their status',
        icon: Icons.groups_outlined,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PlatformAdminSocietyListScreen(
              api: api,
              sessionToken: sessionToken,
            ),
          ),
        ),
      ),
      (
        title: 'Parlor',
        subtitle: 'Management tools coming soon',
        icon: Icons.business_outlined,
        onTap: () => _showComingSoon(context, 'Parlor'),
      ),
      (
        title: 'Suppliers',
        subtitle: 'Management tools coming soon',
        icon: Icons.inventory_2_outlined,
        onTap: () => _showComingSoon(context, 'Suppliers'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Space Management')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final category in categories)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                key: Key('space-management-${category.title.toLowerCase()}'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                leading: Icon(category.icon, color: AppColors.forest),
                title: Text(
                  category.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(category.subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: category.onTap,
              ),
            ),
        ],
      ),
    );
  }

  void _showComingSoon(BuildContext context, String category) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$category management is coming soon.')),
    );
  }
}

class PlatformAdminSocietyListScreen extends StatefulWidget {
  const PlatformAdminSocietyListScreen({
    required this.api,
    required this.sessionToken,
    super.key,
  });

  final RegistrationApi api;
  final String sessionToken;

  @override
  State<PlatformAdminSocietyListScreen> createState() =>
      _PlatformAdminSocietyListScreenState();
}

class _PlatformAdminSocietyListScreenState
    extends State<PlatformAdminSocietyListScreen> {
  List<Map<String, dynamic>> _societies = [];
  String? _error;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSocieties();
  }

  Future<void> _loadSocieties() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final societies = await widget.api.listPlatformAdminSocieties(
        widget.sessionToken,
      );
      if (!mounted) return;
      setState(() {
        _societies = societies;
        _isLoading = false;
      });
    } on RegistrationApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Societies'),
        actions: [
          IconButton(
            tooltip: 'Refresh societies',
            onPressed: _isLoading ? null : _loadSocieties,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Could not load societies. $_error'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _loadSocieties,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : _societies.isEmpty
          ? const Center(child: Text('No registered societies yet.'))
          : RefreshIndicator(
              onRefresh: _loadSocieties,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _societies.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final society = _societies[index];
                  final status =
                      society['management_status']?.toString() ?? 'UnPaid';
                  final societyId = society['society_id']?.toString() ?? '';
                  return Card(
                    key: Key(
                      'managed-society-${society['society_id'] ?? index}',
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(
                            title: Text(
                              society['society_name']?.toString() ??
                                  'Unnamed Society',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${society['society_code'] ?? ''}'
                              '${society['billing_interval'] == null ? '' : ' · ${society['billing_interval']}'}',
                            ),
                            trailing: _SocietyManagementStatus(status: status),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              key: Key('paystack-subaccount-$societyId'),
                              onPressed: societyId.isEmpty || _isLoading
                                  ? null
                                  : () => _managePaystackSubaccount(
                                      context,
                                      societyId,
                                    ),
                              icon: const Icon(Icons.account_balance, size: 18),
                              label: const Text('Paystack setup'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Future<void> _managePaystackSubaccount(
    BuildContext context,
    String societyId,
  ) async {
    try {
      final details = await widget.api
          .getPlatformAdminPaystackSubaccountDetails(
            sessionToken: widget.sessionToken,
            societyId: societyId,
          );
      if (!context.mounted) return;
      final bankAccount = _asMap(details['bank_account']);
      final status = details['status']?.toString() ?? 'not_configured';
      final environment = details['environment']?.toString() ?? 'unconfigured';
      final canProvision =
          bankAccount.isNotEmpty &&
          (status == 'not_configured' ||
              status == 'failed' ||
              status == 'inactive');
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            canProvision ? 'Set up Paystack settlement' : 'Paystack settlement',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${details['society_name'] ?? 'Society'} · $environment'),
                const SizedBox(height: 12),
                if (bankAccount.isEmpty)
                  const Text(
                    'Add the Society receiving bank details before setting up Paystack.',
                  )
                else ...[
                  Text('Bank: ${bankAccount['bank_name'] ?? ''}'),
                  Text('Account name: ${bankAccount['account_name'] ?? ''}'),
                  Text(
                    'Account number: ${bankAccount['account_number'] ?? ''}',
                  ),
                  if (bankAccount['branch_code'] != null)
                    Text('Branch code: ${bankAccount['branch_code']}'),
                  const SizedBox(height: 12),
                  if (status == 'active')
                    const Text('This Society already has an active subaccount.')
                  else if (status == 'pending')
                    const Text(
                      'Paystack created the subaccount, but it is not active yet. Do not retry; reconcile its status with Paystack.',
                    )
                  else if (status == 'provisioning')
                    const Text(
                      'A subaccount creation is in progress or needs manual reconciliation. Do not retry.',
                    )
                  else if (status == 'inactive')
                    const Text(
                      'The saved bank details changed after the previous subaccount was created. Confirm the new details before creating a replacement.',
                    )
                  else
                    const Text(
                      'Creating this subaccount sends the bank details shown above to Paystack. The Society will bear Paystack transaction fees; the platform share is zero.',
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Close'),
            ),
            if (canProvision)
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Confirm and create'),
              ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;

      final result = await widget.api.provisionPlatformAdminPaystackSubaccount(
        sessionToken: widget.sessionToken,
        societyId: societyId,
      );
      if (!context.mounted) return;
      final resultStatus = result['status']?.toString();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              resultStatus == 'active'
                  ? 'Paystack subaccount is active for this Society.'
                  : 'Paystack subaccount status: ${resultStatus ?? 'unknown'}.',
            ),
          ),
        );
      await _loadSocieties();
    } on RegistrationApiException catch (error) {
      if (!context.mounted) return;
      showAppErrorDialog(context, error.message);
    }
  }
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.map((key, value) => MapEntry('$key', value));
  return {};
}

class _SocietyManagementStatus extends StatelessWidget {
  const _SocietyManagementStatus({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('society-management-status-${status.toLowerCase()}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: status == 'Active' ? AppColors.forest.withAlpha(24) : null,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: status == 'Active' ? AppColors.forest : AppColors.muted,
        ),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: status == 'Active' ? AppColors.forest : AppColors.ink,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
