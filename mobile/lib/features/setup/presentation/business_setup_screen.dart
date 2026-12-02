import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/responsive.dart';
import '../models/business_setup_request.dart';
import '../models/business_setup_result.dart';
import '../services/business_setup_service.dart';

class BusinessSetupScreen extends StatefulWidget {
  const BusinessSetupScreen({
    required this.businessSetupService,
    required this.licensedBusinessName,
    required this.onSetupCompleted,
    super.key,
  });

  final BusinessSetupService businessSetupService;
  final String licensedBusinessName;
  final ValueChanged<BusinessSetupResult> onSetupCompleted;

  @override
  State<BusinessSetupScreen> createState() => _BusinessSetupScreenState();
}

class _BusinessSetupScreenState extends State<BusinessSetupScreen> {
  final _formKey = GlobalKey<FormState>();

  final _branchNameController = TextEditingController();
  final _branchCodeController = TextEditingController();
  final _branchAddressController = TextEditingController();
  final _ownerUsernameController = TextEditingController();
  final _ownerDisplayNameController = TextEditingController();
  final _ownerEmailController = TextEditingController();
  final _ownerPhoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  static const _currencies = <String, String>{
    'PKR': 'Pakistani Rupee',
    'USD': 'US Dollar',
    'GBP': 'British Pound',
    'EUR': 'Euro',
    'AED': 'UAE Dirham',
    'SAR': 'Saudi Riyal',
    'INR': 'Indian Rupee',
    'CAD': 'Canadian Dollar',
    'AUD': 'Australian Dollar',
    'BDT': 'Bangladeshi Taka',
    'CNY': 'Chinese Yuan',
    'JPY': 'Japanese Yen',
    'MYR': 'Malaysian Ringgit',
    'QAR': 'Qatari Riyal',
    'KWD': 'Kuwaiti Dinar',
    'OMR': 'Omani Rial',
  };

  int _currentStep = 0;
  String _currencyCode = 'PKR';
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;
  String? _errorMessage;

  @override
  void dispose() {
    _branchNameController.dispose();
    _branchCodeController.dispose();
    _branchAddressController.dispose();
    _ownerUsernameController.dispose();
    _ownerDisplayNameController.dispose();
    _ownerEmailController.dispose();
    _ownerPhoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _requiredText(
    String? value, {
    required String label,
    required int minimum,
    required int maximum,
  }) {
    final text = value?.trim() ?? '';

    if (text.length < minimum || text.length > maximum) {
      return '$label must contain $minimum to $maximum characters.';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) {
      return null;
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please create an owner password.';
    }

    if (value.length > 1024) {
      return 'Password cannot exceed 1024 characters.';
    }

    return null;
  }

  String? _validatePasswordConfirmation(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password.';
    }

    if (value != _passwordController.text) {
      return 'Passwords do not match.';
    }

    return null;
  }

