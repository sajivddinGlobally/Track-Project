import 'dart:developer';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:track_loved/LoginScreen/CorporateConsentDialog.dart';
import 'package:track_loved/LoginScreen/DpdpaPolicyDialog.dart';
import 'package:track_loved/LoginScreen/LoginScreen.dart';
import 'package:track_loved/LoginScreen/OtpVerifyScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Utils/ChildAgeHelper.dart';
import 'package:track_loved/core/Utils/SecureHiveHelper.dart';
import 'package:track_loved/core/Utils/showMessage.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  final String? initialAccountType;
  const SignUpScreen({super.key, this.initialAccountType});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  final _nameConatroller = TextEditingController();
  final _phoneConatroller = TextEditingController();

  final _parentPhoneController = TextEditingController();
  final _dobController = TextEditingController();

  bool isLoading = false;
  bool isPasswordVisible = false;
  String? _selectedAccountType; // "user" or "company"
  bool _agreedToTerms = false;
  DpdpaConsentResult? _dpdpaConsent;
  CorporateConsentResult? _corporateConsent;

  // Age gate: true = 18+, false = under 18, null = not selected yet.
  // Sent to the API as `areYou18Plus`.
  bool? _isAdult;
  bool _submitAttempted = false;

  /// Age gate applies only to "user" accounts, never to "company".
  bool get _isUserAccount => _selectedAccountType == 'user';

  /// User account + "Under 18" selected -> registered with role "child".
  bool get _isChild => _isUserAccount && _isAdult == false;

  @override
  void initState() {
    super.initState();
    if (widget.initialAccountType == 'child') {
      _selectedAccountType = 'user';
      _isAdult = false;
    } else if (widget.initialAccountType != null) {
      _selectedAccountType = widget.initialAccountType;
    }
  }

  void _handleParentAccountRequired(String? serverMessage) {
    final msg = (serverMessage != null && serverMessage.trim().isNotEmpty)
        ? serverMessage.trim()
        : 'Parent account not found. Please ask your parent to register on the app first.';
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF002E29),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
          side: const BorderSide(color: Color(0xFFE6C567), width: 1.2),
        ),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8.w),
              decoration: BoxDecoration(
                color: const Color(0xFFE6C567).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.family_restroom_rounded,
                color: const Color(0xFFE6C567),
                size: 22.sp,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Text(
                'Parent Account Required',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          msg,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.88),
            fontSize: 13.5.sp,
            height: 1.4,
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE6C567),
              foregroundColor: const Color(0xFF002E29),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8.r),
              ),
            ),
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(
              'OK',
              style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _onAgeSelected(bool isAdult) {
    setState(() {
      _isAdult = isAdult;
    });
  }

  void _onAccountTypeChanged(String? value) {
    final switchingType = _selectedAccountType != value;
    setState(() {
      _selectedAccountType = value;
      if (value != 'user') {
        // Company: no 18+ / Under 18 selection and no documents.
        _isAdult = null;
      }
      if (switchingType) {
        _agreedToTerms = false;
        _dpdpaConsent = null;
        _corporateConsent = null;
      }
    });
  }

  Future<void> _selectDob(BuildContext context) async {
    // Child under 18 must be at least 14 years old (ages 14–17).
    final DateTime maxDob = ChildAgeHelper.maxDobFor14Plus();
    final DateTime earliestDate = ChildAgeHelper.earliestDobForUnder18();
    final DateTime? existingDob = ChildAgeHelper.parseDob(_dobController.text);
    final DateTime initialDate =
        (existingDob != null &&
            !existingDob.isBefore(earliestDate) &&
            !existingDob.isAfter(maxDob))
        ? existingDob
        : maxDob;

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: earliestDate,
      lastDate: maxDob,
      helpText: "SELECT CHILD'S DOB (AGE 14–17)",
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF00E676),
              onPrimary: Colors.black,
              surface: Color(0xFF002E29),
              onSurface: Colors.white,
            ),
            dialogTheme: const DialogThemeData(
              backgroundColor: Color(0xFF002E29),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final formatted = DateFormat('yyyy-MM-dd').format(picked);
      setState(() {
        _dobController.text = formatted;
      });
    }
  }

  Future<void> _showDpdpaPolicyDialog() async {
    if (_selectedAccountType == 'company') {
      final corpResult = await showDialog<CorporateConsentResult>(
        context: context,
        barrierDismissible: true,
        builder: (context) => CorporateConsentDialog(
          initialTermsAndPrivacyAccepted:
              _corporateConsent?.termsAndPrivacyAccepted ?? false,
          initialIntermediarySoleLiabilityAcknowledged:
              _corporateConsent?.intermediarySoleLiabilityAcknowledged ?? false,
          initialDpdpaPurposeAndErasureAccepted:
              _corporateConsent?.dpdpaPurposeAndErasureAccepted ?? false,
          initialZeroFeeAndLocationBlindnessWarranted:
              _corporateConsent?.zeroFeeAndLocationBlindnessWarranted ?? false,
        ),
      );

      if (corpResult != null && corpResult.agreed) {
        setState(() {
          _corporateConsent = corpResult;
          _agreedToTerms = true;
        });
        try {
          final box = Hive.isBoxOpen('userdata')
              ? Hive.box('userdata')
              : await SecureHiveHelper.openUserDataBox();
          await box.put('company_registration_terms_accepted', true);
        } catch (_) {}
      }
      return;
    }

    final result = await showDialog<DpdpaConsentResult>(
      context: context,
      barrierDismissible: true,
      builder: (context) => DpdpaPolicyDialog(
        isChild: _isChild,
        initialLanguageCode: _dpdpaConsent?.languageCode ?? 'en',
        initialLocationConsent:
            _dpdpaConsent?.consentLocationAndProfile ?? _agreedToTerms,
        initialMarketplaceConsent: _dpdpaConsent?.consentMarketplace ?? false,
        initialContactsConsent: _dpdpaConsent?.consentContacts ?? false,
        initialParentalConsent: _isChild
            ? (_dpdpaConsent?.parentalDeclaration ?? true)
            : (_dpdpaConsent?.parentalDeclaration ?? false),
      ),
    );

    if (result != null && result.agreed) {
      setState(() {
        _dpdpaConsent = result;
        _agreedToTerms = result.consentLocationAndProfile;
      });
      try {
        final box = Hive.isBoxOpen('userdata')
            ? Hive.box('userdata')
            : await SecureHiveHelper.openUserDataBox();
        await box.put('consent_contacts_sharing', result.consentContacts);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _nameConatroller.dispose();
    _emailController.dispose();
    _phoneConatroller.dispose();
    _parentPhoneController.dispose();
    _dobController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF0F3D38),
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            color: Colors.white,
            size: 20.sp,
          ),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              Navigator.pushReplacement(
                context,
                CupertinoPageRoute(builder: (context) => const LoginScreen()),
              );
            }
          },
        ),
        title: Text(
          'Create Account',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F3D38), Color(0xFF072420), Color(0xFF031210)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 20.h),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 420.w),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.all(18.r),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.person_add_alt_1,
                          size: 54.sp,
                          color: const Color(0xFFD4AF37),
                        ),
                      ),
                      SizedBox(height: 18.h),
                      Text(
                        'Join TrackLovedOnes',
                        style: TextStyle(
                          fontSize: 28.sp,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        'Create an account to get started',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16.sp,
                          color: Colors.white70,
                        ),
                      ),
                      SizedBox(height: 24.h),

                      // Account Type Selector (User / Company)
                      DropdownButtonFormField<String>(
                        value: _selectedAccountType,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF0F3D38),
                        decoration: InputDecoration(
                          labelText: 'Account Type',
                          hintText: 'Select Account Type',
                          labelStyle: TextStyle(
                            color: Colors.white60,
                            fontSize: 15.5.sp,
                          ),
                          hintStyle: TextStyle(
                            fontSize: 15.sp,
                            color: Colors.white38,
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.05),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14.w,
                            vertical: 16.h,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.15),
                              width: 1.2,
                            ),
                          ),

                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                            borderSide: BorderSide(
                              color: _isChild
                                  ? const Color(0xFF00E676)
                                  : const Color(0xFFD4AF37),
                              width: 1.2,
                            ),
                          ),
                        ),

                        icon: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: const Color(0xFFD4AF37),
                          size: 24.sp,
                        ),

                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w500,
                        ),

                        hint: Text(
                          'Select Account Type',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'user',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.person,
                                  color: const Color(0xFFD4AF37),
                                  size: 18.sp,
                                ),
                                SizedBox(width: 10.w),
                                const Text('User'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'company',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.business,
                                  color: const Color(0xFFD4AF37),
                                  size: 18.sp,
                                ),
                                SizedBox(width: 10.w),
                                const Text('Company'),
                              ],
                            ),
                          ),
                        ],

                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please select account type';
                          }
                          return null;
                        },
                        onChanged: _onAccountTypeChanged,
                      ),
                      SizedBox(height: 18.h),

                      // User only: 18+ / Under 18 age gate (sent as areYou18Plus)
                      if (_isUserAccount) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Are you 18 years or older?',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.5.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        SizedBox(height: 10.h),
                        Row(
                          children: [
                            _buildAgeOption(
                              isAdultOption: true,
                              title: 'Yes, 18+',
                              subtitle: 'I am 18 or older',
                              icon: Icons.verified_user_outlined,
                            ),
                            SizedBox(width: 12.w),
                            _buildAgeOption(
                              isAdultOption: false,
                              title: 'Under 18',
                              subtitle: 'Age 14–17 • Parental consent',
                              icon: Icons.child_care,
                            ),
                          ],
                        ),
                        if (_submitAttempted && _isAdult == null)
                          Padding(
                            padding: EdgeInsets.only(top: 6.h, left: 4.w),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Please select your age group',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 13.sp,
                                ),
                              ),
                            ),
                          ),
                        SizedBox(height: 18.h),
                      ],

                      customTextField(
                        controller: _nameConatroller,
                        labelText: _isChild
                            ? "Child's Full Name"
                            : 'Enter Your Name',
                        hintText: _isChild
                            ? "Enter child's full name"
                            : 'Enter your name',
                        prefixIcon: Icons.person,
                        keyboardType: TextInputType.name,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return _isChild
                                ? "Please enter child's name"
                                : 'Please enter your name';
                          }
                          return null;
                        },
                      ),
                      SizedBox(height: 18.h),

                      customTextField(
                        controller: _emailController,
                        labelText: 'Email Address',
                        hintText: 'Enter email address',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter email address';
                          }
                          if (!RegExp(
                            r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                          ).hasMatch(value.trim())) {
                            return 'Please enter a valid email address';
                          }
                          return null;
                        },
                      ),
                      SizedBox(height: 18.h),

                      customTextField(
                        controller: _phoneConatroller,
                        labelText: _isChild
                            ? "Child's Phone Number (SIM Device)"
                            : 'Phone Number',
                        hintText: _isChild
                            ? "Enter child's mobile number"
                            : 'Enter phone number',
                        prefixIcon: Icons.call,
                        keyboardType: TextInputType.phone,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return _isChild
                                ? "Please enter child's phone number"
                                : 'Please enter phone number';
                          }
                          return null;
                        },
                      ),

                      // If Child: show DOB, Parent/Guardian Phone input and parental consent note
                      if (_isChild) ...[
                        SizedBox(height: 18.h),
                        customTextField(
                          controller: _dobController,
                          labelText: "Child's Date of Birth (YYYY-MM-DD)",
                          hintText: "Select Date of Birth",
                          prefixIcon: Icons.cake_outlined,
                          readOnly: true,
                          onTap: () => _selectDob(context),
                          validator: (value) {
                            if (_isChild) {
                              return ChildAgeHelper.validateChildDob(value);
                            }
                            return null;
                          },
                        ),
                        SizedBox(height: 18.h),
                        customTextField(
                          controller: _parentPhoneController,
                          labelText: 'Parent / Guardian Phone Number',
                          hintText: "Enter parent's 10-digit phone number",
                          prefixIcon: Icons.family_restroom,
                          keyboardType: TextInputType.phone,
                          validator: (value) {
                            if (_isChild) {
                              if (value == null || value.trim().isEmpty) {
                                return "Please enter parent/guardian phone number";
                              }
                              if (value.trim().length < 10) {
                                return "Please enter a valid 10-digit phone number";
                              }
                              if (value.trim() ==
                                  _phoneConatroller.text.trim()) {
                                return "Parent phone must be different from child's phone";
                              }
                            }
                            return null;
                          },
                        ),
                      ],
                      SizedBox(height: 18.h),
                      customTextField(
                        controller: _passwordController,
                        focusNode: _passwordFocusNode,
                        labelText: 'Password',
                        hintText: 'e.g. Track@123',
                        prefixIcon: Icons.lock_outline,
                        obscureText: !isPasswordVisible,
                        showVisibilityIcon: true,
                        onVisibilityTap: () {
                          setState(() {
                            isPasswordVisible = !isPasswordVisible;
                          });
                        },
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter password';
                          }

                          if (value.length < 8) {
                            return 'Password must be at least 8 characters';
                          }

                          if (!RegExp(r'[A-Z]').hasMatch(value)) {
                            return 'Password must contain at least 1 capital letter (A-Z)';
                          }

                          if (!RegExp(r'[a-z]').hasMatch(value)) {
                            return 'Password must contain at least 1 small letter (a-z)';
                          }

                          if (!RegExp(r'[0-9]').hasMatch(value)) {
                            return 'Password must contain at least 1 number (0-9)';
                          }

                          if (!RegExp(
                            r'[!@#$%^&*(),.?":{}|<>_\-+=/\\[\];~`]',
                          ).hasMatch(value)) {
                            return 'Password must contain at least 1 special character (!@#\$...)';
                          }
                          return null;
                        },
                      ),

                      ListenableBuilder(
                        listenable: Listenable.merge([
                          _passwordFocusNode,
                          _passwordController,
                        ]),
                        builder: (context, _) {
                          final isFocused = _passwordFocusNode.hasFocus;
                          final hasText = _passwordController.text.isNotEmpty;
                          if (!isFocused && !hasText) {
                            return const SizedBox.shrink();
                          }
                          return _buildPasswordRulesHelper();
                        },
                      ),

                      SizedBox(height: 16.h),

                      // Terms & Conditions (DPDPA) Consent Row
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 6.h,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(14.r),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              height: 24.h,
                              width: 24.w,
                              child: Checkbox(
                                value: _agreedToTerms,
                                activeColor: const Color(0xFF00E676),
                                checkColor: Colors.black,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  width: 1.5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4.r),
                                ),
                                onChanged: (val) {
                                  if (val == true) {
                                    _showDpdpaPolicyDialog();
                                  } else {
                                    setState(() {
                                      _agreedToTerms = false;
                                      _corporateConsent = null;
                                    });
                                  }
                                },
                              ),
                            ),
                            SizedBox(width: 8.w),
                            Expanded(
                              child: GestureDetector(
                                onTap: _showDpdpaPolicyDialog,
                                child: RichText(
                                  text: TextSpan(
                                    text: 'I agree to ',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.sp,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: _selectedAccountType == 'company'
                                            ? 'Corporate Terms of Use'
                                            : 'Terms & Conditions',
                                        style: TextStyle(
                                          color: const Color(0xFFD4AF37),
                                          fontWeight: FontWeight.bold,
                                          decoration: TextDecoration.underline,
                                          fontSize: 12.sp,
                                        ),
                                      ),
                                      const TextSpan(text: ' & '),
                                      TextSpan(
                                        text: _selectedAccountType == 'company'
                                            ? 'Corporate Privacy Policy'
                                            : 'Privacy Policy (DPDPA)',
                                        style: TextStyle(
                                          color: const Color(0xFFD4AF37),
                                          fontWeight: FontWeight.bold,
                                          decoration: TextDecoration.underline,
                                          fontSize: 12.sp,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.open_in_new_rounded,
                                size: 18.sp,
                                color: const Color(0xFFD4AF37),
                              ),
                              tooltip: _selectedAccountType == 'company'
                                  ? 'Read Corporate Terms & Privacy Policy'
                                  : 'Read & Change Language',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: _showDpdpaPolicyDialog,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 18.h),

                      // Sign Up Button matching LoginScreen style
                      Container(
                        width: double.infinity,
                        height: 54.h,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFE6C567), Color(0xFFC5A038)],
                          ),
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                          ),
                          onPressed: isLoading
                              ? null
                              : () async {
                                  setState(() {
                                    _submitAttempted = true;
                                  });
                                  final isFormValid = _formKey.currentState!
                                      .validate();
                                  if (!isFormValid) {
                                    return;
                                  }
                                  if (_isUserAccount && _isAdult == null) {
                                    showErrorSnackBar(
                                      'Please select whether you are 18+ or under 18',
                                    );
                                    return;
                                  }
                                  if (_isChild) {
                                    final dobError =
                                        ChildAgeHelper.validateChildDob(
                                          _dobController.text,
                                        );
                                    if (dobError != null) {
                                      showErrorSnackBar(dobError);
                                      return;
                                    }
                                  }
                                  if (!_agreedToTerms) {
                                    showErrorSnackBar(
                                      'Please accept the Terms & Conditions and Privacy Policy to proceed',
                                    );
                                    _showDpdpaPolicyDialog();
                                    return;
                                  }
                                  try {
                                    setState(() {
                                      isLoading = true;
                                    });
                                    final selectedRole =
                                        _selectedAccountType == 'company'
                                        ? 'company'
                                        : _isChild
                                        ? 'child'
                                        : 'user';
                                    final service = ref.read(
                                      authServiceProvider,
                                    );
                                    final response = await service.registerData(
                                      email: _emailController.text.trim(),
                                      password: _passwordController.text.trim(),
                                      name: _nameConatroller.text.trim(),
                                      phone: _phoneConatroller.text.trim(),
                                      role: selectedRole,
                                      // Not sent for company accounts
                                      areYou18Plus: _isUserAccount
                                          ? _isAdult
                                          : null,
                                      parentPhone: _isChild
                                          ? _parentPhoneController.text.trim()
                                          : null,
                                      dob: _isChild
                                          ? _dobController.text.trim()
                                          : null,
                                    );
                                    if (response.parentAccountRequired ==
                                        true) {
                                      _handleParentAccountRequired(
                                        response.message,
                                      );
                                    } else if (response.success == true) {
                                      showSuccessSnackBar(
                                        response.message ??
                                            ("OTP sent successfully"),
                                      );
                                      if (context.mounted) {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                OtpVerifyScreen(
                                                  email: _emailController.text
                                                      .trim(),
                                                  phone: _phoneConatroller.text
                                                      .trim(),
                                                  parentPhone: _isChild
                                                      ? _parentPhoneController
                                                            .text
                                                            .trim()
                                                      : null,
                                                  isChild: _isChild,
                                                  role: selectedRole,
                                                ),
                                          ),
                                        );
                                      }
                                    }
                                  } on DioException catch (e) {
                                    log(e.toString());
                                    final resData = e.response?.data;
                                    if (resData is Map &&
                                        resData['parentAccountRequired'] ==
                                            true) {
                                      _handleParentAccountRequired(
                                        resData['message']?.toString(),
                                      );
                                    }
                                  } catch (e) {
                                    log(e.toString());
                                  } finally {
                                    if (mounted) {
                                      setState(() {
                                        isLoading = false;
                                      });
                                    }
                                  }
                                },
                          child: isLoading
                              ? Center(
                                  child: SizedBox(
                                    width: 24.w,
                                    height: 24.h,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5.w,
                                    ),
                                  ),
                                )
                              : Text(
                                  'SEND VERIFICATION CODE',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    fontSize: 16.5.sp,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                        ),
                      ),
                      SizedBox(height: 20.h),

                      // Already have an account row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            "Already have an account? ",
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 15.5.sp,
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              if (Navigator.canPop(context)) {
                                Navigator.pop(context);
                              } else {
                                Navigator.pushReplacement(
                                  context,
                                  CupertinoPageRoute(
                                    builder: (context) => const LoginScreen(),
                                  ),
                                );
                              }
                            },
                            child: Text(
                              'Sign In',
                              style: TextStyle(
                                color: const Color(0xFFD4AF37),
                                fontSize: 15.5.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12.h),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAgeOption({
    required bool isAdultOption,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = _isAdult == isAdultOption;
    final accent = isAdultOption
        ? const Color(0xFFD4AF37)
        : const Color(0xFF00E676);
    final showError = _submitAttempted && _isAdult == null;

    return Expanded(
      child: GestureDetector(
        onTap: () => _onAgeSelected(isAdultOption),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 14.h),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(
              color: selected
                  ? accent
                  : showError
                  ? Colors.redAccent
                  : Colors.white24,
              width: selected ? 1.6 : 1.2,
            ),
          ),
          child: Column(
            children: [
              Icon(
                selected ? Icons.check_circle_rounded : icon,
                color: selected ? accent : Colors.white60,
                size: 28.sp,
              ),
              SizedBox(height: 6.h),
              Text(
                title,
                style: TextStyle(
                  color: selected ? accent : Colors.white,
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 2.h),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 11.5.sp),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget customTextField({
    required TextEditingController controller,
    required String hintText,
    String? labelText,
    IconData? prefixIcon,
    TextInputType? keyboardType,
    bool obscureText = false,
    VoidCallback? onVisibilityTap,
    bool showVisibilityIcon = false,
    String? Function(String?)? validator,
    bool readOnly = false,
    VoidCallback? onTap,
    FocusNode? focusNode,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      readOnly: readOnly,
      onTap: onTap,
      obscureText: obscureText,
      keyboardType: keyboardType,
      validator: validator,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      style: TextStyle(
        fontSize: 18.sp,
        fontWeight: FontWeight.w500,
        color: Colors.white,
      ),
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        labelStyle: TextStyle(color: Colors.white60, fontSize: 15.5.sp),
        hintStyle: TextStyle(fontSize: 15.sp, color: Colors.white38),
        prefixIcon: prefixIcon != null
            ? Icon(prefixIcon, color: Colors.white60, size: 24.sp)
            : null,
        suffixIcon: showVisibilityIcon
            ? IconButton(
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(minWidth: 44.w, minHeight: 46.h),
                onPressed: onVisibilityTap,
                icon: Icon(
                  obscureText
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 22.sp,
                  color: Colors.white,
                ),
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 18.h),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: const BorderSide(color: Colors.white24),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: const BorderSide(color: Colors.white24),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: const BorderSide(color: Color(0xFFC5A038)),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: const BorderSide(color: Colors.redAccent),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: BorderSide(color: Colors.redAccent, width: 1.5.w),
        ),
        errorStyle: TextStyle(fontSize: 13.sp),
      ),
    );
  }

  Widget _buildPasswordRulesHelper() {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _passwordController,
      builder: (context, value, child) {
        final text = value.text;
        final hasLength = text.length >= 8;
        final hasUpper = RegExp(r'[A-Z]').hasMatch(text);
        final hasLower = RegExp(r'[a-z]').hasMatch(text);
        final hasDigit = RegExp(r'[0-9]').hasMatch(text);
        final hasSpecial = RegExp(
          r'[!@#$%^&*(),.?":{}|<>_\-+=/\\[\];~`]',
        ).hasMatch(text);
        final allMet =
            hasLength && hasUpper && hasLower && hasDigit && hasSpecial;

        const greenColor = Color(0xFF00E676);
        const goldColor = Color(0xFFC5A038);

        return Container(
          margin: EdgeInsets.only(top: 10.h),
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
          decoration: BoxDecoration(
            color: allMet
                ? greenColor.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(
              color: allMet
                  ? greenColor.withValues(alpha: 0.4)
                  : Colors.white.withValues(alpha: 0.12),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    allMet
                        ? Icons.verified_user_rounded
                        : Icons.info_outline_rounded,
                    color: allMet ? greenColor : goldColor,
                    size: 16.sp,
                  ),
                  SizedBox(width: 6.w),
                  Text(
                    allMet ? "Strong Password ✓" : "Password Requirements:",
                    style: TextStyle(
                      color: allMet ? greenColor : Colors.white,
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 7.w,
                      vertical: 2.5.h,
                    ),
                    decoration: BoxDecoration(
                      color: goldColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6.r),
                      border: Border.all(
                        color: goldColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      "Ex: Track@123",
                      style: TextStyle(
                        color: goldColor,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 9.h),
              Wrap(
                spacing: 12.w,
                runSpacing: 6.h,
                children: [
                  _buildRuleChip("8+ Characters", hasLength),
                  _buildRuleChip("1 Capital (A-Z)", hasUpper),
                  _buildRuleChip("1 Small (a-z)", hasLower),
                  _buildRuleChip("1 Number (0-9)", hasDigit),
                  _buildRuleChip("1 Special (!@#\$)", hasSpecial),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRuleChip(String text, bool isMet) {
    const greenColor = Color(0xFF00E676);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isMet ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          color: isMet ? greenColor : Colors.white38,
          size: 13.5.sp,
        ),
        SizedBox(width: 4.w),
        Text(
          text,
          style: TextStyle(
            color: isMet ? greenColor : Colors.white60,
            fontSize: 11.5.sp,
            fontWeight: isMet ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}
