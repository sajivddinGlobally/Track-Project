import 'dart:developer';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:track_loved/LoginScreen/LoginScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Utils/showMessage.dart';

class ResetPasswordScreen extends ConsumerStatefulWidget {
  final String? role;
  const ResetPasswordScreen({super.key, this.role});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final FocusNode _newPasswordFocusNode = FocusNode();

  bool _isLoading = false;
  bool _isNewPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _newPasswordFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primaryBgColor = Color(0xFF0F3D38);
    const accentGoldColor = Color(0xFFC5A038);

    return Scaffold(
      backgroundColor: primaryBgColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: primaryBgColor,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Reset Password',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 30),

                // Lock Icon Box
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accentGoldColor.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.lock_clock_rounded,
                    color: accentGoldColor,
                    size: 40,
                  ),
                ),

                const SizedBox(height: 24),

                // Title
                const Text(
                  'Create New Password',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 10),

                // Description
                const Text(
                  "Your new password must be different from previously used passwords.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),

                const SizedBox(height: 32),

                // New Password Input Field
                TextFormField(
                  controller: _newPasswordController,
                  focusNode: _newPasswordFocusNode,
                  obscureText: !_isNewPasswordVisible,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter new password';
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
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'New Password',
                    hintText: 'e.g. Track@123',
                    labelStyle: const TextStyle(
                      color: Colors.white60,
                      fontSize: 14,
                    ),
                    hintStyle: const TextStyle(
                      color: Colors.white38,
                      fontSize: 14,
                    ),
                    prefixIcon: const Icon(
                      Icons.lock_outline,
                      color: Colors.white60,
                      size: 20,
                    ),
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() {
                          _isNewPasswordVisible = !_isNewPasswordVisible;
                        });
                      },
                      icon: Icon(
                        _isNewPasswordVisible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Colors.white24),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: accentGoldColor,
                        width: 1.5,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Colors.redAccent),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Colors.redAccent,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),

                ListenableBuilder(
                  listenable: Listenable.merge([
                    _newPasswordFocusNode,
                    _newPasswordController,
                  ]),
                  builder: (context, _) {
                    final isFocused = _newPasswordFocusNode.hasFocus;
                    final hasText = _newPasswordController.text.isNotEmpty;
                    if (!isFocused && !hasText) {
                      return const SizedBox.shrink();
                    }
                    return _buildPasswordRulesHelper();
                  },
                ),

                const SizedBox(height: 20),

                // Confirm Password Input Field
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: !_isConfirmPasswordVisible,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please confirm your password';
                    }
                    if (value.trim() != _newPasswordController.text.trim()) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'Confirm New Password',
                    hintText: 'Re-enter new password',
                    labelStyle: const TextStyle(
                      color: Colors.white60,
                      fontSize: 14,
                    ),
                    hintStyle: const TextStyle(
                      color: Colors.white38,
                      fontSize: 14,
                    ),
                    prefixIcon: const Icon(
                      Icons.lock_outline,
                      color: Colors.white60,
                      size: 20,
                    ),
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() {
                          _isConfirmPasswordVisible =
                              !_isConfirmPasswordVisible;
                        });
                      },
                      icon: Icon(
                        _isConfirmPasswordVisible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Colors.white24),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: accentGoldColor,
                        width: 1.5,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Colors.redAccent),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Colors.redAccent,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isLoading
                        ? null
                        : () async {
                            if (!_formKey.currentState!.validate()) {
                              return;
                            }
                            final newPassword = _newPasswordController.text
                                .trim();
                            final confirmPassword = _confirmPasswordController
                                .text
                                .trim();

                            if (newPassword != confirmPassword) {
                              showErrorSnackBar("Passwords do not match");
                              return;
                            }
                            try {
                              setState(() {
                                _isLoading = true;
                              });

                              final service = ref.read(authServiceProvider);
                              final response = await service.resetPasswordData(
                                newPassword: newPassword,
                                confirmPassword: confirmPassword,
                                role: widget.role,
                              );
                              if (response.success == true) {
                                showSuccessSnackBar(
                                  response.message ??
                                      "Password Reset Successfull",
                                );
                                if (context.mounted) {
                                  Navigator.pushAndRemoveUntil(
                                    context,
                                    CupertinoPageRoute(
                                      builder: (context) => LoginScreen(),
                                    ),
                                    (route) => false,
                                  );
                                }
                              } else {
                                showErrorSnackBar(
                                  response.message ??
                                      "Failed to reset password",
                                );
                              }
                            } catch (e) {
                              log(e.toString());
                              showErrorSnackBar(
                                "Failed to reset password. Please try again.",
                              );
                            } finally {
                              if (mounted) {
                                setState(() {
                                  _isLoading = false;
                                });
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentGoldColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'RESET PASSWORD',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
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

  Widget _buildPasswordRulesHelper() {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _newPasswordController,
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