  void _nextStep() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _errorMessage = null;
      _currentStep++;
    });
  }

  void _previousStep() {
    FocusScope.of(context).unfocus();

    setState(() {
      _errorMessage = null;
      _currentStep--;
    });
  }

  Future<void> _completeSetup() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final request = BusinessSetupRequest(
        businessName: widget.licensedBusinessName,
        currencyCode: _currencyCode,
        branchName: _branchNameController.text,
        branchCode: _branchCodeController.text,
        branchAddress: _branchAddressController.text,
        ownerUsername: _ownerUsernameController.text,
        ownerDisplayName: _ownerDisplayNameController.text,
        ownerEmail: _ownerEmailController.text,
        ownerPhone: _ownerPhoneController.text,
        ownerPassword: _passwordController.text,
      );

      final result = await widget.businessSetupService.setupBusiness(request);

      if (!mounted) {
        return;
      }

      widget.onSetupCompleted(result);
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorMessage = _getErrorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  String _getErrorMessage(Object error) {
    if (error is ArgumentError) {
      return error.message?.toString() ??
          'Please check the entered information.';
    }

    if (error is StateError) {
      return error.message;
    }

    return 'Business setup failed. Please try again.';
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    String? Function(String?)? validator,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization capitalization = TextCapitalization.none,
    int? maxLength,
    bool obscureText = false,
    Widget? suffixIcon,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      obscureText: obscureText,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: suffixIcon,
        counterText: '',
      ),
    );
  }

  Widget _buildBusinessStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeading(
          title: 'Business information',
          subtitle: 'Confirm your licensed business and select its operating currency.',
        ),
        const SizedBox(height: 24),
        TextFormField(
          initialValue: widget.licensedBusinessName,
          readOnly: true,
          decoration: const InputDecoration(
            labelText: 'Licensed business name',
            prefixIcon: Icon(Icons.storefront_outlined),
            helperText: 'This name is linked to your license.',
          ),
        ),
        const SizedBox(height: 20),
        DropdownButtonFormField<String>(
          initialValue: _currencyCode,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Business currency',
            prefixIcon: Icon(Icons.currency_exchange),
          ),
          items: _currencies.entries.map((entry) {
            return DropdownMenuItem(
              value: entry.key,
              child: Text('${entry.key} — ${entry.value}'),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() {
                _currencyCode = value;
              });
            }
          },
        ),
      ],
    );
  }

  Widget _buildBranchStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeading(
          title: 'First branch',
          subtitle: 'Every business needs an initial branch. You can add more branches later.',
        ),
        const SizedBox(height: 24),
        _buildTextField(
          controller: _branchNameController,
          label: 'Branch name',
          hint: 'e.g. Main Branch',
          icon: Icons.store_outlined,
          capitalization: TextCapitalization.words,
          maxLength: 100,
          validator: (value) => _requiredText(
            value,
            label: 'Branch name',
            minimum: 2,
            maximum: 100,
          ),
        ),
        const SizedBox(height: 18),
        _buildTextField(
          controller: _branchCodeController,
          label: 'Branch code',
          hint: 'e.g. MAIN-01',
          icon: Icons.tag,
          capitalization: TextCapitalization.characters,
          maxLength: 30,
          validator: (value) => _requiredText(
            value,
            label: 'Branch code',
            minimum: 1,
            maximum: 30,
          ),
        ),
        const SizedBox(height: 18),
        _buildTextField(
          controller: _branchAddressController,
          label: 'Branch address (optional)',
          hint: 'Enter your store address',
          icon: Icons.location_on_outlined,
          capitalization: TextCapitalization.sentences,
          maxLength: 500,
        ),
      ],
    );
  }

  Widget _buildOwnerStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeading(
          title: 'Owner account',
          subtitle: 'Create the account that will manage your business and its users.',
        ),
        const SizedBox(height: 24),
        _buildTextField(
          controller: _ownerDisplayNameController,
          label: 'Owner full name',
          hint: 'Enter your full name',
          icon: Icons.person_outline,
          capitalization: TextCapitalization.words,
          maxLength: 100,
          validator: (value) => _requiredText(
            value,
            label: 'Owner name',
            minimum: 2,
            maximum: 100,
          ),
        ),
        const SizedBox(height: 18),
        _buildTextField(
          controller: _ownerUsernameController,
          label: 'Username',
          hint: 'Choose a login username',
          icon: Icons.account_circle_outlined,
          maxLength: 50,
          validator: (value) =>
              _requiredText(value, label: 'Username', minimum: 3, maximum: 50),
        ),
        const SizedBox(height: 18),
        _buildTextField(
          controller: _ownerEmailController,
          label: 'Email (optional)',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
          maxLength: 254,
          validator: _validateEmail,
        ),
        const SizedBox(height: 18),
        _buildTextField(
          controller: _ownerPhoneController,
          label: 'Phone (optional)',
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
          maxLength: 30,
        ),
        const SizedBox(height: 18),
        _buildTextField(
          controller: _passwordController,
          label: 'Password',
          hint: 'Create a secure password',
          icon: Icons.lock_outline,
          obscureText: _obscurePassword,
          maxLength: 1024,
          validator: _validatePassword,
          suffixIcon: IconButton(
            tooltip: _obscurePassword ? 'Show password' : 'Hide password',
            onPressed: () {
              setState(() {
                _obscurePassword = !_obscurePassword;
              });
            },
            icon: Icon(
              _obscurePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
        const SizedBox(height: 18),
        _buildTextField(
          controller: _confirmPasswordController,
          label: 'Confirm password',
          icon: Icons.lock_reset_outlined,
          obscureText: _obscureConfirmation,
          maxLength: 1024,
          validator: _validatePasswordConfirmation,
          suffixIcon: IconButton(
            tooltip: _obscureConfirmation ? 'Show password' : 'Hide password',
            onPressed: () {
              setState(() {
                _obscureConfirmation = !_obscureConfirmation;
              });
            },
            icon: Icon(
              _obscureConfirmation
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCurrentStep() {
    return switch (_currentStep) {
      0 => _buildBusinessStep(),
      1 => _buildBranchStep(),
      _ => _buildOwnerStep(),
    };
  }

  Widget _buildProgress() {
    const labels = ['Business', 'Branch', 'Owner'];

    return Row(
      children: List.generate(3, (index) {
        final isComplete = index < _currentStep;
        final isCurrent = index == _currentStep;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index == 2 ? 0 : 10),
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 5,
                  decoration: BoxDecoration(
                    color: index <= _currentStep
                        ? Theme.of(context).colorScheme.primary
                        : const Color(0xFFE0E6ED),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  labels[index],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isCurrent || isComplete
                        ? FontWeight.w700
                        : FontWeight.w400,
                    color: isCurrent
                        ? Theme.of(context).colorScheme.primary
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildActions() {
    return Row(
      children: [
        if (_currentStep > 0)
          Expanded(
            child: OutlinedButton(
              onPressed: _isSubmitting ? null : _previousStep,
              child: const Text('Back'),
            ),
          ),
        if (_currentStep > 0) const SizedBox(width: 12),
        Expanded(
          child: FilledButton(
            onPressed: _isSubmitting
                ? null
                : _currentStep == 2
                ? _completeSetup
                : _nextStep,
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_currentStep == 2 ? 'Complete setup' : 'Continue'),
          ),
        ),
      ],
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
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.storefront_rounded,
                          size: 48,
                          color: Color(0xFF164E75),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Set up your business',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Let’s configure your store so you can start managing your business.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildProgress(),
                                  const SizedBox(height: 28),
                                  _buildCurrentStep(),
                                  if (_errorMessage != null) ...[
                                    const SizedBox(height: 20),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .errorContainer,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        _errorMessage!,
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onErrorContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 28),
                                  _buildActions(),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'CraftingMPOS • Initial business configuration',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF718096),
                            fontSize: 12,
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
}

class _StepHeading extends StatelessWidget {
  const _StepHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: const Color(0xFF64748B), height: 1.5),
        ),
      ],
    );
  }
}
