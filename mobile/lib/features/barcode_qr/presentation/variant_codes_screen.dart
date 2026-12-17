import 'package:flutter/material.dart';

import 'package:crafting_mpos/app/application_session_controller.dart';
import 'package:crafting_mpos/core/database/app_database.dart';

import '../models/generated_code.dart';
import '../services/code_generation_service.dart';
import '../services/product_code_service.dart';
import '../widgets/barcode_preview.dart';
import '../widgets/qr_code_preview.dart';

class VariantCodesScreen extends StatefulWidget {
  const VariantCodesScreen({
    super.key,
    required this.controller,
    required this.variant,
    required this.productCodeService,
    this.codeGenerationService = const CodeGenerationService(),
  });

  final ApplicationSessionController controller;
  final ProductVariant variant;
  final ProductCodeService productCodeService;
  final CodeGenerationService codeGenerationService;

  @override
  State<VariantCodesScreen> createState() => _VariantCodesScreenState();
}

class _VariantCodesScreenState extends State<VariantCodesScreen> {
  List<ProductCode> _codes = const [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  String? get _businessId => widget.controller.session?.user.businessId;

  bool get _canUpdate => widget.controller.hasPermission('products.update');

  @override
  void initState() {
    super.initState();
    _loadCodes();
  }

  Future<void> _loadCodes() async {
    final businessId = _businessId;

    if (businessId == null || businessId.isEmpty) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'An authenticated business session is required.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final codes = await widget.productCodeService.getVariantCodes(
        businessId: businessId,
        variantId: widget.variant.id,
      );

      if (!mounted) return;

      setState(() {
        _codes = codes;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load product codes: $error';
      });
    }
  }

  Future<void> _addCode() async {
    if (!_canUpdate || _isSaving) return;

    final result = await _showCodeDialog();

    if (result == null || !mounted) return;

    final businessId = _businessId;
    if (businessId == null) return;

    setState(() => _isSaving = true);

    try {
      widget.codeGenerationService.generate(
        data: result.code,
        format: result.format,
      );

      await widget.productCodeService.createCode(
        businessId: businessId,
        variantId: widget.variant.id,
        code: result.code,
        codeType: result.format == GeneratedCodeFormat.qrCode
            ? 'QR'
            : 'CODE128',
        isPrimary: _codes.isEmpty,
      );

      if (!mounted) return;

      _showMessage(
        _codes.isEmpty
            ? 'Code added and set as primary.'
            : 'Code added successfully.',
      );

      await _loadCodes();
    } catch (error) {
      if (!mounted) return;
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _editCode(ProductCode code) async {
    if (!_canUpdate || _isSaving) return;

    final result = await _showCodeDialog(existing: code);

    if (result == null || !mounted) return;

    final businessId = _businessId;
    if (businessId == null) return;

    setState(() => _isSaving = true);

    try {
      widget.codeGenerationService.generate(
        data: result.code,
        format: result.format,
      );

      final updated = await widget.productCodeService.updateCode(
        businessId: businessId,
        codeId: code.id,
        code: result.code,
        codeType: result.format == GeneratedCodeFormat.qrCode
            ? 'QR'
            : 'CODE128',
      );

      if (!mounted) return;

      if (!updated) {
        _showMessage('This code could not be found.');
      } else {
        _showMessage('Code updated successfully.');
      }

      await _loadCodes();
    } catch (error) {
      if (!mounted) return;
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _setPrimary(ProductCode code) async {
    if (!_canUpdate || _isSaving || code.isPrimary) return;

    final businessId = _businessId;
    if (businessId == null) return;

    setState(() => _isSaving = true);

    try {
      final updated = await widget.productCodeService.setPrimaryCode(
        businessId: businessId,
        codeId: code.id,
      );

      if (!mounted) return;

      _showMessage(
        updated ? 'Primary code updated.' : 'This code could not be found.',
      );

      await _loadCodes();
    } catch (error) {
      if (!mounted) return;
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteCode(ProductCode code) async {
    if (!_canUpdate || _isSaving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete code?'),
        content: Text(
          'Are you sure you want to delete "${code.code}"? '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final businessId = _businessId;
    if (businessId == null) return;

    setState(() => _isSaving = true);

    try {
      final deleted = await widget.productCodeService.deleteCode(
        businessId: businessId,
        codeId: code.id,
      );

      if (!mounted) return;

      _showMessage(
        deleted ? 'Code deleted successfully.' : 'This code no longer exists.',
      );

      await _loadCodes();
    } catch (error) {
      if (!mounted) return;
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<_CodeFormResult?> _showCodeDialog({ProductCode? existing}) {
    final formKey = GlobalKey<FormState>();
    String enteredCode = existing?.code ?? '';

    String selectedType = existing?.codeType ?? 'CODE128';

    return showDialog<_CodeFormResult>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add code' : 'Edit code'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Enter the barcode or QR code value. '
                    'The value must be unique within this business.',
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    initialValue: enteredCode,
                    onSaved: (value) => enteredCode = value?.trim() ?? '',
                    autofocus: true,
                    maxLength: CodeGenerationService.maxDataLength,
                    decoration: const InputDecoration(
                      labelText: 'Code value',
                      hintText: 'Enter barcode or QR data',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final normalized = value?.trim() ?? '';

                      if (normalized.isEmpty) {
                        return 'Code value is required.';
                      }

                      if (normalized.length >
                          CodeGenerationService.maxDataLength) {
                        return 'Maximum length is 255 characters.';
                      }

                      try {
                        widget.codeGenerationService.generate(
                          data: normalized,
                          format: selectedType == 'QR'
                              ? GeneratedCodeFormat.qrCode
                              : GeneratedCodeFormat.code128,
                        );
                      } catch (error) {
                        return _friendlyError(error);
                      }

                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'Code format',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'CODE128',
                        child: Text('CODE128 Barcode'),
                      ),
                      DropdownMenuItem(value: 'QR', child: Text('QR Code')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => selectedType = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;

                formKey.currentState!.save();

                Navigator.pop(
                  dialogContext,
                  _CodeFormResult(
                    code: enteredCode,
                    format: selectedType == 'QR'
                        ? GeneratedCodeFormat.qrCode
                        : GeneratedCodeFormat.code128,
                  ),
                );
              },
              child: Text(existing == null ? 'Add code' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }

  String _friendlyError(Object error) {
    final message = error.toString();

    if (message.contains('already registered')) {
      return 'This code is already registered in this business.';
    }

    if (message.contains('CODE128 supports')) {
      return 'CODE128 supports only ASCII and Latin-1 characters. '
          'Choose QR for Unicode data.';
    }

    if (message.contains('cannot be empty')) {
      return 'Code value cannot be empty.';
    }

    if (message.contains('255 characters')) {
      return 'Code value cannot exceed 255 characters.';
    }

    if (message.contains('invalid for')) {
      return 'The supplied value is invalid for the selected format.';
    }

    return message.replaceFirst('Bad state: ', '');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildPreview(ProductCode code) {
    try {
      final generated = widget.codeGenerationService.generate(
        data: code.code,
        format: code.codeType == 'QR'
            ? GeneratedCodeFormat.qrCode
            : GeneratedCodeFormat.code128,
      );

      if (generated.format == GeneratedCodeFormat.qrCode) {
        return QrCodePreview(generatedCode: generated, size: 160);
      }

      return BarcodePreview(generatedCode: generated, height: 100);
    } catch (_) {
      return const Text('Preview unavailable for this code.');
    }
  }

  Widget _buildCodeCard(ProductCode code) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    code.codeType == 'QR' ? 'QR Code' : 'CODE128 Barcode',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (code.isPrimary)
                  Chip(
                    avatar: const Icon(Icons.star, size: 16),
                    label: const Text('Primary'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Center(child: _buildPreview(code)),
            const SizedBox(height: 12),
            SelectableText(
              code.code,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (_canUpdate && !code.isPrimary)
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => _setPrimary(code),
                    icon: const Icon(Icons.star_outline),
                    label: const Text('Set primary'),
                  ),
                if (_canUpdate)
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => _editCode(code),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                  ),
                if (_canUpdate)
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => _deleteCode(code),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Codes'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading || _isSaving ? null : _loadCodes,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: _canUpdate
          ? FloatingActionButton.extended(
              onPressed: _isSaving ? null : _addCode,
              icon: const Icon(Icons.add),
              label: const Text('Add code'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.variant.name,
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.variant.sku == null ||
                                    widget.variant.sku!.isEmpty
                                ? 'No SKU assigned'
                                : 'SKU: ${widget.variant.sku}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${_codes.length} registered '
                            '${_codes.length == 1 ? 'code' : 'codes'}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!_canUpdate)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'You have view-only access. Contact an administrator '
                      'if you need to manage product codes.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _errorMessage != null
                      ? _buildErrorState()
                      : _codes.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _loadCodes,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                            itemCount: _codes.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) =>
                                _buildCodeCard(_codes[index]),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(_errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loadCodes,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_2, size: 64),
            const SizedBox(height: 16),
            Text(
              'No codes registered',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Add a barcode or QR code to identify this product variant.',
              textAlign: TextAlign.center,
            ),
            if (_canUpdate) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _isSaving ? null : _addCode,
                icon: const Icon(Icons.add),
                label: const Text('Add first code'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CodeFormResult {
  const _CodeFormResult({required this.code, required this.format});

  final String code;
  final GeneratedCodeFormat format;
}
