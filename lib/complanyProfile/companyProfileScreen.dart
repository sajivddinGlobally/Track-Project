import 'dart:developer';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive/hive.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:track_loved/CustomScreen/CustomScreen.dart';
import 'package:track_loved/DrawerScreen/PostBusinessOpportunitiesScreen.dart';
import 'package:track_loved/DrawerScreen/PostJobOpprtunities.dart';
import 'package:track_loved/DrawerScreen/provider/getBussinessProfileProvider.dart';
import 'package:track_loved/HomeScreen/DashboardScreen.dart';
import 'package:track_loved/HomeScreen/NotificationScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Data/BodyModel/BusinessProfileBodyModel.dart';
import 'package:track_loved/core/Data/BodyModel/BusinessVerifyGstBodyModel.dart';
import 'package:track_loved/core/Data/BodyModel/BusinessVerifyPanBodyModel.dart';
import 'package:track_loved/core/Data/ResponseModel/BusinessProfileResModel.dart';
import 'package:track_loved/core/Data/ResponseModel/getBusinnesProfileModel.dart';
import 'package:track_loved/core/Utils/PlayBillingService.dart';
import 'package:track_loved/core/Utils/RoleSwitchHelper.dart';
import 'package:track_loved/core/Utils/showMessage.dart';
import 'package:webview_flutter/webview_flutter.dart';

class CompanyProfileScreen extends ConsumerStatefulWidget {
  final bool isEdit;
  final Datum? existingData;
  final bool fromUserOpportunityPopup;
  final bool isJobPosting;

  const CompanyProfileScreen({
    super.key,
    this.isEdit = false,
    this.existingData,
    this.fromUserOpportunityPopup = false,
    this.isJobPosting = false,
  });

  @override
  ConsumerState<CompanyProfileScreen> createState() =>
      _CompanyProfileScreenState();
}

