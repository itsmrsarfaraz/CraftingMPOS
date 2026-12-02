import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/responsive.dart';
import '../controllers/license_activation_controller.dart';
import '../models/license_activation_result.dart';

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

  @override
  void dispose() {
    _businessNameController.dispose();
    _activationCodeController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    await widget.controller.activate(
      businessName: _businessNameController.text.trim(),
      activationCode: _activationCodeController.text.trim(),
    );
  }

  Future<void> _pasteActivationCode() async {
    final clipboardData = await Clipboard.getData(Clipboard.kTextPlain);
    final text = clipboardData?.text;

    if (!mounted || text == null || text.trim().isEmpty) {
      return;
    }

    final pastedCode = text.trim();

    _activationCodeController.value = TextEditingValue(
      text: pastedCode,
      selection: TextSelection.collapsed(offset: pastedCode.length),
    );

    widget.controller.reset();
  }

  String? _validateBusinessName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) {
      return 'Please enter your business name.';
    }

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

    if (code.isEmpty) {
      return 'Please enter your activation code.';
    }

    if (code.length > 4096) {
      return 'Activation code is too long.';
    }

    return null;
  }

  String? _getResultMessage(LicenseActivationResult? result) {
    if (result == null) {
      return null;
    }

    return switch (result.status) {
      LicenseActivationStatus.activated =>
        'Your license has been activated successfully.',
      LicenseActivationStatus.invalidCode =>
        'The activation code is invalid. Please check it and try again.',
      LicenseActivationStatus.businessNameMismatch => 'The business name does not match the name registered with this license.',
      LicenseActivationStatus.alreadyActivated =>
        'This application already has an activated license.',
      LicenseActivationStatus.notActivated => 'No active license was found.',
      LicenseActivationStatus.storedLicenseInvalid =>
        'The stored license could not be verified. Please contact support.',
    };
  }

  Widget _buildResultMessage(LicenseActivationController controller) {
    final message =
        controller.errorMessage ?? _getResultMessage(controller.result);

    if (message == null) {
      return const SizedBox.shrink();
    }

    final isSuccess = controller.isActivated;

    final foregroundColor = isSuccess
        ? const Color(0xFF176B45)
        : Theme.of(context).colorScheme.error;

    final backgroundColor = isSuccess
        ? const Color(0xFFE8F5EE)
        : Theme.of(context).colorScheme.errorContainer;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isSuccess ? Icons.check_circle_outline : Icons.error_outline,
            color: foregroundColor,
            size: 21,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInformationCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your license includes',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            const _LicenseFeature(
              icon: Icons.all_inclusive,
              title: 'Lifetime license',
              subtitle: 'One-time purchase with lifetime access.',
            ),
            const SizedBox(height: 14),
            const _LicenseFeature(
              icon: Icons.devices_outlined,
              title: 'Unlimited devices',
              subtitle: 'Use across your store devices.',
            ),
            const SizedBox(height: 14),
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

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = Responsive.horizontalPadding(width);

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 32,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 64,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(),
                        const SizedBox(height: 28),
                        _buildActivationForm(),
                        const SizedBox(height: 18),
                        _buildInformationCard(),
                        const SizedBox(height: 20),
                        const Center(
                          child: Text(
                            'CraftingMPOS  •  Secure License Activation',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF718096),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final theme = Theme.of(context);

    return Column(
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(
            Icons.point_of_sale_rounded,
            size: 34,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Activate CraftingMPOS',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: const Color(0xFF172B4D),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Enter your business name and activation code to get started.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: const Color(0xFF64748B),
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildActivationForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'License activation',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                'Your license is linked to your registered business name.',
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              TextFormField(
                controller: _businessNameController,
                textCapitalization: TextCapitalization.words,
                keyboardType: TextInputType.text,
                maxLength: 150,
                decoration: const InputDecoration(
                  labelText: 'Business name',
                  hintText: 'Enter your registered business name',
                  prefixIcon: Icon(Icons.storefront_outlined),
                  counterText: '',
                ),
                validator: _validateBusinessName,
                onChanged: (_) => widget.controller.reset(),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _activationCodeController,
                textCapitalization: TextCapitalization.characters,
                keyboardType: TextInputType.multiline,
                minLines: 2,
                maxLines: 4,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Activation code',
                  hintText: 'Paste your license activation code',
                  alignLabelWithHint: true,
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(bottom: 32),
                    child: Icon(Icons.key_outlined),
                  ),
                  suffixIcon: IconButton(
                    tooltip: 'Paste activation code',
                    onPressed: _pasteActivationCode,
                    icon: const Icon(Icons.content_paste_outlined),
                  ),
                ),
                validator: _validateActivationCode,
                onChanged: (_) => widget.controller.reset(),
              ),
              const SizedBox(height: 18),
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  return _buildResultMessage(widget.controller);
                },
              ),
              const SizedBox(height: 18),
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  final isActivating = widget.controller.isActivating;

                  return SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: isActivating ? null : _activate,
                      icon: isActivating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_user_outlined),
                      label: Text(
                        isActivating ? 'Activating...' : 'Activate license',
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
        Icon(icon, color: Theme.of(context).colorScheme.primary, size: 22),
        const SizedBox(width: 12),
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
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF718096),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
