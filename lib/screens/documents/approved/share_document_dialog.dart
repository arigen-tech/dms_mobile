import 'package:flutter/material.dart';

import '../../../models/document_model.dart';
import '../../../models/user_model.dart';
import '../../../services/api/api_service.dart';

class ShareDocumentDialog extends StatefulWidget {
  const ShareDocumentDialog({
    super.key,
    required this.document,
    required this.user,
    required this.apiService,
  });

  final DocumentModel document;
  final UserModel user;
  final ApiService apiService;

  @override
  State<ShareDocumentDialog> createState() => _ShareDocumentDialogState();
}

class _ShareDocumentDialogState extends State<ShareDocumentDialog> {
  bool _isLoading = true;
  bool _isSharing = false;
  bool _hasResult = false;
  bool _shareSucceeded = false;
  String? _error;
  String? _resultMessage;
  List<Map<String, dynamic>> _employees = const [];
  List<Map<String, dynamic>> _shares = const [];
  List<int> _documentDetailIds = const [];
  final Set<int> _selectedRecipientIds = {};

  String get _headerId => widget.document.headerId!;

  List<int> get _detailIds => _documentDetailIds;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.apiService.getCurrentBranchDepartmentEmployees(
          user: widget.user,
        ),
        widget.apiService.getDocumentShares(
          user: widget.user,
          documentHeaderId: _headerId,
        ),
      ]);
      var detailIds = widget.document.documentDetailIds;
      if (detailIds.isEmpty) {
        final details = await widget.apiService.getAllDocumentDetails(
          user: widget.user,
          documentHeaderId: _headerId,
        );
        detailIds = details.documentDetailIds;
      }
      if (!mounted) return;
      setState(() {
        _employees = results[0].where(_isEligibleEmployee).toList();
        _shares = results[1];
        _documentDetailIds = detailIds;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _isEligibleEmployee(Map<String, dynamic> employee) {
    final id = _employeeId(employee);
    if (id == null || id == widget.user.id) return false;
    final active = employee['active'] ?? employee['isActive'];
    if (active == false ||
        active?.toString().toLowerCase() == 'false' ||
        active?.toString() == '0' ||
        active?.toString().toLowerCase() == 'inactive') {
      return false;
    }
    final status = employee['status']?.toString().toLowerCase();
    return status != 'inactive';
  }

  int? _employeeId(Map<String, dynamic> employee) {
    final rawId = employee['id'];
    return rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
  }

  String _employeeName(Map<String, dynamic> employee) {
    for (final key in const ['name', 'employeeName', 'email', 'employeeId']) {
      final value = employee[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return 'Employee ${_employeeId(employee)}';
  }

  Future<void> _share() async {
    final detailIds = _detailIds;
    if (detailIds.isEmpty) {
      setState(
        () => _error = 'This document has no valid attached file detail IDs.',
      );
      return;
    }
    if (_selectedRecipientIds.isEmpty) {
      setState(() => _error = 'Select at least one recipient.');
      return;
    }

    final selectedEmployees = _employees
        .where(
          (employee) => _selectedRecipientIds.contains(_employeeId(employee)),
        )
        .toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Share document?'),
        content: Text(
          'Share "${widget.document.title}" with '
          '${selectedEmployees.map(_employeeName).join(', ')}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Share'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isSharing = true;
      _error = null;
    });
    try {
      await widget.apiService.shareDocument(
        user: widget.user,
        documentHeaderId: _headerId,
        documentDetailIds: detailIds,
        recipientIds: _selectedRecipientIds.toList(),
        endTime: null,
      );
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _hasResult = true;
          _shareSucceeded = false;
          _resultMessage = error.message;
          _isSharing = false;
        });
      }
      return;
    }

    String? refreshError;
    try {
      await widget.apiService.getDocumentShares(
        user: widget.user,
        documentHeaderId: _headerId,
      );
    } on ApiException catch (error) {
      refreshError = error.message;
    }
    if (mounted) {
      setState(() {
        _hasResult = true;
        _shareSucceeded = true;
        _resultMessage = refreshError == null
            ? 'The selected recipients can now access this document.'
            : 'The document was shared, but the share list could not be refreshed: $refreshError';
        _isSharing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailCount = _detailIds.length;
    final namedShareRecipients = _shares
        .map(_shareRecipient)
        .whereType<String>()
        .toList();
    final existingSharesLabel = _shares.isEmpty
        ? 'No existing shares.'
        : namedShareRecipients.isEmpty
        ? '${_shares.length} existing recipient${_shares.length == 1 ? '' : 's'}.'
        : 'Already shared with: ${namedShareRecipients.join(', ')}'
              '${namedShareRecipients.length < _shares.length ? ' + ${_shares.length - namedShareRecipients.length} more' : ''}.';
    return AlertDialog(
      title: Text(
        _hasResult ? 'Share result' : 'Shares for ${widget.document.title}',
      ),
      content: SizedBox(
        width: 440,
        height: 440,
        child: _hasResult
            ? _buildResultView(context)
            : _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select one or more recipients'),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _employees.isEmpty
                        ? const Center(
                            child: Text('No active employees are available.'),
                          )
                        : ListView.builder(
                            itemCount: _employees.length,
                            itemBuilder: (context, index) {
                              final employee = _employees[index];
                              final id = _employeeId(employee)!;
                              return CheckboxListTile(
                                key: ValueKey('share-recipient-$id'),
                                contentPadding: EdgeInsets.zero,
                                value: _selectedRecipientIds.contains(id),
                                title: Text(_employeeName(employee)),
                                subtitle:
                                    employee['email'] == null ||
                                        employee['email'].toString() ==
                                            _employeeName(employee)
                                    ? null
                                    : Text(employee['email'].toString()),
                                onChanged: _isSharing
                                    ? null
                                    : (selected) {
                                        setState(() {
                                          if (selected == true) {
                                            _selectedRecipientIds.add(id);
                                          } else {
                                            _selectedRecipientIds.remove(id);
                                          }
                                          _error = null;
                                        });
                                      },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    detailCount == 0
                        ? 'No valid attachment details are available to share.'
                        : 'All $detailCount attached file${detailCount == 1 ? '' : 's'} will be included.',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    existingSharesLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        if (_hasResult)
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          )
        else ...[
          TextButton(
            onPressed: _isSharing ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed:
                _isLoading ||
                    _isSharing ||
                    _employees.isEmpty ||
                    detailCount == 0
                ? null
                : _share,
            child: _isSharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Share document'),
          ),
        ],
      ],
    );
  }

  Widget _buildResultView(BuildContext context) {
    final color = _shareSucceeded
        ? Colors.green
        : Theme.of(context).colorScheme.error;
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _shareSucceeded
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
                color: color,
                size: 76,
              ),
              const SizedBox(height: 20),
              Text(
                _shareSucceeded
                    ? 'Document shared successfully'
                    : 'Unable to share document',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (_resultMessage != null) ...[
                const SizedBox(height: 16),
                Text(
                  _resultMessage!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String? _shareRecipient(Map<String, dynamic> share) {
    for (final key in const [
      'employeeName',
      'recipientName',
      'sharedWithName',
      'name',
      'email',
      'username',
    ]) {
      final value = share[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    for (final key in const [
      'employee',
      'recipient',
      'sharedWith',
      'sharedTo',
    ]) {
      final value = share[key];
      if (value is Map) {
        for (final nameKey in const ['name', 'employeeName', 'email']) {
          final name = value[nameKey]?.toString().trim();
          if (name != null && name.isNotEmpty) return name;
        }
        final nestedId = _employeeId(Map<String, dynamic>.from(value));
        if (nestedId != null) {
          final employee = _employees.where(
            (row) => _employeeId(row) == nestedId,
          );
          if (employee.isNotEmpty) return _employeeName(employee.first);
        }
      }
    }
    for (final key in const [
      'recipientId',
      'employeeId',
      'sharedWithId',
      'sharedToId',
    ]) {
      final rawId = share[key];
      final id = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
      if (id != null) {
        final employee = _employees.where((row) => _employeeId(row) == id);
        if (employee.isNotEmpty) return _employeeName(employee.first);
      }
    }
    return null;
  }
}