class _CompanyProfileScreenState extends ConsumerState<CompanyProfileScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final _formKey = GlobalKey<FormState>();

  bool get _isCompanySession =>
      Hive.isBoxOpen('userdata') &&
      Hive.box('userdata').get('role')?.toString().trim().toLowerCase() ==
          'company';

  bool get _isPaymentAlreadyCompleted =>
      Hive.isBoxOpen('userdata') &&
      Hive.box('userdata').get('isCompanyPaymentCompleted') == true;

  bool get _shouldShowCin =>
      _selectedCompanyType != 'Proprietorship' &&
      _selectedCompanyType != 'Partnership';

  bool get _isEditMode {
    if (!_isCompanySession) return false;
    if (widget.isEdit && widget.existingData != null) return true;
    final profileList = ref.read(getBussinessProfileProvider).value?.data;
    if (profileList != null &&
        profileList.isNotEmpty &&
        profileList.first.id != null &&
        profileList.first.id!.isNotEmpty) {
      return true;
    }
    return false;
  }

  final TextEditingController _companyNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _authorizedPersonNameController =
      TextEditingController();
  final TextEditingController _authorizedMobileController =
      TextEditingController();
  final TextEditingController _aadhaarNumberController =
      TextEditingController();
  final TextEditingController _gstController = TextEditingController();
  final TextEditingController _panController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _stateController = TextEditingController();
  final TextEditingController _pincodeController = TextEditingController();
  final TextEditingController _websiteController = TextEditingController();
  final TextEditingController _cinController = TextEditingController();
  final TextEditingController _panNameController = TextEditingController();

  bool _isHindi = false;
  bool _isLoading = false;
  String? _selectedCompanyType;
  final List<String> _companyTypes = [
    'Private Limited',
    'Proprietorship',
    'Partnership',
    'Limited Liability Partnership (LLP)',
    'Public Limited / Corporate',
    'NGO / Trust',
  ];

  String? _selectedDesignation;
  static const List<({String value, String label})> _designations = [
    (value: 'employee', label: 'Employer / Employee'),
    (value: 'director', label: 'Director'),
    (value: 'partner', label: 'Partner'),
    (value: 'gst_signatory', label: 'gst_signatory'),
  ];

  String? _selectedState;

  // DPDPA & IT Act Intermediary Safe Harbor Mandatory Checkboxes
  bool _agreePurposeLimitation = false;
  bool _agreeSurveillanceProhibition = false;
  bool _agreeDataErasure = false;
  bool _agreeNoEmploymentContract = false;

  // Optional GST / PAN verification before submit:
  // verify-gst -> (sessionId) -> verify-pan -> profile(verificationSessionId)
  static final RegExp _gstPattern = RegExp(
    r'^\d{2}[A-Z]{5}\d{4}[A-Z][A-Z\d]Z[A-Z\d]$',
  );
  static final RegExp _panPattern = RegExp(r'^[A-Z]{5}\d{4}[A-Z]$');
  bool _kycConsentAccepted = false;
  String? _verificationSessionId;
  bool _isGstVerified = false;
  bool _isPanVerified = false;
  bool _isAadhaarVerified = false;
  String? _aadhaarSessionId;
  String? _aadhaarTransactionId;
  String? _verifiedGst; // number that passed; editing the field clears it
  String? _verifiedPan;
  bool _isVerifyingGst = false;
  bool _isVerifyingPan = false;
  DateTime? _incorporationDate;

  late Razorpay _razorpay;
  String? _currentOrderId;
  BusinessProfileBodyModel? _pendingProfileBody;
  // From Google Play's payment choice screen when the user picks Razorpay;
  // sent with the Razorpay verification so the server can report it.
  String? _externalTransactionToken;
  static const List<String> _indianStates = [
    'Andaman and Nicobar Islands',
    'Andhra Pradesh',
    'Arunachal Pradesh',
    'Assam',
    'Bihar',
    'Chandigarh',
    'Chhattisgarh',
    'Dadra and Nagar Haveli and Daman and Diu',
    'Delhi',
    'Goa',
    'Gujarat',
    'Haryana',
    'Himachal Pradesh',
    'Jammu and Kashmir',
    'Jharkhand',
    'Karnataka',
    'Kerala',
    'Ladakh',
    'Lakshadweep',
    'Madhya Pradesh',
    'Maharashtra',
    'Manipur',
    'Meghalaya',
    'Mizoram',
    'Nagaland',
    'Odisha',
    'Puducherry',
    'Punjab',
    'Rajasthan',
    'Sikkim',
    'Tamil Nadu',
    'Telangana',
    'Tripura',
    'Uttar Pradesh',
    'Uttarakhand',
    'West Bengal',
  ];

  @override
  void initState() {
    super.initState();
    _initRazorpay();
    _gstController.addListener(_autoExtractPanFromGst);
    final box = Hive.box('userdata');
    final isCompanyRole =
        box.get('role')?.toString().trim().toLowerCase() == 'company';
    final profileData = isCompanyRole
        ? ref.read(getBussinessProfileProvider).value?.data
        : null;
    final datum = isCompanyRole
        ? (widget.existingData ??
              (profileData != null && profileData.isNotEmpty
                  ? profileData.first
                  : null))
        : null;

    final isComplete =
        isCompanyRole &&
        (box.get('isCompanyProfileComplete', defaultValue: false) as bool);
    final hasExistingProfile = isCompanyRole && (datum != null || isComplete);

    if (hasExistingProfile) {
      final savedCompName =
          box.get('companyName', defaultValue: '')?.toString().trim() ?? '';
      final userName =
          box.get('name', defaultValue: '')?.toString().trim() ?? '';
      _companyNameController.text =
          datum?.registeredCompanyName ??
          (savedCompName != userName ? savedCompName : '');

      final savedCompanyEmail =
          box.get('companyEmail', defaultValue: '')?.toString().trim() ?? '';
      final loginEmail =
          box.get('email', defaultValue: '')?.toString().trim() ?? '';
      _emailController.text =
          datum?.companyEmail ??
          (savedCompanyEmail != loginEmail ? savedCompanyEmail : '');

      final savedCompanyPhone =
          box.get('companyPhone', defaultValue: '')?.toString().trim() ?? '';
      final loginPhone =
          box.get('phone', defaultValue: '')?.toString().trim() ?? '';
      _phoneController.text =
          datum?.companyPhoneNumber ??
          (savedCompanyPhone != loginPhone ? savedCompanyPhone : '');
      _authorizedPersonNameController.text =
          datum?.authorizedPersonName ??
          box
              .get('companyAuthorizedPersonName', defaultValue: '')
              ?.toString() ??
          '';
      _authorizedMobileController.text =
          datum?.authorizedMobile ??
          box.get('companyAuthorizedMobile', defaultValue: '')?.toString() ??
          '';
      _aadhaarNumberController.text =
          datum?.aadhaarNumber ??
          box.get('companyAuthorizedAadhaar', defaultValue: '')?.toString() ??
          '';
      final savedDesignation =
          (datum?.designation ??
                  box.get('companyAuthorizedDesignation')?.toString() ??
                  '')
              .trim();
      if (savedDesignation.isNotEmpty) {
        final matchedDesignation = _designations.where(
          (d) => d.value.toLowerCase() == savedDesignation.toLowerCase(),
        );
        if (matchedDesignation.isNotEmpty) {
          _selectedDesignation = matchedDesignation.first.value;
        }
      }

      _gstController.text =
          datum?.gstNumber ?? box.get('companyGst', defaultValue: '');
      _panController.text =
          datum?.companyPanNumber ?? box.get('companyPan', defaultValue: '');
      _cinController.text =
          datum?.cinNumber ?? box.get('companyCin', defaultValue: '');
      if (datum?.isGstVerified == true) {
        _isGstVerified = true;
        _verifiedGst = _gstController.text.trim().toUpperCase();
      }
      if (datum?.isPanVerified == true) {
        _isPanVerified = true;
        _verifiedPan = _panController.text.trim().toUpperCase();
      }
      _addressController.text =
          datum?.registeredCorporateAddress ??
          box.get('companyAddress', defaultValue: '');
      _cityController.text =
          datum?.city ?? box.get('companyCity', defaultValue: '');
      _pincodeController.text =
          datum?.pincode ?? box.get('companyPincode', defaultValue: '');
      _websiteController.text =
          datum?.officialWebsite ?? box.get('companyWebsite', defaultValue: '');

      final savedType = datum?.companyType ?? box.get('companyType');
      if (savedType != null && _companyTypes.contains(savedType)) {
        _selectedCompanyType = savedType;
      }
      final savedState = datum?.state ?? box.get('companyState');
      if (savedState != null && _indianStates.contains(savedState)) {
        _selectedState = savedState;
        _stateController.text = savedState;
      }
    } else {
      // First time visiting company profile: Start with completely blank fields
      _companyNameController.text = '';
      _emailController.text = '';
      _phoneController.text = '';
      _authorizedPersonNameController.text = '';
      _authorizedMobileController.text = '';
      _aadhaarNumberController.text = '';
      _selectedDesignation = null;
      _gstController.text = '';
      _panController.text = '';
      _addressController.text = '';
      _cityController.text = '';
      _pincodeController.text = '';
      _websiteController.text = '';
      _selectedCompanyType = null;
      _selectedState = null;
    }

    // Added after prefill so loading saved values doesn't clear the badges
    _gstController.addListener(_onTaxIdEdited);
    _panController.addListener(_onTaxIdEdited);
  }

  @override
  void dispose() {
    _gstController.removeListener(_autoExtractPanFromGst);
    _gstController.removeListener(_onTaxIdEdited);
    _panController.removeListener(_onTaxIdEdited);
    _cinController.dispose();
    _panNameController.dispose();
    _companyNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _authorizedPersonNameController.dispose();
    _authorizedMobileController.dispose();
    _aadhaarNumberController.dispose();
    _gstController.dispose();
    _panController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    _websiteController.dispose();
    _razorpay.clear();
    super.dispose();
  }

  void _autoExtractPanFromGst() {
    final gst = _gstController.text.trim().toUpperCase();
    if (gst.length >= 12) {
      final possiblePan = gst.substring(2, 12);
      if (RegExp(r'^[A-Z]{5}\d{4}[A-Z]$').hasMatch(possiblePan)) {
        if (_panController.text.trim().isEmpty ||
            !RegExp(
              r'^[A-Z]{5}\d{4}[A-Z]$',
            ).hasMatch(_panController.text.trim().toUpperCase())) {
          _panController.text = possiblePan;
        }
      }
    }
  }

  /// Editing a verified GST / PAN number removes its "Verified" badge.
  void _onTaxIdEdited() {
    final gst = _gstController.text.trim().toUpperCase();
    final pan = _panController.text.trim().toUpperCase();
    final gstStillVerified = _isGstVerified && gst == _verifiedGst;
    final panStillVerified = _isPanVerified && pan == _verifiedPan;
    if (gstStillVerified != _isGstVerified ||
        panStillVerified != _isPanVerified) {
      setState(() {
        _isGstVerified = gstStillVerified;
        _isPanVerified = panStillVerified;
      });
    }
  }

  bool _checkKycConsent() {
    if (_kycConsentAccepted) return true;
    showErrorSnackBar(
      _isHindi
          ? 'सत्यापन के लिए पहले सहमति वाले बॉक्स पर टिक करें।'
          : 'Please tick the verification consent box first.',
      context,
    );
    return false;
  }

  /// Location for verify-gst: GPS if available, plus the address typed in
  /// the form. Missing values are simply left out of the request.
  Future<UserSubmittedLocation> _locationForGstVerification() async {
    double? latitude;
    double? longitude;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      latitude = pos.latitude;
      longitude = pos.longitude;
    } catch (_) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        latitude = last?.latitude;
        longitude = last?.longitude;
      } catch (_) {}
    }
    return UserSubmittedLocation(
      latitude: latitude,
      longitude: longitude,
      city: _cityController.text,
      state: _selectedState,
      pincode: _pincodeController.text,
    );
  }

  /// Step 1: POST /business/verify-gst, saves the returned sessionId.
  Future<void> _verifyGst() async {
    FocusScope.of(context).unfocus();
    final gst = _gstController.text.trim().toUpperCase();
    if (!_gstPattern.hasMatch(gst)) {
      showErrorSnackBar(
        _isHindi
            ? 'पहले मान्य GST नंबर दर्ज करें (उदा. 07ABCDE1234F1Z5)'
            : 'Enter a valid GST number first (e.g. 07ABCDE1234F1Z5)',
        context,
      );
      return;
    }
    if (!_checkKycConsent()) return;

    setState(() => _isVerifyingGst = true);
    try {
      final location = await _locationForGstVerification();
      final res = await ref
          .read(authServiceProvider)
          .verifyBusinessGstData(
            BusinessVerifyGstBodyModel(
              gstNumber: gst,
              sessionId: _verificationSessionId ?? '',
              languageCode: _isHindi ? 'hi' : 'en',
              userSubmittedLocation: location,
            ),
          );
      if (!mounted) return;
      if (res.sessionId != null) _verificationSessionId = res.sessionId;
      if (res.success && res.isGstVerified) {
        setState(() {
          _isGstVerified = true;
          _verifiedGst = gst;
        });
        showSuccessSnackBar(
          res.message ?? 'GST number verified successfully.',
          context,
        );
      } else {
        showErrorSnackBar(
          res.message ??
              (_isHindi ? 'GST सत्यापन विफल रहा।' : 'GST verification failed.'),
          context,
        );
      }
    } on DioException catch (e) {
      // The Dio interceptor already shows the server's error message
      log('[CompanyKYC] verify-gst failed: ${e.response?.data}');
    } catch (e) {
      log('[CompanyKYC] verify-gst error: $e');
      if (mounted) {
        showErrorSnackBar(
          _isHindi
              ? 'GST सत्यापन विफल रहा। कृपया फिर से प्रयास करें।'
              : 'GST verification failed. Please try again.',
          context,
        );
      }
    } finally {
      if (mounted) setState(() => _isVerifyingGst = false);
    }
  }

  /// Step 2: POST /business/verify-pan with the same sessionId.
  /// Asks for "Name as per PAN" and incorporation date first.
  Future<void> _verifyPan() async {
    FocusScope.of(context).unfocus();
    final pan = _panController.text.trim().toUpperCase();
    if (!_panPattern.hasMatch(pan)) {
      showErrorSnackBar(
        _isHindi
            ? 'पहले मान्य PAN नंबर दर्ज करें (उदा. ABCDE1234F)'
            : 'Enter a valid PAN number first (e.g. ABCDE1234F)',
        context,
      );
      return;
    }
    if (!_checkKycConsent()) return;

    if (_panNameController.text.trim().isEmpty) {
      _panNameController.text = _companyNameController.text.trim();
    }

    setState(() => _isVerifyingPan = true);
    try {
      final res = await ref
          .read(authServiceProvider)
          .verifyBusinessPanData(
            BusinessVerifyPanBodyModel(
              panNumber: pan,
              sessionId: _verificationSessionId ?? '',
              termsAccepted: true,
              consentAccepted: true,
            ),
          );
      if (!mounted) return;
      if (res.sessionId != null) _verificationSessionId = res.sessionId;
      if (res.success && res.isPanVerified) {
        setState(() {
          _isPanVerified = true;
          _verifiedPan = pan;
        });
        showSuccessSnackBar(
          res.message ?? 'PAN number verified successfully.',
          context,
        );
      } else {
        showErrorSnackBar(
          res.message ??
              (_isHindi ? 'PAN सत्यापन विफल रहा।' : 'PAN verification failed.'),
          context,
        );
      }
    } on DioException catch (e) {
      // The Dio interceptor already shows the server's error message
      log('[CompanyKYC] verify-pan failed: ${e.response?.data}');
    } catch (e) {
      log('[CompanyKYC] verify-pan error: $e');
      if (mounted) {
        showErrorSnackBar(
          _isHindi
              ? 'PAN सत्यापन विफल रहा। कृपया फिर से प्रयास करें।'
              : 'PAN verification failed. Please try again.',
          context,
        );
      }
    } finally {
      if (mounted) setState(() => _isVerifyingPan = false);
    }
  }

  static String _formatYmd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Bottom sheet asking "Name as per PAN" + incorporation date.
  /// Returns true when the user taps "Verify PAN" with both filled.
  Future<bool?> _askPanDetails(String pan) {
    String? errorText;
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final date = _incorporationDate;
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: Container(
                padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 18.h),
                decoration: BoxDecoration(
                  color: const Color(0xFF072420),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(20.r),
                  ),
                  border: const Border(
                    top: BorderSide(color: Color(0xFFD4AF37), width: 1.5),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isHindi
                            ? 'कंपनी PAN सत्यापित करें'
                            : 'Verify Company PAN',
                        style: TextStyle(
                          fontSize: 18.sp,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        'PAN: $pan',
                        style: TextStyle(
                          fontSize: 13.5.sp,
                          color: const Color(0xFFD4AF37),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 16.h),
                      _buildTextField(
                        controller: _panNameController,
                        label: _isHindi
                            ? 'PAN के अनुसार नाम *'
                            : 'Name as per PAN *',
                        hint: 'e.g., Acme Tech Private Limited',
                        validatorMsg: '',
                        icon: Icons.badge_outlined,
                        isRequired: false,
                      ),
                      SizedBox(height: 14.h),
                      InkWell(
                        borderRadius: BorderRadius.circular(14.r),
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: sheetContext,
                            initialDate: date ?? DateTime(2015, 1, 1),
                            firstDate: DateTime(1900),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null) {
                            setSheetState(() => _incorporationDate = picked);
                          }
                        },
                        child: Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(
                            horizontal: 14.w,
                            vertical: 16.h,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.calendar_month_outlined,
                                color: Colors.white60,
                                size: 22.sp,
                              ),
                              SizedBox(width: 10.w),
                              Expanded(
                                child: Text(
                                  date == null
                                      ? (_isHindi
                                            ? 'निगमन तिथि / जन्म तिथि *'
                                            : 'Incorporation Date / DOB *')
                                      : '${date.day.toString().padLeft(2, '0')}/'
                                            '${date.month.toString().padLeft(2, '0')}/'
                                            '${date.year}',
                                  style: TextStyle(
                                    color: date == null
                                        ? Colors.white60
                                        : Colors.white,
                                    fontSize: 14.5.sp,
                                    fontWeight: date == null
                                        ? FontWeight.w400
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (errorText != null) ...[
                        SizedBox(height: 10.h),
                        Text(
                          errorText!,
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12.5.sp,
                          ),
                        ),
                      ],
                      SizedBox(height: 18.h),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(sheetContext, false),
                            child: Text(
                              _isHindi ? 'रद्द करें' : 'Cancel',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 14.sp,
                              ),
                            ),
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFD4AF37),
                                foregroundColor: const Color(0xFF072420),
                                padding: EdgeInsets.symmetric(vertical: 13.h),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12.r),
                                ),
                              ),
                              onPressed: () {
                                if (_panNameController.text.trim().isEmpty) {
                                  setSheetState(
                                    () => errorText = _isHindi
                                        ? 'PAN के अनुसार नाम दर्ज करें।'
                                        : 'Enter the name as per PAN.',
                                  );
                                  return;
                                }
                                if (_incorporationDate == null) {
                                  setSheetState(
                                    () => errorText = _isHindi
                                        ? 'निगमन तिथि चुनें।'
                                        : 'Select the incorporation date.',
                                  );
                                  return;
                                }
                                Navigator.pop(sheetContext, true);
                              },
                              child: Text(
                                _isHindi ? 'PAN सत्यापित करें' : 'Verify PAN',
                                style: TextStyle(
                                  fontSize: 14.5.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _initRazorpay() {
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  void _saveProfile() async {
    if (!_agreePurposeLimitation ||
        !_agreeSurveillanceProhibition ||
        !_agreeDataErasure ||
        !_agreeNoEmploymentContract) {
      showErrorSnackBar(
        _isHindi
            ? 'कृपया आगे बढ़ने से पहले सभी 4 अनिवार्य वैधानिक समझौतों को स्वीकार करें।'
            : 'Please accept all 4 mandatory DPDPA statutory terms before proceeding.',
        context,
      );
      return;
    }

    if (_selectedCompanyType == null || _selectedCompanyType!.trim().isEmpty) {
      showErrorSnackBar(
        _isHindi
            ? 'कृपया कंपनी का प्रकार चुनें'
            : 'Please select company entity type',
        context,
      );
      return;
    }

    if (_selectedDesignation == null || _selectedDesignation!.trim().isEmpty) {
      showErrorSnackBar(
        _isHindi ? 'कृपया पद (Designation) चुनें' : 'Please select designation',
        context,
      );
      return;
    }

    if (_formKey.currentState!.validate()) {
      setState(() {
        _isLoading = true;
      });

      String? formattedWebsite;
      final rawWebsite = _websiteController.text.trim();
      if (rawWebsite.isNotEmpty) {
        formattedWebsite =
            (rawWebsite.startsWith('http://') ||
                rawWebsite.startsWith('https://'))
            ? rawWebsite
            : 'https://$rawWebsite';
      }

      final body = BusinessProfileBodyModel(
        registeredCompanyName: _companyNameController.text.trim(),
        companyType: _selectedCompanyType,
        companyEmail: _emailController.text.trim(),
        companyPhoneNumber: _phoneController.text.trim(),
        authorisedPersonName: _authorizedPersonNameController.text.trim(),
        authorisedPersonDesignation: _selectedDesignation,
        authorisedPersonMobile: _authorizedMobileController.text.trim(),
        aadhaarNumber: _selectedDesignation == 'employee'
            ? _aadhaarNumberController.text.trim()
            : null,
        gstNumber: _gstController.text.trim().toUpperCase(),
        companyPanNumber: _panController.text.trim().toUpperCase(),
        cinNumber: _shouldShowCin
            ? _cinController.text.trim().toUpperCase()
            : '',
        // Verified -> send the session so the profile saves as verified.
        // Not verified -> omit it; profile saves unverified ("pending").
        verificationSessionId: (_isGstVerified || _isPanVerified)
            ? _verificationSessionId
            : null,
        registeredCorporateAddress: _addressController.text.trim(),
        city: _cityController.text.trim(),
        state: _selectedState,
        pincode: _pincodeController.text.trim(),
        officialWebsite: formattedWebsite,
        purposeLimitation: _agreePurposeLimitation,
        locationTrackingBlindness: _agreeSurveillanceProhibition,
        applicantErasureMandate: _agreeDataErasure,
        noEmploymentRelationship: _agreeNoEmploymentContract,
      );

      try {
        // If opened from a personal User account, switch-role ONLY now at Submit/Pay time
        // so Back before submitting never creates an empty company account in DB.
        if (!_isCompanySession) {
          final switched = await RoleSwitchHelper.performSilentRoleSwitch(
            ref: ref,
            targetRole: 'company',
            isHindi: _isHindi,
          );
          if (switched == null || !mounted) {
            return;
          }
        }

        // Step 1: Payment first if not yet paid (skip payment if already paid or editing)
        if (!_isPaymentAlreadyCompleted && !_isEditMode) {
          _pendingProfileBody = body;
          await _startCompanyProfilePayment();
          return;
        }

        // Already paid (e.g., retry after GST/PAN error or edit): Step 2 -> Step 3 directly
        await _verifyGstAndPanAndSubmitProfile(body);
      } catch (e) {
        if (!mounted) return;
        log(e.toString());
      } finally {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    }
  }

  /// Step 2 (verify-gst -> verify-pan) followed by Step 3 (POST/PATCH profile).
  /// Called after payment succeeds, or directly when payment was already completed.
  Future<void> _verifyGstAndPanAndSubmitProfile(
    BusinessProfileBodyModel baseBody,
  ) async {
    final authService = ref.read(authServiceProvider);
    final gst = _gstController.text.trim().toUpperCase();
    final pan = _panController.text.trim().toUpperCase();

    // Step 2a: Verify GST
    if (!_isGstVerified ||
        _verifiedGst != gst ||
        _verificationSessionId == null ||
        _verificationSessionId!.isEmpty) {
      try {
        final location = await _locationForGstVerification();
        final gstRes = await authService.verifyBusinessGstData(
          BusinessVerifyGstBodyModel(
            gstNumber: gst,
            sessionId: _verificationSessionId ?? '',
            termsAccepted: true,
            consentAccepted: true,
            languageCode: _isHindi ? 'hi' : 'en',
            userSubmittedLocation: location,
          ),
        );
        if (!mounted) return;
        if (gstRes.sessionId != null && gstRes.sessionId!.isNotEmpty) {
          _verificationSessionId = gstRes.sessionId;
        }
        if (gstRes.success && gstRes.isGstVerified) {
          setState(() {
            _isGstVerified = true;
            _verifiedGst = gst;
          });
        } else {
          showErrorSnackBar(
            gstRes.message ??
                (_isHindi
                    ? 'GST सत्यापन विफल रहा। कृपया सही GST दर्ज करें।'
                    : 'GST verification failed. Please check your GST number.'),
            context,
          );
          return;
        }
      } on DioException catch (e) {
        log('[CompanyKYC] Step 2a verify-gst failed: ${e.response?.data}');
        if (!mounted) return;
        final msg = e.response?.data is Map
            ? e.response?.data['message']?.toString()
            : null;
        if (msg != null && msg.isNotEmpty) {
          showErrorSnackBar(msg, context);
        }
        return;
      }
    }

    // Step 2b: Verify PAN (no DOB / nameAsPerPan needed)
    if (!_isPanVerified || _verifiedPan != pan) {
      try {
        final panRes = await authService.verifyBusinessPanData(
          BusinessVerifyPanBodyModel(
            panNumber: pan,
            sessionId: _verificationSessionId ?? '',
            termsAccepted: true,
            consentAccepted: true,
          ),
        );
        if (!mounted) return;
        if (panRes.sessionId != null && panRes.sessionId!.isNotEmpty) {
          _verificationSessionId = panRes.sessionId;
        }
        if (panRes.success && panRes.isPanVerified) {
          setState(() {
            _isPanVerified = true;
            _verifiedPan = pan;
          });
        } else {
          showErrorSnackBar(
            panRes.message ??
                (_isHindi
                    ? 'PAN सत्यापन विफल रहा। कृपया सही PAN दर्ज करें।'
                    : 'PAN verification failed. Please check your PAN number.'),
            context,
          );
          return;
        }
      } on DioException catch (e) {
        log('[CompanyKYC] Step 2b verify-pan failed: ${e.response?.data}');
        if (!mounted) return;
        final msg = e.response?.data is Map
            ? e.response?.data['message']?.toString()
            : null;
        if (msg != null && msg.isNotEmpty) {
          showErrorSnackBar(msg, context);
        }
        return;
      }
    }

    // Step 2c: Employee DigiLocker Aadhaar Verification (only when designation == 'employee')
    if (_selectedDesignation == 'employee' && !_isAadhaarVerified) {
      try {
        final initRes = await authService.initBusinessAadhaarVerify(
          sessionId: _verificationSessionId,
        );
        if (!mounted) return;

        _aadhaarSessionId =
            initRes['sessionId']?.toString() ?? _aadhaarSessionId;
        _aadhaarTransactionId =
            initRes['transactionId']?.toString() ?? _aadhaarTransactionId;

        if (initRes['isAadhaarVerified'] == true) {
          setState(() => _isAadhaarVerified = true);
        } else {
          final kycUrl =
              (initRes['redirectUrl'] ?? initRes['kycUrl'])?.toString() ?? '';
          if (kycUrl.isEmpty) {
            showErrorSnackBar(
              initRes['message']?.toString() ??
                  (_isHindi
                      ? 'DigiLocker लिंक प्राप्त नहीं हो सका।'
                      : 'Could not initialize DigiLocker verification.'),
              context,
            );
            return;
          }

          final completedWebView = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => _DigiLockerAadhaarWebViewPage(
                url: kycUrl,
                isHindi: _isHindi,
              ),
            ),
          );
          if (!mounted) return;
          if (completedWebView != true) {
            showErrorSnackBar(
              _isHindi
                  ? 'आगे बढ़ने के लिए कृपया DigiLocker आधार सत्यापन पूरा करें।'
                  : 'Please complete DigiLocker Aadhaar verification to continue.',
              context,
            );
            return;
          }

          // Fetch verification status using same sessionId/transactionId (max 3 attempts)
          bool aadhaarVerified = false;
          String? lastFetchError;
          for (int attempt = 1; attempt <= 3; attempt++) {
            try {
              final fetchRes = await authService.fetchBusinessAadhaarVerify(
                sessionId: _aadhaarSessionId,
                transactionId: _aadhaarTransactionId,
              );
              if (!mounted) return;
              if (fetchRes['isAadhaarVerified'] == true) {
                aadhaarVerified = true;
                break;
              }
              lastFetchError = fetchRes['message']?.toString();
            } on DioException catch (e) {
              lastFetchError = e.response?.data is Map
                  ? e.response?.data['message']?.toString()
                  : null;
            }
            if (attempt < 3) {
              await Future.delayed(const Duration(seconds: 2));
            }
          }

          if (!aadhaarVerified) {
            showErrorSnackBar(
              (lastFetchError != null && lastFetchError.isNotEmpty)
                  ? lastFetchError
                  : (_isHindi
                        ? 'आधार सत्यापन विफल रहा। कृपया पुनः प्रयास करें।'
                        : 'Aadhaar verification failed. Please try again.'),
              context,
            );
            return;
          }

          setState(() => _isAadhaarVerified = true);
        }
      } on DioException catch (e) {
        log('[CompanyKYC] Step 2c verify-aadhaar failed: ${e.response?.data}');
        if (!mounted) return;
        final msg = e.response?.data is Map
            ? e.response?.data['message']?.toString()
            : null;
        if (msg != null && msg.isNotEmpty) {
          showErrorSnackBar(msg, context);
        }
        return;
      }
    }

    // Step 3: Submit Company Profile with verificationSessionId
    final bodyWithSession = BusinessProfileBodyModel(
      registeredCompanyName: baseBody.registeredCompanyName,
      companyType: baseBody.companyType,
      companyEmail: baseBody.companyEmail,
      companyPhoneNumber: baseBody.companyPhoneNumber,
      authorisedPersonName: baseBody.authorisedPersonName,
      authorisedPersonDesignation: baseBody.authorisedPersonDesignation,
      authorisedPersonMobile: baseBody.authorisedPersonMobile,
      aadhaarNumber: baseBody.aadhaarNumber,
      gstNumber: baseBody.gstNumber,
      companyPanNumber: baseBody.companyPanNumber,
      cinNumber: baseBody.cinNumber,
      verificationSessionId: _verificationSessionId,
      registeredCorporateAddress: baseBody.registeredCorporateAddress,
      city: baseBody.city,
      state: baseBody.state,
      pincode: baseBody.pincode,
      officialWebsite: baseBody.officialWebsite,
      purposeLimitation: baseBody.purposeLimitation,
      locationTrackingBlindness: baseBody.locationTrackingBlindness,
      applicantErasureMandate: baseBody.applicantErasureMandate,
      noEmploymentRelationship: baseBody.noEmploymentRelationship,
    );

    final isEditMode = _isEditMode;
    try {
      BusinessProfileResModel response;
      if (isEditMode) {
        try {
          response = await authService.updateBusinessProfileData(
            bodyWithSession,
          );
          if (response.message?.toLowerCase().contains(
                    'submit a profile first',
                  ) ==
                  true ||
              response.message?.toLowerCase().contains('not found') == true) {
            response = await authService.saveBusinessProfileData(
              bodyWithSession,
            );
          }
        } on DioException catch (dioErr) {
          final msg = dioErr.response?.data?['message']?.toString() ?? '';
          if (dioErr.response?.statusCode == 404 ||
              msg.toLowerCase().contains('submit a profile first')) {
            response = await authService.saveBusinessProfileData(
              bodyWithSession,
            );
          } else {
            rethrow;
          }
        }
      } else {
        response = await authService.saveBusinessProfileData(bodyWithSession);
      }

      if (!mounted) return;
      if (response.success == false) {
        showErrorSnackBar(
          response.message ?? 'Failed to submit profile',
          context,
        );
        return;
      }

      await _handleSuccessfulSubmission(response.message, isEditMode);
    } on DioException catch (dioErr) {
      if (!mounted) return;
      final resData = dioErr.response?.data;
      final msg =
          (resData is Map ? resData['message']?.toString() : null) ??
          dioErr.message;
      showErrorSnackBar(msg ?? 'Failed to submit profile', context);
    }
  }

  /// On Android with Play Billing on, Google first asks the user to pick
  /// Google Play or Razorpay. Otherwise (iOS, or Play Billing still off)
  /// Razorpay opens directly, as before.
  Future<void> _startCompanyProfilePayment() async {
    _externalTransactionToken = null;
    if (!PlayBillingService.isActive) {
      await _startRazorpayCheckout();
      return;
    }

    setState(() {
      _isLoading = true;
    });
    final outcome = await PlayBillingService.instance.buy(
      PlayBillingService.companyProfileProductId,
    );
    if (!mounted) return;

    switch (outcome) {
      case PlayBillingPurchased():
        await _verifyGooglePlayPurchaseAndResubmitProfile(outcome);
      case PlayBillingAlternativeChosen():
        _externalTransactionToken = outcome.externalTransactionToken;
        await _startRazorpayCheckout();
      case PlayBillingPending():
        setState(() => _isLoading = false);
        showErrorSnackBar(
          _isHindi
              ? 'भुगतान अभी प्रोसेस हो रहा है। पूरा होने के बाद फिर से सबमिट दबाएं।'
              : 'Payment is still processing. Once it completes, tap Submit again.',
          context,
        );
      case PlayBillingCancelled():
        setState(() => _isLoading = false);
        showErrorSnackBar(
          _isHindi ? 'भुगतान रद्द किया गया।' : 'Payment cancelled.',
          context,
        );
      case PlayBillingFailed():
        log('[Payment] Google Play billing failed: ${outcome.message}');
        setState(() => _isLoading = false);
        showErrorSnackBar(
          _isHindi
              ? 'भुगतान शुरू नहीं हो सका: ${outcome.message}'
              : 'Could not start payment: ${outcome.message}',
          context,
        );
    }
  }

  Future<void> _verifyGooglePlayPurchaseAndResubmitProfile(
    PlayBillingPurchased purchase,
  ) async {
    setState(() {
      _isLoading = true;
    });
    try {
      final verifyRes = await ref
          .read(authServiceProvider)
          .verifyGooglePlayPurchase(
            productId: purchase.productId,
            purchaseToken: purchase.purchaseToken,
            orderId: purchase.orderId,
          );
      if (verifyRes.isCompanyPaymentCompleted != true) {
        throw Exception(verifyRes.message ?? 'Payment verification failed');
      }
      await PlayBillingService.instance.consume(purchase.purchase);
      await _onCompanyPaymentVerified();
    } catch (e) {
      // The purchase stays unconsumed, so tapping Submit again retries the
      // verification without charging the user twice.
      log('[Payment] Google Play verification failed: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        showErrorSnackBar(
          _isHindi
              ? 'भुगतान की पुष्टि नहीं हो सकी। कृपया फिर से सबमिट दबाएं।'
              : 'Could not confirm the payment. Please tap Submit again.',
          context,
        );
      }
    }
  }

  /// Marks the company as paid, then runs GST/PAN checks and submits the
  /// profile that was waiting for payment.
  Future<void> _onCompanyPaymentVerified() async {
    final box = Hive.box('userdata');
    await box.put('isCompanyPaymentCompleted', true);
    await box.put('isPaymentPending', false);

    // Step 2 (verify-gst -> verify-pan) & Step 3 (POST/PATCH profile)
    if (_pendingProfileBody != null) {
      await _verifyGstAndPanAndSubmitProfile(_pendingProfileBody!);
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _startRazorpayCheckout() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final authService = ref.read(authServiceProvider);

      // Step 2: POST /api/v1/payment/create-order
      final orderRes = await authService.createPaymentOrder(
        amount: 250,
        planName: "Company Profile",
      );

      final orderData = orderRes.order ?? orderRes.data;
      final orderId = orderData?.id;
      final orderKey = orderData?.key;
      final num orderAmount = orderData?.amount ?? 250;

      if (orderId == null || orderId.isEmpty) {
        throw Exception(orderRes.message ?? 'Failed to generate order ID');
      }

      _currentOrderId = orderId;

      final effectiveKey =
          (orderKey != null &&
              orderKey.isNotEmpty &&
              !orderKey.contains('mock') &&
              !orderKey.contains('placeholder'))
          ? orderKey
          : 'rzp_test_TwT72AQ3m2g8Kv';

      final int amountInPaise = (orderAmount >= 100)
          ? orderAmount.toInt()
          : (orderAmount * 100).toInt();

      final effectiveEmail = _emailController.text.trim().isNotEmpty
          ? _emailController.text.trim()
          : (Hive.isBoxOpen('userdata')
                ? Hive.box('userdata').get('email')?.toString() ?? ''
                : '');
      final effectivePhone = _phoneController.text.trim().isNotEmpty
          ? _phoneController.text.trim()
          : (Hive.isBoxOpen('userdata')
                ? Hive.box('userdata').get('phone')?.toString() ?? ''
                : '');

      final options = {
        'key': effectiveKey,
        'amount': amountInPaise,
        'name': 'Track Loved Ones',
        'order_id': orderId,
        'description':
            'Company Profile (₹${(amountInPaise / 100).toStringAsFixed(0)})',
        'timeout': 300,
        'prefill': {
          if (effectivePhone.isNotEmpty) 'contact': effectivePhone,
          if (effectiveEmail.isNotEmpty) 'email': effectiveEmail,
        },
        'external': {
          'wallets': ['paytm'],
        },
        'theme': {'color': '#0F3D38'},
      };

      setState(() {
        _isLoading = false;
      });

      // Step 3: Open Razorpay checkout
      _razorpay.open(options);
    } catch (e) {
      log('[Payment] Order creation failed: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handlePaymentSuccess(PaymentSuccessResponse response) async {
    log(
      '[Payment] Razorpay Success: orderId=${response.orderId}, paymentId=${response.paymentId}',
    );
    await _verifyPaymentAndResubmitProfile(
      orderId: response.orderId ?? _currentOrderId ?? '',
      paymentId: response.paymentId ?? '',
      signature: response.signature ?? '',
    );
  }

  Future<void> _verifyPaymentAndResubmitProfile({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
    });

    try {
      final authService = ref.read(authServiceProvider);

      // Step 4: POST /api/v1/payment/verify
      final verifyRes = await authService.verifyPayment(
        razorpayOrderId: orderId,
        razorpayPaymentId: paymentId,
        razorpaySignature: signature,
        externalTransactionToken: _externalTransactionToken,
      );

      if (verifyRes.isCompanyPaymentCompleted == true ||
          verifyRes.success == true) {
        _externalTransactionToken = null;
        await _onCompanyPaymentVerified();
      } else {
        throw Exception(verifyRes.message ?? 'Payment verification failed');
      }
    } catch (e) {
      log('[Payment] Verification or resubmission failed: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleSuccessfulSubmission(
    String? serverMessage,
    bool isEditMode,
  ) async {
    // Persist locally in Hive
    final box = Hive.box('userdata');
    await box.put('isCompanyProfileComplete', true);
    await box.put('companyName', _companyNameController.text.trim());
    await box.put('companyEmail', _emailController.text.trim());
    await box.put('companyPhone', _phoneController.text.trim());
    await box.put(
      'companyAuthorizedPersonName',
      _authorizedPersonNameController.text.trim(),
    );
    await box.put('companyAuthorizedDesignation', _selectedDesignation ?? '');
    await box.put(
      'companyAuthorizedMobile',
      _authorizedMobileController.text.trim(),
    );
    await box.put(
      'companyAuthorizedAadhaar',
      _selectedDesignation == 'employee'
          ? _aadhaarNumberController.text.trim()
          : '',
    );
    await box.put('companyType', _selectedCompanyType);
    await box.put('companyGst', _gstController.text.trim().toUpperCase());
    await box.put('companyPan', _panController.text.trim().toUpperCase());
    await box.put('companyCin', _cinController.text.trim().toUpperCase());
    await box.put('companyAddress', _addressController.text.trim());
    await box.put('companyCity', _cityController.text.trim());
    await box.put('companyState', _selectedState ?? '');
    await box.put('companyPincode', _pincodeController.text.trim());
    await box.put('companyWebsite', _websiteController.text.trim());
    ref.invalidate(getBussinessProfileProvider);

    if (!mounted) return;

    showSuccessSnackBar(
      serverMessage ??
          (_isHindi
              ? (isEditMode
                    ? 'आपकी कंपनी का प्रोफ़ाइल विवरण सफलतापूर्वक अपडेट कर दिया गया है।'
                    : 'आपकी कंपनी का प्रोफ़ाइल और KYC विवरण व्यवस्थापक के अनुमोदन के लिए सफलतापूर्वक सबमिट कर दिया गया है।')
              : (isEditMode
                    ? 'Your company profile details have been successfully updated.'
                    : 'Business profile submitted for admin approval.')),
      context,
    );

    if (widget.fromUserOpportunityPopup) {
      final nav = Navigator.of(context);
      nav.pushAndRemoveUntil(
        CupertinoPageRoute(builder: (_) => const DynamicDashboardScreen()),
        (_) => false,
      );
      nav.push(
        CupertinoPageRoute(
          builder: (_) => widget.isJobPosting
              ? const PostJobOpportunitiesScreen()
              : const PostBusinessOpportunitiesScreen(),
        ),
      );
      return;
    }

    if (Navigator.canPop(context)) {
      Navigator.pop(context, true);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => const PostJobOpportunitiesScreen(),
        ),
      );
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    log('[Payment] Razorpay error: ${response.code} - ${response.message}');
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
      showErrorSnackBar(
        _isHindi
            ? 'भुगतान रद्द या विफल हुआ: ${response.message ?? ''}'
            : 'Payment cancelled or failed: ${response.message ?? ''}',
        context,
      );
    }
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    log('[Payment] External wallet: ${response.walletName}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F3D38),
      key: _scaffoldKey,
      drawer: AppDrawer(isHindi: _isHindi),
      appBar: AppBarScreen(
        titleEn: _isEditMode ? 'Edit Company Profile' : 'Company Profile & KYC',
        titleHi: _isEditMode
            ? 'कंपनी प्रोफ़ाइल संपादित करें'
            : 'कंपनी प्रोफ़ाइल और केवाईसी',
        isHindi: _isHindi,
        notificationCount: 2,
        onLanguageChanged: (value) {
          setState(() {
            _isHindi = value;
          });
        },
        onNotificationPressed: () {
          Navigator.push(
            context,
            CupertinoPageRoute(builder: (context) => NotificationScreen()),
          );
        },
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: Container(
          width: double.infinity,
          height: double.infinity,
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
                padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 480.w),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Verification Info Banner Card
                        Container(
                          padding: EdgeInsets.all(14.r),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(
                              color: const Color(
                                0xFFC5A038,
                              ).withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.verified_user_outlined,
                                color: const Color(0xFFD4AF37),
                                size: 24.sp,
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: Text(
                                  _isHindi
                                      ? 'कॉर्पोरेट सत्यापन: अवसर या नौकरी पोस्ट करने के लिए अपनी कंपनी का विवरण और वैध GST/PAN भरना अनिवार्य है।'
                                      : 'Corporate KYC: Complete your company profile with valid GST/PAN to enable job & opportunity postings.',
                                  style: TextStyle(
                                    fontSize: 12.5.sp,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.9),
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 24.h),
                        Text(
                          _isHindi
                              ? 'कॉर्पोरेट पहचान स्थापित करें'
                              : 'Establish Corporate Identity',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24.sp,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                        SizedBox(height: 6.h),
                        Text(
                          _isHindi
                              ? 'यह प्रोफ़ाइल संगठन सत्यापन और व्यावसायिक अनुपालन के लिए आवश्यक है।'
                              : 'This profile is strictly for organization verification and compliance.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14.sp,
                            color: Colors.white70,
                          ),
                        ),
                        SizedBox(height: 20.h),

                        // Section 1: Organization Details
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _sectionHeader(
                            _isHindi
                                ? '1. संगठन की जानकारी'
                                : '1. Organization Details',
                          ),
                        ),
                        SizedBox(height: 12.h),
                        _buildTextField(
                          controller: _companyNameController,
                          label: _isHindi
                              ? 'पंजीकृत कंपनी का नाम *'
                              : 'Registered Company Name *',
                          hint: 'e.g., SwiftLogistics India Pvt Ltd',
                          validatorMsg: _isHindi
                              ? 'कृपया कंपनी का नाम दर्ज करें'
                              : 'Enter registered company name',
                          icon: Icons.business,
                        ),
                        SizedBox(height: 14.h),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedCompanyType,
                          dropdownColor: const Color(0xFF072420),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5.sp,
                            fontWeight: FontWeight.w500,
                          ),
                          iconEnabledColor: const Color(0xFFD4AF37),
                          hint: Text(
                            _isHindi
                                ? 'कंपनी का प्रकार चुनें *'
                                : 'Select Company Entity Type *',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: 12.5.sp,
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'कृपया कंपनी का प्रकार चुनें'
                                  : 'Please select company entity type';
                            }
                            return null;
                          },
                          decoration: InputDecoration(
                            labelText: _isHindi
                                ? 'कंपनी का प्रकार *'
                                : 'Company Entity Type *',
                            labelStyle: TextStyle(
                              color: Colors.white60,
                              fontSize: 14.5.sp,
                            ),
                            prefixIcon: Padding(
                              padding: EdgeInsets.only(left: 14.w, right: 8.w),
                              child: Icon(
                                Icons.apartment_outlined,
                                color: Colors.white60,
                                size: 22.sp,
                              ),
                            ),
                            prefixIconConstraints: BoxConstraints(
                              minWidth: 44.w,
                              minHeight: 46.h,
                            ),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.05),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16.w,
                              vertical: 16.h,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: const BorderSide(
                                color: Colors.white24,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: const BorderSide(
                                color: Colors.white24,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: const BorderSide(
                                color: Color(0xFFC5A038),
                                width: 1.5,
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
                          items: _companyTypes.map((String type) {
                            return DropdownMenuItem<String>(
                              value: type,
                              child: Text(
                                type,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5.sp,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() {
                              _selectedCompanyType = val;
                              if (!_shouldShowCin) {
                                _cinController.clear();
                              }
                            });
                          },
                        ),
                        SizedBox(height: 14.h),

                        // Company Email Field
                        _buildTextField(
                          controller: _emailController,
                          label: _isHindi
                              ? 'कंपनी आधिकारिक ईमेल *'
                              : 'Company Official Email *',
                          hint: 'e.g., info@company.com',
                          validatorMsg: _isHindi
                              ? 'कृपया मान्य ईमेल पता दर्ज करें'
                              : 'Enter valid official email address',
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          customValidator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'कृपया कंपनी ईमेल दर्ज करें'
                                  : 'Please enter company email';
                            }
                            if (!RegExp(
                              r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                            ).hasMatch(val.trim())) {
                              return _isHindi
                                  ? 'कृपया एक मान्य ईमेल दर्ज करें'
                                  : 'Please enter a valid email address';
                            }
                            return null;
                          },
                        ),
                        SizedBox(height: 14.h),

                        // Company Admin Contact Number Field
                        _buildTextField(
                          controller: _phoneController,
                          label: _isHindi
                              ? 'कंपनी संपर्क नंबर *'
                              : 'Company Contact Number *',
                          hint: 'e.g., 9876543210',
                          validatorMsg: _isHindi
                              ? 'कृपया मान्य 10 अंकों का संपर्क नंबर दर्ज करें'
                              : 'Enter valid 10-digit contact number',
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          customValidator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'कृपया कंपनी एडमिन संपर्क नंबर दर्ज करें'
                                  : 'Please enter admin contact number';
                            }
                            if (val.trim().length != 10 ||
                                !RegExp(r'^[0-9]+$').hasMatch(val.trim())) {
                              return _isHindi
                                  ? 'कृपया 10 अंकों का मान्य फ़ोन नंबर दर्ज करें'
                                  : 'Please enter a valid 10-digit phone number';
                            }
                            return null;
                          },
                        ),
                        SizedBox(height: 18.h),

                        // Authorize Detail Subsection
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _sectionHeader(
                            _isHindi
                                ? 'अधिकृत व्यक्ति का विवरण'
                                : 'Authorize Detail',
                          ),
                        ),
                        SizedBox(height: 12.h),

                        // Authorised Person Name
                        _buildTextField(
                          controller: _authorizedPersonNameController,
                          label: _isHindi
                              ? 'अधिकृत व्यक्ति का नाम *'
                              : 'Authorised Person Name *',
                          hint: 'e.g., Rahul Sharma',
                          validatorMsg: _isHindi
                              ? 'कृपया अधिकृत व्यक्ति का नाम दर्ज करें'
                              : 'Please enter authorised person name',
                          icon: Icons.person_outline,
                        ),
                        SizedBox(height: 14.h),

                        // Designation Dropdown
                        DropdownButtonFormField<String>(
                          initialValue: _selectedDesignation,
                          dropdownColor: const Color(0xFF072420),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5.sp,
                            fontWeight: FontWeight.w500,
                          ),
                          iconEnabledColor: const Color(0xFFD4AF37),
                          hint: Text(
                            _isHindi ? 'पद चुनें *' : 'Select Designation *',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: 12.5.sp,
                            ),
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'कृपया पद चुनें'
                                  : 'Please select designation';
                            }
                            return null;
                          },
                          decoration: _buildDropdownDecoration(
                            label: _isHindi ? 'पद *' : 'Designation *',
                            icon: Icons.badge_outlined,
                          ),
                          items: _designations.map((item) {
                            return DropdownMenuItem<String>(
                              value: item.value,
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5.sp,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() {
                              _selectedDesignation = val;
                              if (val != 'employee') {
                                _aadhaarNumberController.clear();
                              }
                            });
                          },
                        ),
                        SizedBox(height: 14.h),

                        // Mobile Number
                        _buildTextField(
                          controller: _authorizedMobileController,
                          label: _isHindi ? 'मोबाइल नंबर *' : 'Mobile Number *',
                          hint: 'e.g., 9876543210',
                          validatorMsg: _isHindi
                              ? 'कृपया मान्य 10 अंकों का मोबाइल नंबर दर्ज करें'
                              : 'Enter valid 10-digit mobile number',
                          icon: Icons.phone_android_outlined,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          customValidator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'कृपया मोबाइल नंबर दर्ज करें'
                                  : 'Please enter mobile number';
                            }
                            if (val.trim().length != 10 ||
                                !RegExp(r'^[0-9]+$').hasMatch(val.trim())) {
                              return _isHindi
                                  ? 'कृपया 10 अंकों का मान्य मोबाइल नंबर दर्ज करें'
                                  : 'Please enter a valid 10-digit mobile number';
                            }
                            return null;
                          },
                        ),

                        // Aadhaar Verification field only when Designation == employee
                        if (_selectedDesignation == 'employee') ...[
                          SizedBox(height: 14.h),
                          _buildTextField(
                            controller: _aadhaarNumberController,
                            label: _isHindi
                                ? 'आधार सत्यापन नंबर *'
                                : 'Aadhaar Verification Number *',
                            hint: 'e.g., 123456789012',
                            validatorMsg: _isHindi
                                ? 'कृपया 12 अंकों का आधार नंबर दर्ज करें'
                                : 'Please enter 12-digit Aadhaar number',
                            icon: Icons.fingerprint_rounded,
                            keyboardType: TextInputType.number,
                            maxLength: 12,
                            customValidator: (val) {
                              if (_selectedDesignation != 'employee') {
                                return null;
                              }
                              if (val == null || val.trim().isEmpty) {
                                return _isHindi
                                    ? 'कृपया आधार नंबर दर्ज करें'
                                    : 'Please enter Aadhaar number for verification';
                              }
                              if (!RegExp(r'^\d{12}$').hasMatch(val.trim())) {
                                return _isHindi
                                    ? 'कृपया मान्य 12 अंकों का आधार नंबर दर्ज करें'
                                    : 'Please enter a valid 12-digit Aadhaar number';
                              }
                              return null;
                            },
                          ),
                        ],
                        SizedBox(height: 18.h),
                        // Section 2: Legal & Tax Verification (KYC)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _sectionHeader(
                            _isHindi
                                ? '2. कानूनी और कर सत्यापन (KYC)'
                                : '2. Legal & Tax Verification (KYC)',
                          ),
                        ),
                        SizedBox(height: 12.h),
                        // GST (full width) + optional "Verify GST"
                        _buildTextField(
                          controller: _gstController,
                          label: _isHindi ? 'जीएसटी नंबर *' : 'GST Number *',
                          hint: '07ABCDE1234F1Z5',
                          validatorMsg: _isHindi
                              ? 'जीएसटी नंबर दर्ज करें'
                              : 'Enter GST number',
                          icon: Icons.verified_outlined,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 15,
                          customValidator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'जीएसटी नंबर दर्ज करें'
                                  : 'Enter GST number';
                            }
                            if (!_gstPattern.hasMatch(
                              val.trim().toUpperCase(),
                            )) {
                              return _isHindi
                                  ? 'अमान्य GST (उदा. 07ABCDE1234F1Z5, 14वां Z)'
                                  : 'Invalid GST (e.g. 07ABCDE1234F1Z5, 14th Z)';
                            }
                            return null;
                          },
                        ),
                        _buildVerifyStatusRow(
                          isVerified: _isGstVerified,
                          isBusy: _isVerifyingGst,
                          verifiedLabel: _isHindi
                              ? 'GST सत्यापित'
                              : 'GST Verified',
                          verifyLabel: _isHindi
                              ? 'GST सत्यापित करें'
                              : 'Verify GST',
                          onVerify: _verifyGst,
                        ),
                        SizedBox(height: 14.h),

                        // PAN (full width) + optional "Verify PAN"
                        _buildTextField(
                          controller: _panController,
                          label: _isHindi ? 'कंपनी पैन *' : 'Company PAN *',
                          hint: 'ABCDE1234F',
                          validatorMsg: _isHindi
                              ? 'पैन नंबर दर्ज करें'
                              : 'Enter PAN number',
                          icon: Icons.badge_outlined,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 10,
                          customValidator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'पैन नंबर दर्ज करें'
                                  : 'Enter PAN number';
                            }
                            if (!_panPattern.hasMatch(
                              val.trim().toUpperCase(),
                            )) {
                              return _isHindi
                                  ? 'अमान्य पैन (प्रारूप: 5 अक्षर, 4 अंक, 1 अक्षर उदा. ABCDE1234F)'
                                  : 'Invalid PAN (Format: 5 letters, 4 digits, 1 letter e.g. ABCDE1234F)';
                            }
                            return null;
                          },
                        ),
                        _buildVerifyStatusRow(
                          isVerified: _isPanVerified,
                          isBusy: _isVerifyingPan,
                          verifiedLabel: _isHindi
                              ? 'PAN सत्यापित'
                              : 'PAN Verified',
                          verifyLabel: _isHindi
                              ? 'PAN सत्यापित करें'
                              : 'Verify PAN',
                          onVerify: _verifyPan,
                        ),
                        SizedBox(height: 14.h),

                        // CIN (optional, hidden for Proprietorship & Partnership)
                        if (_shouldShowCin) ...[
                          _buildTextField(
                            controller: _cinController,
                            label: _isHindi
                                ? 'CIN नंबर (वैकल्पिक)'
                                : 'CIN Number (Optional)',
                            hint: 'U72900MH2018PTC123456',
                            validatorMsg: '',
                            icon: Icons.numbers_rounded,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 21,
                            isRequired: false,
                            customValidator: (val) {
                              final clean = val?.trim().toUpperCase() ?? '';
                              if (clean.isEmpty) return null;
                              if (!RegExp(
                                r'^[LU]\d{5}[A-Z]{2}\d{4}[A-Z]{3}\d{6}$',
                              ).hasMatch(clean)) {
                                return _isHindi
                                    ? 'अमान्य CIN (21 अक्षर, उदा. U72900MH2018PTC123456)'
                                    : 'Invalid CIN (21 characters, e.g. U72900MH2018PTC123456)';
                              }
                              return null;
                            },
                          ),
                          SizedBox(height: 12.h),
                        ],
                        _buildKycConsentTile(),
                        SizedBox(height: 24.h),
                        // Section 3: Address & Web Presence
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _sectionHeader(
                            _isHindi
                                ? '3. पंजीकृत पता और वेब उपस्थिति'
                                : '3. Corporate Address & Web Presence',
                          ),
                        ),
                        SizedBox(height: 12.h),
                        _buildTextField(
                          controller: _addressController,
                          label: _isHindi
                              ? 'पंजीकृत कॉर्पोरेट पता (भवन / सड़क / परिसर) *'
                              : 'Registered Corporate Address (Premises / Street) *',
                          hint: _isHindi
                              ? 'उदा. 212, BB Tower, सेक्टर 62'
                              : 'e.g., 212, BB Tower, Sector 62',
                          validatorMsg: _isHindi
                              ? 'कृपया पता दर्ज करें'
                              : 'Enter registered address',
                          icon: Icons.location_on_outlined,
                          maxLines: 2,
                        ),
                        SizedBox(height: 14.h),
                        TextFormField(
                          controller: _stateController,
                          readOnly: true,
                          onTap: _showStateSearchPicker,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5.sp,
                            fontWeight: FontWeight.w500,
                          ),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          decoration: InputDecoration(
                            labelText: _isHindi ? 'राज्य *' : 'State *',
                            labelStyle: TextStyle(
                              color: Colors.white60,
                              fontSize: 14.5.sp,
                            ),
                            hintText: _isHindi
                                ? 'राज्य चुनें (खोजने के लिए टैप करें)'
                                : 'Select State (Tap to search)',
                            hintStyle: TextStyle(
                              color: Colors.white38,
                              fontSize: 12.5.sp,
                            ),
                            prefixIcon: Padding(
                              padding: EdgeInsets.only(left: 14.w, right: 8.w),
                              child: Icon(
                                Icons.map_outlined,
                                color: Colors.white60,
                                size: 22.sp,
                              ),
                            ),
                            prefixIconConstraints: BoxConstraints(
                              minWidth: 44.w,
                              minHeight: 46.h,
                            ),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.search,
                                  color: const Color(0xFFD4AF37),
                                  size: 20.sp,
                                ),
                                SizedBox(width: 4.w),
                                Icon(
                                  Icons.arrow_drop_down,
                                  color: const Color(0xFFD4AF37),
                                  size: 24.sp,
                                ),
                                SizedBox(width: 8.w),
                              ],
                            ),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.05),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16.w,
                              vertical: 16.h,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: const BorderSide(
                                color: Colors.white24,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: const BorderSide(
                                color: Colors.white24,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: const BorderSide(
                                color: Color(0xFFC5A038),
                                width: 1.5,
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
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return _isHindi
                                  ? 'कृपया राज्य चुनें'
                                  : 'Please select state';
                            }
                            return null;
                          },
                        ),
                        SizedBox(height: 14.h),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _buildTextField(
                                controller: _cityController,
                                label: _isHindi ? 'शहर *' : 'City *',
                                hint: 'e.g., Noida',
                                validatorMsg: _isHindi
                                    ? 'कृपया शहर दर्ज करें'
                                    : 'Enter city',
                                icon: Icons.location_city_outlined,
                              ),
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: _buildTextField(
                                controller: _pincodeController,
                                label: _isHindi ? 'पिनकोड *' : 'Pincode *',
                                hint: '201301',
                                validatorMsg: _isHindi
                                    ? 'पिनकोड दर्ज करें'
                                    : 'Enter pincode',
                                icon: Icons.pin_drop_outlined,
                                keyboardType: TextInputType.number,
                                maxLength: 6,
                                customValidator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return _isHindi
                                        ? 'पिनकोड दर्ज करें'
                                        : 'Enter pincode';
                                  }
                                  if (!RegExp(
                                    r'^[1-9][0-9]{5}$',
                                  ).hasMatch(val.trim())) {
                                    return _isHindi
                                        ? 'मान्य 6 अंकों का पिनकोड'
                                        : 'Valid 6-digit pin';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 14.h),
                        _buildTextField(
                          controller: _websiteController,
                          label: _isHindi
                              ? 'आधिकारिक वेबसाइट (वैकल्पिक)'
                              : 'Official Website (Optional)',
                          hint: 'https://www.company.com',
                          validatorMsg: '',
                          icon: Icons.language_outlined,
                          isRequired: false,
                          keyboardType: TextInputType.url,
                        ),
                        SizedBox(height: 24.h),

                        // ========================================================================
                        // 1. The Corporate Intermediary Agreement (Intermediary Safe Harbor Guard)
                        // Section 4 & Section 5 DPDP Act, 2023 Compliance
                        // ========================================================================
                        Container(
                          padding: EdgeInsets.all(14.w),
                          decoration: BoxDecoration(
                            color: const Color(0xFF041E1A),
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(
                              color: const Color(0xFFD4AF37),
                              width: 1.2,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.verified_user_outlined,
                                    color: const Color(0xFFD4AF37),
                                    size: 22.sp,
                                  ),
                                  SizedBox(width: 8.w),
                                  Expanded(
                                    child: Text(
                                      _isHindi
                                          ? 'नियोक्ता मध्यस्थ सूचना एवं वैधानिक सहमति'
                                          : 'TRACK LOVED ONES: EMPLOYER INTERMEDIARY NOTICE',
                                      style: TextStyle(
                                        fontSize: 12.5.sp,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFFD4AF37),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 4.h),
                              Text(
                                '[Section 4 & Section 5 DPDP Act, 2023 Compliance]',
                                style: TextStyle(
                                  fontSize: 10.5.sp,
                                  color: Colors.white54,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                              SizedBox(height: 8.h),
                              Text(
                                _isHindi
                                    ? 'हमारा प्लेटफॉर्म वयस्क नौकरी आवेदकों और व्यापार अवसर चाहने वालों के बीच संबंध सुगम बनाने के लिए केवल एक सूचना मध्यस्थ के रूप में कार्य करता है। नियोक्ता खाते के संचालन के लिए आपको निम्नलिखित कानूनी रूप से बाध्यकारी शर्तों से सहमत होना होगा:'
                                    : 'Our platform acts strictly as an information intermediary to facilitate connections between adult job applicants and business opportunity seekers. To operate an employer account, you must review and agree to the following legally binding terms:',
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  color: Colors.white70,
                                  height: 1.3,
                                ),
                              ),
                              SizedBox(height: 12.h),
                              const Divider(color: Colors.white24, height: 1),
                              SizedBox(height: 10.h),

                              // Term 1: Recruitment Specific Purpose Limitation
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: _agreePurposeLimitation,
                                    activeColor: const Color(0xFFD4AF37),
                                    checkColor: const Color(0xFF072420),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (val) => setState(
                                      () => _agreePurposeLimitation =
                                          val ?? false,
                                    ),
                                  ),
                                  SizedBox(width: 6.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '(Mandatory) RECRUITMENT SPECIFIC PURPOSE LIMITATION',
                                          style: TextStyle(
                                            fontSize: 11.sp,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFFE6C567),
                                          ),
                                        ),
                                        SizedBox(height: 2.h),
                                        Text(
                                          _isHindi
                                              ? 'मैं सहमत हूँ कि यह कॉर्पोरेट खाता उम्मीदवार डेटा (नाम, ईमेल, संपर्क नंबर और बायोडाटा) को केवल सक्रिय रोजगार मूल्यांकन के लिए संसाधित करेगा। कोई भी डेटा बाहरी विज्ञापन या मार्केटिंग में साझा या बेचा नहीं जाएगा।'
                                              : 'I agree that this corporate account will process candidate data (names, emails, contact numbers, and resumes) strictly for active employment evaluation. No data obtained here will be reused, sold, or shared with external advertising or marketing data pools.',
                                          style: TextStyle(
                                            fontSize: 10.5.sp,
                                            color: Colors.white70,
                                            height: 1.25,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 10.h),

                              // Term 2: Surveillance & Location Tracking Prohibition
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: _agreeSurveillanceProhibition,
                                    activeColor: const Color(0xFFD4AF37),
                                    checkColor: const Color(0xFF072420),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (val) => setState(
                                      () => _agreeSurveillanceProhibition =
                                          val ?? false,
                                    ),
                                  ),
                                  SizedBox(width: 6.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '(Mandatory) SURVEILLANCE & LOCATION TRACKING PROHIBITION',
                                          style: TextStyle(
                                            fontSize: 11.sp,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFFE6C567),
                                          ),
                                        ),
                                        SizedBox(height: 2.h),
                                        Text(
                                          _isHindi
                                              ? 'मैं स्वीकार करता/करती हूँ कि Track Loved Ones ऐप एक उपभोक्ता व्यक्तिगत सुरक्षा उपकरण है। व्यावसायिक प्रोफ़ाइल को रीयल-टाइम पृष्ठभूमि स्थान नेटवर्क में कोई अधिकार या दृश्यता नहीं है। हम लाइव मानचित्र से पूर्णतः अनभिज्ञ (blinded) हैं।'
                                              : 'I acknowledge that Track Loved Ones App is a consumer personal safety utility. Business profiles have zero entitlement, access, or visibility into the real-time background location network. I agree our company will not attempt to intercept candidate coordinates, and we verify we are blinded from the platform live map.',
                                          style: TextStyle(
                                            fontSize: 10.5.sp,
                                            color: Colors.white70,
                                            height: 1.25,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 10.h),

                              // Term 3: Data Erasure Compliance Acknowledgement
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: _agreeDataErasure,
                                    activeColor: const Color(0xFFD4AF37),
                                    checkColor: const Color(0xFF072420),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (val) => setState(
                                      () => _agreeDataErasure = val ?? false,
                                    ),
                                  ),
                                  SizedBox(width: 6.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '(Mandatory) DATA ERASURE COMPLIANCE ACKNOWLEDGEMENT',
                                          style: TextStyle(
                                            fontSize: 11.sp,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFFE6C567),
                                          ),
                                        ),
                                        SizedBox(height: 2.h),
                                        Text(
                                          _isHindi
                                              ? 'मैं सत्यापित करता/करती हूँ कि यदि कोई आवेदक DPDP अधिनियम के तहत आवेदन वापस लेता है, तो हमारी कंपनी तुरंत अपने आंतरिक लेजर से उनके बायोडाटा, संपर्क विवरण और संचार इतिहास के सभी स्थानीय स्नैपशॉट को हटा देगी।'
                                              : 'I verify that if an applicant exercises their "Right to be Forgotten" under the DPDP Act and withdraws their job application, our company will immediately delete and strip all local snapshots of their resume, contact details, and communication history from our internal company ledgers.',
                                          style: TextStyle(
                                            fontSize: 10.5.sp,
                                            color: Colors.white70,
                                            height: 1.25,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 10.h),

                              // Term 4: No Employment or Contractual Relationship Disclaimer
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: _agreeNoEmploymentContract,
                                    activeColor: const Color(0xFFD4AF37),
                                    checkColor: const Color(0xFF072420),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (val) => setState(
                                      () => _agreeNoEmploymentContract =
                                          val ?? false,
                                    ),
                                  ),
                                  SizedBox(width: 6.w),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '(Mandatory) NO EMPLOYMENT OR CONTRACTUAL RELATIONSHIP DISCLAIMER',
                                          style: TextStyle(
                                            fontSize: 11.sp,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFFE6C567),
                                          ),
                                        ),
                                        SizedBox(height: 2.h),
                                        Text(
                                          _isHindi
                                              ? 'मैं स्पष्ट रूप से स्वीकार और सहमत करता/करती हूँ कि Track Loved Ones ऐप केवल आवेदकों और नियोक्ताओं के बीच सूचना हस्तांतरण की सुविधा प्रदान करने वाला एक तकनीकी मध्यस्थ है। किसी भी परिस्थिति में पंजीकरण, सदस्यता या अवसर पोस्ट करने से Track Loved Ones ऐप और कंपनी के बीच, या ऐप और किसी नौकरी चाहने वाले के बीच नियोक्ता-कर्मचारी संबंध, एजेंसी, साझेदारी, संयुक्त उद्यम या श्रम-ठेकेदार व्यवस्था नहीं बनती है। कंपनी अपनी भर्ती प्रथाओं और पोस्टिंग के लिए एकमात्र परिचालन दायित्व वहन करती है।'
                                              : 'I explicitly acknowledge and agree that Track Loved Ones App acts solely as a technological intermediary facilitating information transfers between applicants and employers. Under no circumstances does registration, subscription, or posting an opportunity create an employer-employee relationship, agency, partnership, joint venture, or labor-contractor arrangement between Track Loved Ones App and the company, or between Track Loved Ones App and any job seeker. The company retains sole operational liability for its hiring practices and postings.',
                                          style: TextStyle(
                                            fontSize: 10.5.sp,
                                            color: Colors.white70,
                                            height: 1.25,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 24.h),

                        // Submit for Verification / Activate Workspace Button
                        Container(
                          width: double.infinity,
                          height: 54.h,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFE6C567), Color(0xFFC5A038)],
                            ),
                            borderRadius: BorderRadius.circular(14.r),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFFC5A038,
                                ).withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14.r),
                              ),
                            ),
                            onPressed: _isLoading ? null : _saveProfile,
                            child: _isLoading
                                ? SizedBox(
                                    height: 24.h,
                                    width: 24.h,
                                    child: const CircularProgressIndicator(
                                      color: Color(0xFF072420),
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        _isEditMode
                                            ? Icons.check_circle_outline_rounded
                                            : Icons.verified_user_rounded,
                                        color: const Color(0xFF072420),
                                        size: 20.sp,
                                      ),
                                      SizedBox(width: 8.w),
                                      Flexible(
                                        child: Text(
                                          _isHindi
                                              ? (_isEditMode
                                                    ? 'साख अपडेट करें और सहेजें'
                                                    : '₹250 भुगतान और सत्यापन के लिए सबमिट करें')
                                              : (_isEditMode
                                                    ? 'SAVE & UPDATE CREDENTIALS'
                                                    : _isPaymentAlreadyCompleted
                                                    ? 'SUBMIT FOR VERIFICATION'
                                                    : 'PAY ₹250 & SUBMIT FOR VERIFICATION'),
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: const Color(0xFF072420),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5.sp,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        SizedBox(height: 30.h),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showStateSearchPicker() async {
    final searchController = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final query = searchController.text.trim().toLowerCase();
            final filteredStates = _indianStates.where((state) {
              return state.toLowerCase().contains(query);
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.70,
              decoration: BoxDecoration(
                color: const Color(0xFF072420),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
                border: const Border(
                  top: BorderSide(color: Color(0xFFD4AF37), width: 1.5),
                  left: BorderSide(color: Color(0xFFD4AF37), width: 0.5),
                  right: BorderSide(color: Color(0xFFD4AF37), width: 0.5),
                ),
              ),
              child: Column(
                children: [
                  SizedBox(height: 10.h),
                  Center(
                    child: Container(
                      width: 44.w,
                      height: 4.h,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2.r),
                      ),
                    ),
                  ),
                  SizedBox(height: 12.h),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _isHindi ? 'राज्य चुनें' : 'Select State',
                          style: TextStyle(
                            fontSize: 18.sp,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: Color(0xFFD4AF37),
                          ),
                          onPressed: () => Navigator.pop(bottomSheetContext),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16.w,
                      vertical: 6.h,
                    ),
                    child: TextField(
                      controller: searchController,
                      style: TextStyle(color: Colors.white, fontSize: 15.sp),
                      onChanged: (val) {
                        setModalState(() {});
                      },
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFF0F3D38),
                        hintText: _isHindi
                            ? 'राज्य खोजें (उदा. Rajasthan, Maharashtra)...'
                            : 'Search state (e.g. Rajasthan, Maharashtra)...',
                        hintStyle: TextStyle(
                          color: Colors.white38,
                          fontSize: 13.5.sp,
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Color(0xFFD4AF37),
                        ),
                        suffixIcon: searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.clear,
                                  color: Colors.white54,
                                  size: 20,
                                ),
                                onPressed: () {
                                  searchController.clear();
                                  setModalState(() {});
                                },
                              )
                            : null,
                        contentPadding: EdgeInsets.symmetric(
                          vertical: 12.h,
                          horizontal: 16.w,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(
                            color: const Color(
                              0xFFD4AF37,
                            ).withValues(alpha: 0.3),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide(
                            color: const Color(
                              0xFFD4AF37,
                            ).withValues(alpha: 0.3),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: const BorderSide(
                            color: Color(0xFFD4AF37),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Expanded(
                    child: filteredStates.isEmpty
                        ? Center(
                            child: Text(
                              _isHindi
                                  ? 'कोई राज्य नहीं मिला'
                                  : 'No state found',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 14.sp,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16.w,
                              vertical: 4.h,
                            ),
                            itemCount: filteredStates.length,
                            separatorBuilder: (_, __) =>
                                const Divider(color: Colors.white10, height: 1),
                            itemBuilder: (context, index) {
                              final stateItem = filteredStates[index];
                              final isSelected = stateItem == _selectedState;
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12.w,
                                  vertical: 4.h,
                                ),
                                title: Text(
                                  stateItem,
                                  style: TextStyle(
                                    color: isSelected
                                        ? const Color(0xFF00E676)
                                        : Colors.white,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    fontSize: 15.sp,
                                  ),
                                ),
                                trailing: isSelected
                                    ? const Icon(
                                        Icons.check_circle,
                                        color: Color(0xFF00E676),
                                        size: 20,
                                      )
                                    : null,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                onTap: () {
                                  Navigator.pop(bottomSheetContext);
                                  setState(() {
                                    _selectedState = stateItem;
                                    _stateController.text = stateItem;
                                  });
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// "✓ GST Verified" badge, or "Not verified yet" + a Verify button.
  Widget _buildVerifyStatusRow({
    required bool isVerified,
    required bool isBusy,
    required String verifiedLabel,
    required String verifyLabel,
    required VoidCallback onVerify,
  }) {
    // One verification at a time, both share the same sessionId
    final anyBusy = _isVerifyingGst || _isVerifyingPan || _isLoading;
    return Padding(
      padding: EdgeInsets.only(top: 6.h, left: 4.w),
      child: Row(
        children: [
          Icon(
            isVerified ? Icons.verified_rounded : Icons.error_outline_rounded,
            size: 17.sp,
            color: isVerified ? const Color(0xFF00E676) : Colors.white38,
          ),
          SizedBox(width: 6.w),
          Expanded(
            child: Text(
              isVerified
                  ? verifiedLabel
                  : (_isHindi ? 'अभी सत्यापित नहीं' : 'Not verified yet'),
              style: TextStyle(
                color: isVerified ? const Color(0xFF00E676) : Colors.white54,
                fontSize: 12.5.sp,
                fontWeight: isVerified ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
          if (!isVerified)
            SizedBox(
              height: 34.h,
              child: OutlinedButton.icon(
                onPressed: anyBusy ? null : onVerify,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD4AF37),
                  side: const BorderSide(color: Color(0xFFD4AF37)),
                  padding: EdgeInsets.symmetric(horizontal: 12.w),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                ),
                icon: isBusy
                    ? SizedBox(
                        width: 14.w,
                        height: 14.w,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFFD4AF37),
                        ),
                      )
                    : Icon(Icons.shield_outlined, size: 16.sp),
                label: Text(
                  isBusy
                      ? (_isHindi ? 'जाँच हो रही है...' : 'Verifying...')
                      : verifyLabel,
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Consent needed for the Verify buttons, plus a note that verifying is
  /// optional (profile can be submitted unverified and verified later).
  Widget _buildKycConsentTile() {
    return Container(
      padding: EdgeInsets.fromLTRB(4.w, 4.h, 12.w, 12.h),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _kycConsentAccepted,
                activeColor: const Color(0xFFD4AF37),
                checkColor: const Color(0xFF072420),
                side: const BorderSide(color: Colors.white54),
                onChanged: (val) {
                  setState(() => _kycConsentAccepted = val ?? false);
                },
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 12.h),
                  child: Text(
                    _isHindi
                        ? 'मैं ऊपर दिए GST / PAN को सरकारी रिकॉर्ड से सत्यापित करने की सहमति देता/देती हूँ (सिर्फ़ Verify बटन के लिए ज़रूरी)।'
                        : 'I consent to verify the above GST / PAN with official government records (needed only for the Verify buttons).',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12.sp,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(left: 12.w, top: 2.h),
            child: Text(
              _isHindi
                  ? 'सत्यापन वैकल्पिक है। बिना सत्यापन के भी सबमिट कर सकते हैं; तब प्रोफ़ाइल असत्यापित (पेंडिंग) रहेगी और बाद में सत्यापित की जा सकती है।'
                  : 'Verification is optional. You can submit without it; the profile is then saved unverified (pending) and can be verified later.',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 11.5.sp,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _buildDropdownDecoration({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: Colors.white60, fontSize: 14.5.sp),
      prefixIcon: Padding(
        padding: EdgeInsets.only(left: 14.w, right: 8.w),
        child: Icon(icon, color: Colors.white60, size: 22.sp),
      ),
      prefixIconConstraints: BoxConstraints(minWidth: 44.w, minHeight: 46.h),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.05),
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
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
        borderSide: const BorderSide(color: Color(0xFFC5A038), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14.r),
        borderSide: BorderSide(color: Colors.redAccent, width: 1.5.w),
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 15.sp,
        fontWeight: FontWeight.bold,
        color: const Color(0xFFD4AF37),
        letterSpacing: 0.3,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required String validatorMsg,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    int? maxLength,
    bool isRequired = true,
    String? Function(String?)? customValidator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      maxLength: maxLength,
      style: TextStyle(
        color: Colors.white,
        fontSize: 15.5.sp,
        fontWeight: FontWeight.w500,
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        counterText: '',
        labelText: label,
        labelStyle: TextStyle(color: Colors.white60, fontSize: 14.5.sp),
        hintText: hint,
        hintStyle: TextStyle(color: Colors.white38, fontSize: 12.5.sp),
        prefixIcon: Padding(
          padding: EdgeInsets.only(left: 14.w, right: 8.w),
          child: Icon(icon, color: Colors.white60, size: 22.sp),
        ),
        prefixIconConstraints: BoxConstraints(minWidth: 44.w, minHeight: 46.h),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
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
          borderSide: const BorderSide(color: Color(0xFFC5A038), width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: const BorderSide(color: Colors.redAccent),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14.r),
          borderSide: BorderSide(color: Colors.redAccent, width: 1.5.w),
        ),
      ),
      validator:
          customValidator ??
          (isRequired
              ? (value) {
                  if (value == null || value.trim().isEmpty) {
                    return validatorMsg;
                  }
                  return null;
                }
              : null),
    );
  }
}

class _DigiLockerAadhaarWebViewPage extends StatefulWidget {
  final String url;
  final bool isHindi;

  const _DigiLockerAadhaarWebViewPage({
    required this.url,
    required this.isHindi,
  });

  @override
  State<_DigiLockerAadhaarWebViewPage> createState() =>
      _DigiLockerAadhaarWebViewPageState();
}

class _DigiLockerAadhaarWebViewPageState
    extends State<_DigiLockerAadhaarWebViewPage> {
  late final WebViewController _controller;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (url) {
            if (mounted) setState(() => _isLoading = false);
            final lower = url.toLowerCase();
            if (lower.contains('callback') ||
                lower.contains('success') ||
                lower.contains('tracklovedones.com')) {
              if (mounted) Navigator.pop(context, true);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F3D38),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B4F4A),
        title: Text(
          widget.isHindi
              ? 'DigiLocker आधार सत्यापन'
              : 'DigiLocker Aadhaar Verification',
          style: TextStyle(color: Colors.white, fontSize: 16.sp),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context, false),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              widget.isHindi ? 'सत्यापित करें' : 'Done',
              style: TextStyle(
                color: const Color(0xFFE6C567),
                fontWeight: FontWeight.bold,
                fontSize: 14.sp,
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading)
            const Center(
              child: CircularProgressIndicator(color: Color(0xFFD4AF37)),
            ),
        ],
      ),
    );
  }
}
