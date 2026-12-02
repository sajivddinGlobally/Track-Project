import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:track_loved/LoginScreen/registerConsentScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Data/ResponseModel/DigilockerVerifyResModel.dart';
import 'package:track_loved/core/Utils/showMessage.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 18+ Adult KYC via DigiLocker.
///
/// Flow:
///  1. User picks a document  -> [Proceed]  -> POST /kyc/digilocker/user/initiate
///  2. [Verify with DigiLocker] -> opens `authorizationUrl` in a WebView
///  3. On return              -> GET /kyc/digilocker/user/sessions/{id}/verify
///     Success when `verified == true && isOver18 == true`.
class AdultKycScreen extends ConsumerStatefulWidget {
  /// Values the user picked at registration as `ownedAssetsOnName`
  /// (pan_card / driving_licence / two_wheeler). Used to pre-select a document.
  final List<String>? ownedAssetsOnName;

  const AdultKycScreen({super.key, this.ownedAssetsOnName});

  @override
  ConsumerState<AdultKycScreen> createState() => _AdultKycScreenState();
}

enum _KycStep { selectDocument, verifyWithDigilocker, verified }

class _AdultKycScreenState extends ConsumerState<AdultKycScreen>
    with WidgetsBindingObserver {
  static const _gold = Color(0xFFD4AF37);
  static const _green = Color(0xFF00E676);
  static const _amber = Color(0xFFFFB74D);

  /// DigiLocker docType -> UI. Allowed: pan | aadhaar | driving_license | vehicle_rc
  static const List<
    (String docType, String label, String issuer, IconData icon)
  >
  _docOptions = [
    ('pan', 'PAN Card', 'Income Tax Department', Icons.credit_card_rounded),
    ('aadhaar', 'Aadhaar Card', 'UIDAI', Icons.fingerprint_rounded),
    (
      'driving_license',
      'Driving Licence',
      'Transport Department',
      Icons.badge_outlined,
    ),
    (
      'vehicle_rc',
      'Vehicle RC',
      'Registration Certificate',
      Icons.two_wheeler_rounded,
    ),
  ];

  /// Registration asset value -> DigiLocker docType
  static const Map<String, String> _assetToDocType = {
    'pan_card': 'pan',
    'driving_licence': 'driving_license',
    'two_wheeler': 'vehicle_rc',
  };

  _KycStep _step = _KycStep.selectDocument;
  String? _selectedDocType;
  String? _sessionId;
  String? _authorizationUrl;
  DateTime? _sessionExpiresAt;

  bool _isInitiating = false;
  bool _isVerifying = false;
  bool _awaitingBrowserReturn = false;
  bool _verificationPending = false;
  DigilockerVerifyData? _verifiedData;

  Set<String> get _ownedDocTypes => (widget.ownedAssetsOnName ?? const [])
      .map((asset) => _assetToDocType[asset])
      .whereType<String>()
      .toSet();

  bool get _isSessionExpired =>
      _sessionExpiresAt != null && DateTime.now().isAfter(_sessionExpiresAt!);

  Box get _box => Hive.box('userdata');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Pre-select the first document the user said they own.
    for (final option in _docOptions) {
      if (_ownedDocTypes.contains(option.$1)) {
        _selectedDocType = option.$1;
        break;
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // User finished DigiLocker in the external browser and came back.
    if (state == AppLifecycleState.resumed && _awaitingBrowserReturn) {
      _awaitingBrowserReturn = false;
      _verifySession();
    }
  }

  String _docLabel(String docType) {
    for (final option in _docOptions) {
      if (option.$1 == docType) return option.$2;
    }
    return docType;
  }

  // ---------------------------------------------------------------------------
  // API actions
  // ---------------------------------------------------------------------------

  Future<void> _initiateSession() async {
    if (_selectedDocType == null) {
      showErrorSnackBar('Please select a document to verify');
      return;
    }
    setState(() => _isInitiating = true);
    try {
      final response = await ref
          .read(authServiceProvider)
          .digilockerInitiateData(docType: _selectedDocType!);
      final data = response.data;

      if (response.success == true &&
          data?.sessionId != null &&
          data?.authorizationUrl != null) {
        await _box.put('kycSessionId', data!.sessionId);
        if (!mounted) return;
        setState(() {
          _sessionId = data.sessionId;
          _authorizationUrl = data.authorizationUrl;
          _sessionExpiresAt = DateTime.now().add(
            Duration(seconds: data.expiresInSeconds ?? 3600),
          );
          _verificationPending = false;
          _step = _KycStep.verifyWithDigilocker;
        });
      } else {
        showErrorSnackBar(
          response.message ??
              'Could not start DigiLocker verification. Please try again.',
        );
      }
    } catch (e) {
      // API errors are already shown by the Dio interceptor.
      log('[AdultKyc] initiate error: $e');
    } finally {
      if (mounted) setState(() => _isInitiating = false);
    }
  }

  Future<void> _openDigilocker() async {
    final url = _authorizationUrl;
    if (url == null) return;
    if (_isSessionExpired) {
      showErrorSnackBar('Verification session expired. Please start again.');
      _resetSession();
      return;
    }

    final result = await Navigator.push<DigilockerWebResult>(
      context,
      MaterialPageRoute(builder: (_) => DigilockerWebViewScreen(url: url)),
    );
    if (!mounted) return;

    if (result == DigilockerWebResult.openExternally) {
      final uri = Uri.tryParse(url);
      if (uri == null) return;
      _awaitingBrowserReturn = true;
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        _awaitingBrowserReturn = false;
        showErrorSnackBar('Could not open the browser');
      }
      return;
    }

    // Closed or redirected back from DigiLocker -> check the result.
    await _verifySession();
  }

  Future<void> _verifySession() async {
    final sessionId = _sessionId ?? _box.get('kycSessionId')?.toString();
    if (sessionId == null || _isVerifying) return;

    setState(() => _isVerifying = true);
    try {
      final response = await ref
          .read(authServiceProvider)
          .digilockerVerifyData(sessionId: sessionId);
      if (!mounted) return;

      if (response.isAdultVerified) {
        final data = response.data!;
        await _saveVerifiedState(data);
        if (!mounted) return;
        setState(() {
          _verifiedData = data;
          _verificationPending = false;
          _step = _KycStep.verified;
        });
        showSuccessSnackBar(
          data.message ?? response.message ?? '18+ verification successful',
        );
      } else {
        setState(() => _verificationPending = true);
        showErrorSnackBar(
          'DigiLocker verification is not complete yet. Please try again.',
        );
      }
    } catch (e) {
      log('[AdultKyc] verify error: $e');
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _saveVerifiedState(DigilockerVerifyData data) async {
    await _box.put('adult', data.adult ?? true);
    await _box.put('isOver18', true);
    await _box.put(
      'isAdultDocumentVerified',
      data.isAdultDocumentVerified ?? true,
    );
    if (data.role != null) await _box.put('role', data.role);
    await _box.delete('kycSessionId');
    await _box.delete('requiresAdultKyc');
  }

  void _resetSession() {
    _box.delete('kycSessionId');
    setState(() {
      _sessionId = null;
      _authorizationUrl = null;
      _sessionExpiresAt = null;
      _verificationPending = false;
      _awaitingBrowserReturn = false;
      _step = _KycStep.selectDocument;
    });
  }

  void _continueToApp() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const RegistrationConsentScreen()),
      (route) => false,
    );
  }

  Future<void> _onCancelKyc() async {
    final skip = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0F3D38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
        title: Text(
          'Skip 18+ verification?',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Your account will not be marked as 18+ verified until you verify '
          'a document through DigiLocker.',
          style: TextStyle(color: Colors.white70, fontSize: 14.sp),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Go Back',
              style: TextStyle(color: Colors.white70, fontSize: 14.sp),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Skip',
              style: TextStyle(
                color: _gold,
                fontSize: 14.sp,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (skip == true && mounted) {
      await _box.delete('requiresAdultKyc');
      await _box.delete('kycSessionId');
      if (mounted) _continueToApp();
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        automaticallyImplyLeading: false,
        backgroundColor: const Color(0xFF0F3D38),
        centerTitle: true,
        title: Text(
          'Adult Verification',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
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
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 20.h),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 420.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(),
                    SizedBox(height: 20.h),
                    _buildStepIndicator(),
                    SizedBox(height: 22.h),
                    switch (_step) {
                      _KycStep.selectDocument => _buildSelectDocumentStep(),
                      _KycStep.verifyWithDigilocker =>
                        _buildVerifyWithDigilockerStep(),
                      _KycStep.verified => _buildVerifiedStep(),
                    },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final verified = _step == _KycStep.verified;
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(18.r),
          decoration: BoxDecoration(
            color: (verified ? _green : _gold).withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: Icon(
            verified ? Icons.verified_rounded : Icons.verified_user_outlined,
            size: 50.sp,
            color: verified ? _green : _gold,
          ),
        ),
        SizedBox(height: 14.h),
        Text(
          verified ? 'You are 18+ verified' : 'Verify you are 18+',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24.sp,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        SizedBox(height: 6.h),
        Text(
          verified
              ? 'Your identity document was verified through DigiLocker.'
              : 'Verify one government ID from your DigiLocker account to '
                    'confirm your age.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14.5.sp, color: Colors.white70),
        ),
      ],
    );
  }

  Widget _buildStepIndicator() {
    final current = _step.index;
    const labels = ['Document', 'DigiLocker', 'Done'];

    Widget dot(int index) {
      final done = index < current || _step == _KycStep.verified;
      final active = index == current;
      final color = done ? _green : (active ? _gold : Colors.white24);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28.r,
            height: 28.r,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done || active
                  ? color.withValues(alpha: 0.15)
                  : Colors.transparent,
              border: Border.all(color: color, width: 1.5),
            ),
            child: done
                ? Icon(Icons.check_rounded, color: _green, size: 16.sp)
                : Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: active ? _gold : Colors.white54,
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
          SizedBox(height: 4.h),
          Text(
            labels[index],
            style: TextStyle(
              color: active || done ? Colors.white : Colors.white54,
              fontSize: 11.5.sp,
            ),
          ),
        ],
      );
    }

    Widget line(int afterIndex) => Expanded(
      child: Container(
        height: 1.5,
        margin: EdgeInsets.only(bottom: 18.h, left: 4.w, right: 4.w),
        color: afterIndex < current ? _green : Colors.white24,
      ),
    );

    return Row(children: [dot(0), line(0), dot(1), line(1), dot(2)]);
  }

  // Step 1 --------------------------------------------------------------------

  Widget _buildSelectDocumentStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Choose a document to verify',
          style: TextStyle(
            color: Colors.white,
            fontSize: 15.5.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 10.h),
        for (final option in _docOptions)
          _buildDocTile(option.$1, option.$2, option.$3, option.$4),
        SizedBox(height: 6.h),
        _buildInfoNote(
          icon: Icons.info_outline_rounded,
          color: _gold,
          text:
              'You will sign in to DigiLocker (Govt. of India) and allow '
              'TrackLovedOnes to fetch the selected document.',
        ),
        SizedBox(height: 22.h),
        Row(
          children: [
            Expanded(
              child: _secondaryButton(
                label: 'Cancel',
                onPressed: _isInitiating ? null : _onCancelKyc,
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              flex: 2,
              child: _primaryButton(
                label: 'PROCEED',
                isLoading: _isInitiating,
                onPressed: _initiateSession,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDocTile(
    String docType,
    String label,
    String issuer,
    IconData icon,
  ) {
    final selected = _selectedDocType == docType;
    final owned = _ownedDocTypes.contains(docType);

    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: GestureDetector(
        onTap: () => setState(() => _selectedDocType = docType),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
          decoration: BoxDecoration(
            color: selected
                ? _gold.withValues(alpha: 0.10)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(
              color: selected ? _gold : Colors.white24,
              width: selected ? 1.6 : 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? _gold : Colors.white60, size: 26.sp),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.5.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (owned) ...[
                          SizedBox(width: 8.w),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6.w,
                              vertical: 2.h,
                            ),
                            decoration: BoxDecoration(
                              color: _green.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6.r),
                            ),
                            child: Text(
                              'On your name',
                              style: TextStyle(
                                color: _green,
                                fontSize: 10.5.sp,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      issuer,
                      style: TextStyle(color: Colors.white54, fontSize: 12.sp),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? _gold : Colors.white38,
                size: 22.sp,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Step 2 --------------------------------------------------------------------

  Widget _buildVerifyWithDigilockerStep() {
    final docType = _selectedDocType ?? '';
    final minutesLeft = _sessionExpiresAt?.difference(DateTime.now()).inMinutes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.all(16.r),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(10.r),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  Icons.account_balance_rounded,
                  color: _gold,
                  size: 26.sp,
                ),
              ),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DigiLocker session ready',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15.5.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 3.h),
                    Text(
                      'Document: ${_docLabel(docType)}',
                      style: TextStyle(color: Colors.white70, fontSize: 13.sp),
                    ),
                    if (minutesLeft != null && minutesLeft > 0)
                      Text(
                        'Valid for $minutesLeft min',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 12.sp,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 14.h),
        if (_verificationPending) ...[
          _buildInfoNote(
            icon: Icons.hourglass_bottom_rounded,
            color: _amber,
            text:
                'Verification is not complete yet. If you finished on '
                'DigiLocker, tap "Check status". Otherwise verify again.',
          ),
          SizedBox(height: 14.h),
        ] else ...[
          _buildInfoNote(
            icon: Icons.lock_outline_rounded,
            color: _gold,
            text:
                'Sign in on DigiLocker and allow access to your '
                '${_docLabel(docType)}. Return here when you are done.',
          ),
          SizedBox(height: 14.h),
        ],
        _primaryButton(
          label: 'VERIFY WITH DIGILOCKER',
          icon: Icons.open_in_new_rounded,
          isLoading: _isVerifying,
          onPressed: _openDigilocker,
        ),
        if (_verificationPending) ...[
          SizedBox(height: 6.h),
          TextButton(
            onPressed: _isVerifying ? null : _verifySession,
            child: Text(
              'Check status',
              style: TextStyle(
                color: _gold,
                fontSize: 14.5.sp,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
                decorationColor: _gold,
              ),
            ),
          ),
        ],
        SizedBox(height: 10.h),
        _secondaryButton(
          label: 'Cancel',
          onPressed: _isVerifying ? null : _resetSession,
        ),
      ],
    );
  }

  // Step 3 --------------------------------------------------------------------

  Widget _buildVerifiedStep() {
    final data = _verifiedData;
    final details = data?.adultDocumentVerification;
    final docTypes = data?.verifiedDocTypes ?? details?.verifiedDocTypes ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.all(16.r),
          decoration: BoxDecoration(
            color: _green.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: _green.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (details?.verifiedName != null &&
                  details!.verifiedName!.isNotEmpty)
                _detailRow('Verified name', details.verifiedName!),
              if (docTypes.isNotEmpty)
                _detailRow('Document', docTypes.map(_docLabel).join(', ')),
              _detailRow('Method', 'DigiLocker'),
              if (data?.transactionId != null &&
                  data!.transactionId!.isNotEmpty)
                _detailRow('Reference', data.transactionId!),
            ],
          ),
        ),
        SizedBox(height: 24.h),
        _primaryButton(label: 'CONTINUE', onPressed: _continueToApp),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110.w,
            child: Text(
              label,
              style: TextStyle(color: Colors.white54, fontSize: 13.sp),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5.sp,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Shared widgets ------------------------------------------------------------

  Widget _buildInfoNote({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18.sp),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12.5.sp,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _primaryButton({
    required String label,
    required VoidCallback onPressed,
    bool isLoading = false,
    IconData? icon,
  }) {
    return Container(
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
          disabledBackgroundColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14.r),
          ),
        ),
        onPressed: isLoading ? null : onPressed,
        child: isLoading
            ? SizedBox(
                width: 24.w,
                height: 24.h,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5.w,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: Colors.white, size: 18.sp),
                    SizedBox(width: 8.w),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontSize: 15.5.sp,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _secondaryButton({required String label, VoidCallback? onPressed}) {
    return SizedBox(
      height: 54.h,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Colors.white24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14.r),
          ),
        ),
        onPressed: onPressed,
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white70,
            fontSize: 15.sp,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// DigiLocker WebView
// =============================================================================

enum DigilockerWebResult {
  /// User closed the page (finished or not) – caller should check status.
  closed,

  /// DigiLocker redirected back to our backend callback – caller should verify.
  redirected,

  /// User chose to continue in the external browser.
  openExternally,
}

class DigilockerWebViewScreen extends StatefulWidget {
  final String url;

  const DigilockerWebViewScreen({super.key, required this.url});

  @override
  State<DigilockerWebViewScreen> createState() =>
      _DigilockerWebViewScreenState();
}

class _DigilockerWebViewScreenState extends State<DigilockerWebViewScreen> {
  /// After DigiLocker, the backend callback lands on our own domain.
  static const _ownDomain = 'tracklovedones.com';

  late final WebViewController _controller;
  int _progress = 0;
  bool _hasLeftOwnDomain = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.navigate;
            // WebView can't open app links (intent://, custom schemes).
            if (uri.scheme != 'http' && uri.scheme != 'https') {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (url) {
            final host = Uri.tryParse(url)?.host ?? '';
            final isOwnDomain = host.endsWith(_ownDomain);
            if (!isOwnDomain) {
              _hasLeftOwnDomain = true;
            } else if (_hasLeftOwnDomain) {
              // Back on our callback page -> DigiLocker step is over.
              _finish(DigilockerWebResult.redirected);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  void _finish(DigilockerWebResult result) {
    if (_finished || !mounted) return;
    _finished = true;
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else {
          _finish(DigilockerWebResult.closed);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F3D38),
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Close',
            onPressed: () => _finish(DigilockerWebResult.closed),
          ),
          title: Text(
            'DigiLocker',
            style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w600),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.open_in_browser_rounded),
              tooltip: 'Open in browser',
              onPressed: () => _finish(DigilockerWebResult.openExternally),
            ),
            TextButton(
              onPressed: () => _finish(DigilockerWebResult.closed),
              child: Text(
                'Done',
                style: TextStyle(
                  color: const Color(0xFFD4AF37),
                  fontSize: 15.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
          bottom: _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(
                    value: _progress / 100,
                    minHeight: 3,
                    backgroundColor: Colors.transparent,
                    color: const Color(0xFFD4AF37),
                  ),
                )
              : null,
        ),
        body: WebViewWidget(controller: _controller),
      ),
    );
  }
}
