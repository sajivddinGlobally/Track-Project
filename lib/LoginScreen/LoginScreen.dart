import 'dart:developer';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:hive_flutter/adapters.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:track_loved/HomeScreen/DashboardScreen.dart';
import 'package:track_loved/LoginScreen/AdultOnboardingScreen.dart';
import 'package:track_loved/LoginScreen/ForgotPasswordScreen.dart';
import 'package:track_loved/LoginScreen/RegisterScreen.dart';
import 'package:track_loved/LoginScreen/WaitingParentApprovalScreen.dart';
import 'package:track_loved/LoginScreen/registerConsentScreen.dart';
import 'package:track_loved/ProfileScreen/ProfileScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Utils/FcmNotificationService.dart';
import 'package:track_loved/core/Utils/SecureHiveHelper.dart';
import 'package:track_loved/core/Utils/showMessage.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool isLoading = false;
  bool isGoogleLoading = false;
  bool isPasswordVisible = false;
  bool rememberMe = false;
  String? _selectedAccountType; // "user", "company", or "child"

  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email'],
    serverClientId:
        '140830089565-jb5gkg8vuidfecqrrosh7h4uf0nbbaov.apps.googleusercontent.com',
  );

  static const _secureStorage = FlutterSecureStorage();
  static const _kRemember = 'remember_me';
  static const _kEmail = 'remember_email';
  static const _kPassword = 'remember_password';

  @override
  void initState() {
    super.initState();
    _clearSavedCredentials();
  }

  Future<void> _clearSavedCredentials() async {
    _emailController.clear();
    _passwordController.clear();
    rememberMe = false;
    try {
      await _secureStorage.delete(key: _kRemember);
      await _secureStorage.delete(key: _kEmail);
      await _secureStorage.delete(key: _kPassword);
    } catch (e) {
      log('Could not clear saved credentials: $e');
    }
  }

  Future<void> _saveOrClearCredentials() async {
    try {
      await _secureStorage.delete(key: _kRemember);
      await _secureStorage.delete(key: _kEmail);
      await _secureStorage.delete(key: _kPassword);
    } catch (e) {
      log('Could not clear credentials: $e');
    }
  }

  Future<void> _handleGoogleSignIn() async {
    try {
      setState(() {
        isGoogleLoading = true;
      });

      // Request notification permission and wait for user's decision (Allow or Don't Allow)
      try {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        // ignore: deprecated_member_use
        final fcmToken = await FirebaseMessaging.instance.getToken();
        if (fcmToken != null && fcmToken.isNotEmpty) {
          final box = Hive.isBoxOpen("userdata")
              ? Hive.box("userdata")
              : await SecureHiveHelper.openUserDataBox();
          await box.put('fcm_token', fcmToken);
        }
      } catch (e) {
        log(
          '[FCM] Error requesting notification permission on google login: $e',
        );
      }

      // Disconnect/sign out any cached account so that the Google Account Chooser
      // always pops up showing all accounts available on the device
      try {
        await _googleSignIn.signOut();
      } catch (e) {
        log('[GoogleSignIn] Previous session signout error (ignored): $e');
      }

      final GoogleSignInAccount? account = await _googleSignIn.signIn();
      if (account == null) {
        // User dismissed the account selection dialog
        if (mounted) {
          setState(() {
            isGoogleLoading = false;
          });
        }
        return;
      }

      final GoogleSignInAuthentication auth = await account.authentication;
      final String? idToken = auth.idToken;

      if (idToken == null || idToken.isEmpty) {
        if (mounted) {
          showErrorSnackBar(
            "Failed to obtain Google ID Token. Please try again.",
          );
          setState(() {
            isGoogleLoading = false;
          });
        }
        return;
      }

      // Sign in to Firebase Authentication so user appears in Firebase Console Users table
      try {
        final AuthCredential credential = GoogleAuthProvider.credential(
          accessToken: auth.accessToken,
          idToken: idToken,
        );
        await FirebaseAuth.instance.signInWithCredential(credential);
        log('[FirebaseAuth] Signed in successfully with Firebase Auth');
      } catch (e) {
        log('[FirebaseAuth] Error signing in with Firebase Auth: $e');
      }

      final service = ref.read(authServiceProvider);
      final response = await service.googleSignUpData(idToken: idToken);

      if (response.success == true && response.data != null) {
        final actualRole =
            response.data?.user?.role?.toLowerCase().trim() ?? '';
        final isAdultTransition =
            response.data?.user?.requiresAdultReconsent == true ||
            actualRole == 'adult_pending_consent';
        if (_selectedAccountType == 'company' && actualRole != 'company') {
          showErrorSnackBar(
            'This account is not a Company account. Please select User.',
          );
          return;
        }
        if (_selectedAccountType == 'user' && actualRole == 'company') {
          showErrorSnackBar(
            'This is a Company account. Please select Company.',
          );
          return;
        }
        if (_selectedAccountType == 'user' && actualRole == 'child') {
          showErrorSnackBar(
            'This is a Child account. Please select Child.',
          );
          return;
        }
        if (_selectedAccountType == 'child' &&
            actualRole != 'child' &&
            !isAdultTransition) {
          showErrorSnackBar(
            'This account is not a Child account. Please select the correct account type.',
          );
          return;
        }
        final box = Hive.isBoxOpen("userdata")
            ? Hive.box("userdata")
            : await SecureHiveHelper.openUserDataBox();

        if (response.data!.token != null) {
          await box.put("token", response.data!.token);
        }
        await box.delete("requiresAdultKyc");
        if (response.data!.user?.id != null) {
          await box.put("id", response.data!.user!.id);
        }
        if (response.data!.user?.name != null) {
          await box.put("name", response.data!.user!.name);
        }
        if (response.data?.user?.profileImage != null &&
            response.data!.user!.profileImage!.trim().isNotEmpty) {
          await box.put("profileImage", response.data!.user!.profileImage);
        }
        await box.put(
          "isProfileComplete",
          response.data?.user?.isProfileComplete == true,
        );
        if (response.data!.user?.email != null) {
          await box.put("email", response.data!.user!.email);
        }
        if (response.data!.user?.role != null) {
          await box.put("role", response.data!.user!.role);
        }
        if (response.data?.user?.phone != null) {
          await box.put("phone", response.data!.user!.phone);
        }
        await box.put("isParentConsentApproved", true);

        final requiresAdultReconsent =
            response.data?.user?.requiresAdultReconsent == true ||
            response.data?.user?.role == 'adult_pending_consent';
        await box.put("requiresAdultReconsent", requiresAdultReconsent);

        String? gFcm = box.get("fcm_token")?.toString();
        if (gFcm == null || gFcm.isEmpty) {
          try {
            // ignore: deprecated_member_use
            gFcm = await FirebaseMessaging.instance.getToken();
            if (gFcm != null && gFcm.isNotEmpty) {
              await box.put("fcm_token", gFcm);
            }
          } catch (_) {}
        }
        if (gFcm != null && gFcm.isNotEmpty) {
          FcmNotificationService.syncFcmToken(
            gFcm,
            authService: service,
            force: true,
          );
        }

        if (!mounted) return;

        if (requiresAdultReconsent) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (context) => const AdultOnboardingScreen(),
            ),
            (route) => false,
          );
          return;
        }

        final googleRole = response.data?.user?.role;
        if (googleRole != 'company') {
          final isLocationGranted = await Permission.location.isGranted;
          final isContactsGranted = await Permission.contacts.isGranted;
          if (!mounted) return;

          if (!isLocationGranted || !isContactsGranted) {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(
                builder: (context) => const RegistrationConsentScreen(),
              ),
              (route) => false,
            );
            return;
          }
        }

        if (googleRole == 'company' ||
            response.data?.user?.isProfileComplete == true) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (context) => const DynamicDashboardScreen(),
            ),
            (route) => false,
          );
        } else {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const ProfileScreen()),
            (route) => false,
          );
        }
      } else {
        if (mounted) {
          showErrorSnackBar(
            response.message ?? "Google Sign-In failed. Please try again.",
          );
        }
      }
    } catch (e) {
      log('Google Sign-In Error: $e');
      if (mounted) {
        if (e is DioException) {
          final resData = e.response?.data;
          final msg = (resData is Map)
              ? (resData['message']?.toString() ?? 'Google Sign-In error')
              : 'Google Sign-In request failed';
          showErrorSnackBar(msg);
        } else {
          showErrorSnackBar('Google Sign-In failed: ${e.toString()}');
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          isGoogleLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                        width: 96.r,
                        height: 96.r,
                        padding: EdgeInsets.all(16.r),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Image.asset(
                          'assets/images/app_logo.png',
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      SizedBox(height: 18.h),
                      Text(
                        'TrackLovedOnes',
                        style: TextStyle(
                          fontSize: 28.sp,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        'Always connect with your world',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16.sp,
                          color: Colors.white70,
                        ),
                      ),
                      SizedBox(height: 32.h),

                      // Account Type Dropdown (User / Company)
                      DropdownButtonFormField<String>(
                        initialValue: _selectedAccountType,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF0F3D38),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        decoration: InputDecoration(
                          labelText: 'Account Type',
                          hintText: 'Select Account Type',
                          labelStyle: TextStyle(
                            color: Colors.white60,
                            fontSize: 15.5.sp,
                          ),
                          hintStyle: TextStyle(
                            color: Colors.white38,
                            fontSize: 15.sp,
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.05),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 16.w,
                            vertical: 18.h,
                          ),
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
                            borderSide: const BorderSide(
                              color: Color(0xFFC5A038),
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14.r),
                            borderSide: const BorderSide(
                              color: Colors.redAccent,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14.r),
                            borderSide: BorderSide(
                              color: Colors.redAccent,
                              width: 1.5.w,
                            ),
                          ),
                        ),
                        icon: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: const Color(0xFFC5A038),
                          size: 24.sp,
                        ),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w500,
                        ),
                        hint: Text(
                          'Select Account Type',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 15.5.sp,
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
                                  color: const Color(0xFFC5A038),
                                  size: 20.sp,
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
                                  color: const Color(0xFFC5A038),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 10.w),
                                const Text('Company'),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'child',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.family_restroom,
                                  color: const Color(0xFFC5A038),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 10.w),
                                const Text('Child'),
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
                        onChanged: (value) {
                          setState(() {
                            _selectedAccountType = value;
                          });
                        },
                      ),
                      SizedBox(height: 18.h),

                      // Email TextFormField
                      TextFormField(
                        controller: _emailController,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18.sp,
                          fontWeight: FontWeight.w500,
                        ),
                        keyboardType: TextInputType.emailAddress,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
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
                        decoration: InputDecoration(
                          labelText: 'Email Address',
                          labelStyle: TextStyle(
                            color: Colors.white60,
                            fontSize: 15.5.sp,
                          ),
                          prefixIcon: Icon(
                            Icons.email_outlined,
                            color: Colors.white60,
                            size: 24.sp,
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.05),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 16.w,
                            vertical: 18.h,
                          ),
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
                            borderSide: const BorderSide(
                              color: Color(0xFFC5A038),
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14.r),
                            borderSide: const BorderSide(
                              color: Colors.redAccent,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14.r),
                            borderSide: BorderSide(
                              color: Colors.redAccent,
                              width: 1.5.w,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 18.h),

                      // Password TextFormField
                      TextFormField(
                        controller: _passwordController,
                        obscureText: !isPasswordVisible,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18.sp,
                          fontWeight: FontWeight.w500,
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter password';
                          }
                          if (value.trim().length < 8) {
                            return 'Password must be at least 8 characters';
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          labelText: 'Password',
                          labelStyle: TextStyle(
                            color: Colors.white60,
                            fontSize: 15.5.sp,
                          ),
                          prefixIcon: Icon(
                            Icons.lock_outline,
                            color: Colors.white60,
                            size: 24.sp,
                          ),
                          suffixIcon: IconButton(
                            padding: EdgeInsets.zero,
                            constraints: BoxConstraints(
                              minWidth: 44.w,
                              minHeight: 46.h,
                            ),
                            onPressed: () {
                              setState(() {
                                isPasswordVisible = !isPasswordVisible;
                              });
                            },
                            icon: Icon(
                              isPasswordVisible
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: Colors.white,
                              size: 22.sp,
                            ),
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.05),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 16.w,
                            vertical: 18.h,
                          ),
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
                            borderSide: const BorderSide(
                              color: Color(0xFFC5A038),
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14.r),
                            borderSide: const BorderSide(
                              color: Colors.redAccent,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14.r),
                            borderSide: BorderSide(
                              color: Colors.redAccent,
                              width: 1.5.w,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 12.h),
                      Row(
                        children: [
                          SizedBox(
                            width: 24.w,
                            height: 24.h,
                            child: Checkbox(
                              value: rememberMe,
                              activeColor: const Color(0xFFC5A038),
                              checkColor: Colors.black,
                              side: const BorderSide(color: Colors.white70),
                              onChanged: (v) =>
                                  setState(() => rememberMe = v ?? false),
                            ),
                          ),
                          SizedBox(width: 8.w),
                          GestureDetector(
                            onTap: () =>
                                setState(() => rememberMe = !rememberMe),
                            child: Text(
                              "Remember me",
                              style: TextStyle(
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                CupertinoPageRoute(
                                  builder: (context) => ForgotPassWordScreen(
                                    initialRole: _selectedAccountType,
                                  ),
                                ),
                              );
                            },
                            child: Text(
                              "Forgot Password?",
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 20.h),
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

                          onPressed: (isLoading || isGoogleLoading)
                              ? null
                              : () async {
                                  if (!_formKey.currentState!.validate()) {
                                    return;
                                  }
                                  try {
                                    setState(() {
                                      isLoading = true;
                                    });

                                    // Request notification permission and wait for user's decision (Allow or Don't Allow)
                                    String? loginFcmToken;
                                    try {
                                      await FirebaseMessaging.instance
                                          .requestPermission(
                                            alert: true,
                                            badge: true,
                                            sound: true,
                                            provisional: false,
                                          );
                                      // ignore: deprecated_member_use
                                      loginFcmToken = await FirebaseMessaging
                                          .instance
                                          .getToken();
                                      if (loginFcmToken != null &&
                                          loginFcmToken.isNotEmpty) {
                                        final box = Hive.isBoxOpen("userdata")
                                            ? Hive.box("userdata")
                                            : await SecureHiveHelper.openUserDataBox();
                                        await box.put(
                                          'fcm_token',
                                          loginFcmToken,
                                        );
                                      }
                                    } catch (e) {
                                      log(
                                        '[FCM] Error requesting notification permission on login: $e',
                                      );
                                    }

                                    final service = ref.read(
                                      authServiceProvider,
                                    );
                                    final response = await service.loginData(
                                      email: _emailController.text.trim(),
                                      password: _passwordController.text.trim(),
                                      role: _selectedAccountType,
                                    );
                                    if (response.success == true) {
                                      final actualRole =
                                          (response.data?.user?.role ??
                                                  response.data?.role)
                                              ?.toLowerCase()
                                              .trim() ??
                                          '';
                                      final isAdultTransition =
                                          response.requiresAdultReconsent ==
                                              true ||
                                          response
                                                  .data
                                                  ?.user
                                                  ?.requiresAdultReconsent ==
                                              true ||
                                          actualRole == 'adult_pending_consent';
                                      if (_selectedAccountType == 'company' &&
                                          actualRole != 'company') {
                                        showErrorSnackBar(
                                          'This account is not a Company account. Please select User.',
                                        );
                                        return;
                                      }
                                      if (_selectedAccountType == 'user' &&
                                          actualRole == 'company') {
                                        showErrorSnackBar(
                                          'This is a Company account. Please select Company.',
                                        );
                                        return;
                                      }
                                      if (_selectedAccountType == 'user' &&
                                          actualRole == 'child') {
                                        showErrorSnackBar(
                                          'This is a Child account. Please select Child.',
                                        );
                                        return;
                                      }
                                      if (_selectedAccountType == 'child' &&
                                          actualRole != 'child' &&
                                          !isAdultTransition) {
                                        showErrorSnackBar(
                                          'This account is not a Child account. Please select the correct account type.',
                                        );
                                        return;
                                      }
                                      await _saveOrClearCredentials();
                                      final box = Hive.isBoxOpen("userdata")
                                          ? Hive.box("userdata")
                                          : await SecureHiveHelper.openUserDataBox();
                                      await box.put(
                                        "token",
                                        response.data!.token,
                                      );
                                      await box.delete("requiresAdultKyc");
                                      await box.put(
                                        "id",
                                        response.data!.user!.id,
                                      );
                                      await box.put(
                                        "name",
                                        response.data!.user!.name,
                                      );
                                      if (response.data?.user?.profileImage !=
                                              null &&
                                          response.data!.user!.profileImage!
                                              .trim()
                                              .isNotEmpty) {
                                        await box.put(
                                          "profileImage",
                                          response.data!.user!.profileImage,
                                        );
                                      }
                                      await box.put(
                                        "isProfileComplete",
                                        response
                                                .data
                                                ?.user
                                                ?.isProfileComplete ==
                                            true,
                                      );

                                      await box.put(
                                        "email",
                                        response.data!.user!.email,
                                      );
                                      final resolvedRole =
                                          response.data!.user?.role ??
                                          response.data?.role ??
                                          _selectedAccountType;
                                      await box.put("role", resolvedRole);
                                      if (response
                                              .data
                                              ?.user
                                              ?.isCompanyPaymentCompleted !=
                                          null) {
                                        final paid = response
                                            .data!
                                            .user!
                                            .isCompanyPaymentCompleted!;
                                        await box.put(
                                          "isCompanyPaymentCompleted",
                                          paid,
                                        );
                                        await box.put(
                                          "isPaymentPending",
                                          actualRole == 'company' && !paid,
                                        );
                                      }
                                      if (response
                                              .data
                                              ?.user
                                              ?.companyProfileStatus !=
                                          null) {
                                        final cStatus = response
                                            .data!
                                            .user!
                                            .companyProfileStatus!
                                            .trim();
                                        await box.put(
                                          "companyProfileStatus",
                                          cStatus,
                                        );
                                        await box.put(
                                          "isCompanyProfileComplete",
                                          cStatus.toLowerCase() == 'approved' ||
                                              cStatus.toLowerCase() ==
                                                  'pending',
                                        );
                                      }
                                      if (response.data?.user?.phone != null) {
                                        await box.put(
                                          "phone",
                                          response.data!.user!.phone,
                                        );
                                      }
                                      await box.put(
                                        "isParentConsentApproved",
                                        true,
                                      );
                                      final requiresAdultReconsent =
                                          response.requiresAdultReconsent ==
                                              true ||
                                          response
                                                  .data
                                                  ?.user
                                                  ?.requiresAdultReconsent ==
                                              true ||
                                          response.data?.user?.role ==
                                              'adult_pending_consent';
                                      await box.put(
                                        "requiresAdultReconsent",
                                        requiresAdultReconsent,
                                      );
                                      final cachedFcm =
                                          loginFcmToken ??
                                          box.get('fcm_token')?.toString();
                                      if (cachedFcm != null &&
                                          cachedFcm.isNotEmpty) {
                                        FcmNotificationService.syncFcmToken(
                                          cachedFcm,
                                          force: true,
                                          authService: service,
                                        );
                                      }
                                      if (context.mounted) {
                                        if (requiresAdultReconsent) {
                                          Navigator.pushAndRemoveUntil(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  const AdultOnboardingScreen(),
                                            ),
                                            (route) => false,
                                          );
                                          return;
                                        }
                                        if (actualRole != 'company') {
                                          final isLocationGranted =
                                              await Permission
                                                  .location
                                                  .isGranted;
                                          final isContactsGranted =
                                              await Permission
                                                  .contacts
                                                  .isGranted;
                                          if (!context.mounted) return;
                                          if (!isLocationGranted ||
                                              !isContactsGranted) {
                                            Navigator.pushAndRemoveUntil(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    const RegistrationConsentScreen(),
                                              ),
                                              (route) => false,
                                            );
                                            return;
                                          }
                                        }
                                        if (actualRole == 'company' ||
                                            response
                                                    .data
                                                    ?.user
                                                    ?.isProfileComplete ==
                                                true) {
                                          Navigator.pushAndRemoveUntil(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  const DynamicDashboardScreen(),
                                            ),
                                            (route) => false,
                                          );
                                        } else {
                                          Navigator.pushAndRemoveUntil(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  const ProfileScreen(),
                                            ),
                                            (route) => false,
                                          );
                                        }
                                      }
                                    } else if (response
                                            .isParentConsentPending ==
                                        true) {
                                      if (_selectedAccountType == 'company') {
                                        showErrorSnackBar(
                                          'This account is not a Company account. Please select User.',
                                        );
                                        return;
                                      }
                                      final childPh =
                                          response.data?.user?.phone ??
                                          _emailController.text.trim();
                                      final parentPh =
                                          response.data?.user?.parentPhone;

                                      final pBox = Hive.isBoxOpen("userdata")
                                          ? Hive.box("userdata")
                                          : await SecureHiveHelper.openUserDataBox();
                                      await pBox.put("role", "child");
                                      await pBox.put(
                                        "isParentConsentApproved",
                                        false,
                                      );
                                      if (childPh.isNotEmpty) {
                                        await pBox.put("phone", childPh);
                                      }
                                      if (parentPh != null &&
                                          parentPh.isNotEmpty) {
                                        await pBox.put("parentPhone", parentPh);
                                      }

                                      if (context.mounted) {
                                        Navigator.push(
                                          context,
                                          CupertinoPageRoute(
                                            builder: (context) =>
                                                WaitingParentApprovalScreen(
                                                  childPhone: childPh,
                                                  parentPhone: parentPh,
                                                ),
                                          ),
                                        );
                                      }
                                    }
                                  } catch (e) {
                                    log(e.toString());
                                    if (e is DioException) {
                                      final responseData = e.response?.data;
                                      if (responseData is Map) {
                                        final isPending =
                                            responseData['isParentConsentPending'] ==
                                                true ||
                                            responseData['isParentConsentPending'] ==
                                                'true' ||
                                            (responseData['message']
                                                    ?.toString()
                                                    .toLowerCase()
                                                    .contains(
                                                      'parent consent',
                                                    ) ==
                                                true);

                                        if (isPending && context.mounted) {
                                          final childPh =
                                              responseData['phone']
                                                  ?.toString() ??
                                              responseData['childPhone']
                                                  ?.toString() ??
                                              (responseData['data'] is Map
                                                  ? responseData['data']['phone']
                                                        ?.toString()
                                                  : null);
                                          final parentPh =
                                              responseData['parentPhone']
                                                  ?.toString() ??
                                              responseData['parent_phone']
                                                  ?.toString() ??
                                              (responseData['data'] is Map
                                                  ? (responseData['data']['parentPhone']
                                                            ?.toString() ??
                                                        responseData['data']['parent_phone']
                                                            ?.toString())
                                                  : null);

                                          final pBox =
                                              Hive.isBoxOpen("userdata")
                                              ? Hive.box("userdata")
                                              : await SecureHiveHelper.openUserDataBox();
                                          await pBox.put("role", "child");
                                          await pBox.put(
                                            "isParentConsentApproved",
                                            false,
                                          );
                                          final effectiveChildPh =
                                              childPh ??
                                              _emailController.text.trim();
                                          if (effectiveChildPh.isNotEmpty) {
                                            await pBox.put(
                                              "phone",
                                              effectiveChildPh,
                                            );
                                          }
                                          if (parentPh != null &&
                                              parentPh.isNotEmpty) {
                                            await pBox.put(
                                              "parentPhone",
                                              parentPh,
                                            );
                                          }

                                          if (context.mounted) {
                                            Navigator.push(
                                              context,
                                              CupertinoPageRoute(
                                                builder: (context) =>
                                                    WaitingParentApprovalScreen(
                                                      childPhone:
                                                          effectiveChildPh,
                                                      parentPhone: parentPh,
                                                    ),
                                              ),
                                            );
                                          }
                                        }
                                      }
                                    }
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
                                  'SIGN IN',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16.5.sp,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                        ),
                      ),
                      SizedBox(height: 18.h),
                      TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            CupertinoPageRoute(
                              builder: (context) => const SignUpScreen(),
                            ),
                          );
                        },
                        child: Text(
                          "Don't have an account? Sign Up",
                          style: TextStyle(
                            color: const Color(0xFFD4AF37),
                            fontWeight: FontWeight.bold,
                            fontSize: 15.5.sp,
                          ),
                        ),
                      ),
                      SizedBox(height: 12.h),
                      Text(
                        'OR',
                        style: TextStyle(color: Colors.white, fontSize: 13.sp),
                      ),
                      SizedBox(height: 12.h),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size.fromHeight(52.h),
                          side: const BorderSide(color: Colors.white24),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.r),
                          ),
                        ),
                        onPressed: (isLoading || isGoogleLoading)
                            ? null
                            : _handleGoogleSignIn,
                        icon: isGoogleLoading
                            ? SizedBox(
                                width: 22.sp,
                                height: 22.sp,
                                child: CircularProgressIndicator(
                                  color: const Color(0xFFD4AF37),
                                  strokeWidth: 2.w,
                                ),
                              )
                            : Icon(
                                Icons.g_mobiledata,
                                size: 32.sp,
                                color: Colors.white,
                              ),
                        label: Text(
                          isGoogleLoading
                              ? 'Signing in...'
                              : 'Continue with Google',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5.sp,
                          ),
                        ),
                      ),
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
}
