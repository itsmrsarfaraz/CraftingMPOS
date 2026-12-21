import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/responsive.dart';
import '../controllers/license_activation_controller.dart';
import '../models/license_activation_result.dart';

enum _ActivationMode { shortKey, legacyCode }

class LicenseActivationScreen extends StatefulWidget {
  const LicenseActivationScreen({super.key, required this.controller});

  final LicenseActivationController controller;

  @override
  State<LicenseActivationScreen> createState() =>
      _LicenseActivationScreenState();
}

class _LicenseActivationScreenState extends State<LicenseActivationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _businessNameController = TextEditingController();
  final _activationCodeController = TextEditingController();
  final _activationKeyController = TextEditingController();

  _ActivationMode _mode = _ActivationMode.legacyCode;

  String? _packageJson;
  String? _packageFileName;
  bool _isPickingFile = false;

  @override
  void dispose() {
    _businessNameController.dispose();
    _activationCodeController.dispose();
    _activationKeyController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    if (_mode == _ActivationMode.legacyCode) {
      await widget.controller.activate(
        businessName: _businessNameController.text.trim(),
        activationCode: _activationCodeController.text.trim(),
      );
      return;
    }

    final package = _packageJson;

    if (package == null) {
      _showMessage('Please import your .cmplicense file first.');
      return;
    }

    await widget.controller.activateWithKey(
      businessName: _businessNameController.text.trim(),
      packageJson: package,
      activationKey: _activationKeyController.text,
    );
  }

  Future<void> _pickLicenseFile() async {
    if (_isPickingFile || widget.controller.isActivating) return;

    setState(() => _isPickingFile = true);

    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['cmplicense'],
      );

      if (!mounted || file == null) return;

      final bytes = await file.readAsBytes();

      if (!mounted) return;

      if (bytes.isEmpty) {
        _showMessage('Could not read the selected license file.');
        return;
      }

      if (bytes.length > 4096) {
        _showMessage('The selected license file is too large.');
        return;
      }

      final packageJson = utf8.decode(bytes).trim();

      if (packageJson.isEmpty) {
        _showMessage('The selected license file is empty.');
        return;
      }

      final decoded = jsonDecode(packageJson);

      if (decoded is! Map<String, dynamic> ||
          decoded['format'] != 'CraftingMPOS-License' ||
          decoded['version'] != 1 ||
          decoded['activation_key'] is! String ||
          decoded['license_code'] is! String) {
        _showMessage('The selected file is not a valid CraftingMPOS license.');
        return;
      }

      setState(() {
        _packageJson = packageJson;
        _packageFileName = file.name;
      });

      widget.controller.reset();
    } on FormatException {
      if (mounted) {
        _showMessage('The selected license file is not valid JSON or UTF-8.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not import the selected license file.');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingFile = false);
      }
    }
  }

  Future<void> _pasteActivationCode() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);

    if (!mounted || clipboard?.text == null) return;

    final value = clipboard!.text!.trim();

    if (value.isEmpty) return;

    _activationCodeController.text = value;
    widget.controller.reset();
  }

  void _changeMode(_ActivationMode mode) {
    if (_mode == mode || widget.controller.isActivating) return;

    setState(() => _mode = mode);
    widget.controller.reset();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  String? _validateBusinessName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) return 'Please enter your business name.';
    if (name.length < 2) {
      return 'Business name must contain at least 2 characters.';
    }
    if (name.length > 150) {
      return 'Business name cannot exceed 150 characters.';
    }

    return null;
  }

  String? _validateActivationCode(String? value) {
    final code = value?.trim() ?? '';

    if (code.isEmpty) return 'Please enter your activation code.';
    if (code.length > 4096) return 'Activation code is too long.';

    return null;
  }

  String? _validateActivationKey(String? value) {
    final key = value?.trim().toUpperCase().replaceAll(' ', '') ?? '';

    if (key.isEmpty) return 'Please enter your short activation key.';

    if (!RegExp(r'^[A-Z0-9]{4}(?:-[A-Z0-9]{4}){3}$').hasMatch(key)) {
      return 'Enter the key in XXXX-XXXX-XXXX-XXXX format.';
    }

    return null;
  }

  String? _resultMessage(LicenseActivationController controller) {
    if (controller.errorMessage != null) {
      return controller.errorMessage;
    }

    final result = controller.result;
    if (result == null) return null;

    return switch (result.status) {
      LicenseActivationStatus.activated =>
        'Your license has been activated successfully.',
      LicenseActivationStatus.invalidCode =>
        _mode == _ActivationMode.legacyCode
            ? 'The activation code is invalid. Please check it and try again.'
            : 'The license or activation key is invalid. Check your details and try again.',
      LicenseActivationStatus.businessNameMismatch => 'The business name does not match the name registered with this license.',
      LicenseActivationStatus.alreadyActivated =>
        'This application already has an activated license.',
      LicenseActivationStatus.notActivated => 'No active license was found.',
      LicenseActivationStatus.storedLicenseInvalid =>
        'The stored license could not be verified. Please contact support.',
    };
  }

  Widget _buildResultMessage(LicenseActivationController controller) {
    final message = _resultMessage(controller);

    if (message == null) return const SizedBox.shrink();

    final isSuccess = controller.isActivated;
    final color = isSuccess
        ? const Color(0xFF176B45)
        : Theme.of(context).colorScheme.error;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isSuccess
            ? const Color(0xFFE8F5EE)
            : Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isSuccess ? Icons.check_circle_outline : Icons.error_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: Responsive.horizontalPadding(width),
            vertical: 16,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 18),
                  _buildActivationForm(),
                  const SizedBox(height: 16),
                  _buildInformationCard(),
                  const SizedBox(height: 16),
                  const Text(
                    'CraftingMPOS  •  Secure License Activation',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF718096), fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.point_of_sale_rounded,
            size: 27,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Activate CraftingMPOS',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF172B4D),
                ),
              ),
              SizedBox(height: 3),
              Text(
                'Secure offline license activation',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActivationForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'License activation',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              SegmentedButton<_ActivationMode>(
                segments: const [
                  ButtonSegment(
                    value: _ActivationMode.shortKey,
                    icon: Icon(Icons.key_outlined, size: 17),
                    label: Text('Short key'),
                  ),
                  ButtonSegment(
                    value: _ActivationMode.legacyCode,
                    icon: Icon(Icons.history_outlined, size: 17),
                    label: Text('Legacy code'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    _changeMode(selection.first);
                  }
                },
                showSelectedIcon: false,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _businessNameController,
                textCapitalization: TextCapitalization.words,
                maxLength: 150,
                decoration: const InputDecoration(
                  labelText: 'Business name',
                  hintText: 'Registered business name',
                  prefixIcon: Icon(Icons.storefront_outlined),
                  counterText: '',
                ),
                validator: _validateBusinessName,
                onChanged: (_) => widget.controller.reset(),
              ),
              const SizedBox(height: 14),
              if (_mode == _ActivationMode.legacyCode)
                _buildLegacyFields()
              else
                _buildShortKeyFields(),
              const SizedBox(height: 14),
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => _buildResultMessage(widget.controller),
              ),
              const SizedBox(height: 14),
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  final activating = widget.controller.isActivating;

                  return SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: activating ? null : _activate,
                      icon: activating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_user_outlined),
                      label: Text(
                        activating ? 'Activating...' : 'Activate license',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegacyFields() {
    return TextFormField(
      controller: _activationCodeController,
      textCapitalization: TextCapitalization.characters,
      keyboardType: TextInputType.multiline,
      minLines: 2,
      maxLines: 3,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: 'Activation code',
        hintText: 'Paste your existing CMP1 license code',
        alignLabelWithHint: true,
        prefixIcon: const Icon(Icons.key_outlined),
        suffixIcon: IconButton(
          tooltip: 'Paste activation code',
          onPressed: _pasteActivationCode,
          icon: const Icon(Icons.content_paste_outlined),
        ),
      ),
      validator: _validateActivationCode,
      onChanged: (_) => widget.controller.reset(),
    );
  }

  Widget _buildShortKeyFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _activationKeyController,
          textCapitalization: TextCapitalization.characters,
          keyboardType: TextInputType.visiblePassword,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [
            UpperCaseTextFormatter(),
            LengthLimitingTextInputFormatter(19),
          ],
          decoration: const InputDecoration(
            labelText: 'Short activation key',
            hintText: 'XXXX-XXXX-XXXX-XXXX',
            prefixIcon: Icon(Icons.key_outlined),
          ),
          validator: _validateActivationKey,
          onChanged: (_) => widget.controller.reset(),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _isPickingFile || widget.controller.isActivating
              ? null
              : _pickLicenseFile,
          icon: _isPickingFile
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.upload_file_outlined),
          label: Text(
            _isPickingFile ? 'Opening files...' : 'Import license file',
          ),
        ),
        if (_packageFileName != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.description_outlined,
                color: Color(0xFF176B45),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _packageFileName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              IconButton(
                tooltip: 'Remove license file',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  setState(() {
                    _packageJson = null;
                    _packageFileName = null;
                  });
                  widget.controller.reset();
                },
                icon: const Icon(Icons.close, size: 19),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildInformationCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your license includes',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            const _LicenseFeature(
              icon: Icons.all_inclusive,
              title: 'Lifetime license',
              subtitle: 'One-time purchase with lifetime access.',
            ),
            const SizedBox(height: 10),
            const _LicenseFeature(
              icon: Icons.devices_outlined,
              title: 'Unlimited devices',
              subtitle: 'Use across your store devices.',
            ),
            const SizedBox(height: 10),
            const _LicenseFeature(
              icon: Icons.wifi_off_outlined,
              title: 'Offline activation',
              subtitle: 'No internet connection required.',
            ),
          ],
        ),
      ),
    );
  }
}

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}

class _LicenseFeature extends StatelessWidget {
  const _LicenseFeature({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary, size: 21),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: Color(0xFF718096), fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
