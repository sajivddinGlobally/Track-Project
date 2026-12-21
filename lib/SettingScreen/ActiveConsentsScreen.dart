import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Data/BodyModel/UpdateConsentsBodyModel.dart';
import 'package:track_loved/core/Utils/BackgroundLocationService.dart';
import 'package:track_loved/core/Utils/showMessage.dart';

class ActiveConsentsScreen extends ConsumerStatefulWidget {
  final bool isHindi;

  const ActiveConsentsScreen({super.key, this.isHindi = false});

  @override
  ConsumerState<ActiveConsentsScreen> createState() =>
      _ActiveConsentsScreenState();
}

class _ActiveConsentsScreenState extends ConsumerState<ActiveConsentsScreen> {
  bool _isAdult = true;
  bool _isCompany = false;
  bool _isChild = false;

  // Consent Toggles
  bool _locationConsent = true;
  bool _contactsConsent = true;
  bool _phoneConsent = true;
  bool _marketplaceConsent = true;
  bool _analyticsConsent = false;

  bool _isLoading = true;
  bool _isUpdating = false;
  String? _updatingToggle;

  @override
  void initState() {
    super.initState();
    _loadLocalCacheAndFetchProfile();
  }

  void _loadLocalCacheAndFetchProfile() {
    // 1. Initialise with local Hive state for instant rendering
    try {
      final box = Hive.isBoxOpen('userdata') ? Hive.box('userdata') : null;
      if (box != null) {
        final role = box.get('role')?.toString().trim().toLowerCase() ?? '';
        final accountType =
            box.get('account_type', defaultValue: 'adult') as String;
        final adultSubmitted =
            box.get('adult_upgrade_submitted', defaultValue: false) as bool;
        _isCompany = role == 'company';
        _isChild =
            !_isCompany &&
            (role == 'child' ||
                role == 'minor' ||
                (role.isEmpty && accountType == 'child' && !adultSubmitted));
        _isAdult = !_isCompany && !_isChild;

        _locationConsent =
            box.get('consent_location_tracking', defaultValue: true) as bool;
        _contactsConsent =
            box.get('consent_contacts_sharing', defaultValue: true) as bool;
        _phoneConsent =
            box.get('consent_phone_sharing', defaultValue: true) as bool;
        _marketplaceConsent =
            box.get('consent_marketplace_jobs', defaultValue: true) as bool;
        _analyticsConsent =
            box.get('consent_service_analytics', defaultValue: false) as bool;

        if (_isChild) {
          _analyticsConsent = false;
          _marketplaceConsent = false;
        }
      }
    } catch (_) {}

    // 2. Fetch fresh consents from profile API
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchConsentsFromApi();
    });
  }

  Future<void> _fetchConsentsFromApi() async {
    setState(() => _isLoading = true);
    try {
      final authService = ref.read(authServiceProvider);
      final profileRes = await authService.getMyProfileData();
      final contactsGranted = await Permission.contacts.isGranted;

      final user = profileRes.data?.user;
      if (user != null) {
        final accountRole = user.role?.trim().toLowerCase() ?? '';
        _isCompany = accountRole == 'company';
        _isChild =
            !_isCompany && (accountRole == 'child' || accountRole == 'minor');
        _isAdult = !_isCompany && !_isChild;

        final box = Hive.isBoxOpen('userdata') ? Hive.box('userdata') : null;
        final consents = user.consents;
        if (consents != null) {
          setState(() {
            _locationConsent = consents.realTimeLocation ?? true;
            _contactsConsent =
                consents.contactsSharing ??
                (box?.get('consent_contacts_sharing') as bool?) ??
                contactsGranted;
            _phoneConsent =
                consents.phoneSharing ??
                (box?.get('consent_phone_sharing') as bool?) ??
                true;
            _marketplaceConsent = consents.jobMarketplace ?? true;
            _analyticsConsent = consents.analytics ?? false;

            if (_isChild) {
              _analyticsConsent = false;
              _marketplaceConsent = false;
            }
          });
        } else if (mounted) {
          setState(() {});
        }

        // Cache fresh values to Hive
        if (box != null) {
          await box.put('consent_location_tracking', _locationConsent);
          await box.put('consent_contacts_sharing', _contactsConsent);
          await box.put('consent_phone_sharing', _phoneConsent);
          await box.put('consent_marketplace_jobs', _marketplaceConsent);
          await box.put('consent_service_analytics', _analyticsConsent);
        }
      }
    } catch (e) {
      // Keep local state if offline or API error
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _updateConsentOnToggle({
    required String toggleKey,
    required bool newValue,
  }) async {
    if (_isUpdating) return;

    final oldLocation = _locationConsent;
    final oldContacts = _contactsConsent;
    final oldPhone = _phoneConsent;
    final oldMarketplace = _marketplaceConsent;
    final oldAnalytics = _analyticsConsent;

    // Optimistic local UI update
    setState(() {
      _isUpdating = true;
      _updatingToggle = toggleKey;
      if (toggleKey == 'location') {
        _locationConsent = newValue;
      } else if (toggleKey == 'contacts') {
        _contactsConsent = newValue;
      } else if (toggleKey == 'phone') {
        _phoneConsent = newValue;
      } else if (toggleKey == 'marketplace') {
        _marketplaceConsent = newValue;
      } else if (toggleKey == 'analytics') {
        _analyticsConsent = newValue;
      }
    });

    // Device level action: If location turned OFF on user/child, stop GPS listeners
    if (!_isCompany && toggleKey == 'location' && !newValue) {
      _stopDeviceLocationTracking();
    }

    // Request OS contacts permission when turning Contacts Sharing ON for user/child
    if (!_isCompany && toggleKey == 'contacts' && newValue) {
      try {
        final status = await Permission.contacts.status;
        if (!status.isGranted) {
          final req = await Permission.contacts.request();
          if (!req.isGranted) {
            if (mounted) {
              setState(() {
                _contactsConsent = oldContacts;
                _isUpdating = false;
                _updatingToggle = null;
              });
            }
            showErrorSnackBar(
              widget.isHindi
                  ? 'कृपया डिवाइस सेटिंग्स से संपर्क (Contacts) अनुमति दें।'
                  : 'Please allow Contacts permission from device settings.',
            );
            return;
          }
        }
      } catch (_) {}
    }

    try {
      final box = Hive.isBoxOpen('userdata') ? Hive.box('userdata') : null;
      String? msg;

      if (toggleKey == 'contacts' || toggleKey == 'phone') {
        // Sync contactsSharing/phoneSharing quietly without failing if backend
        // schema does not yet expose these optional keys.
        final token = box?.get('token')?.toString() ?? '';
        if (token.isNotEmpty) {
          try {
            final baseUrl = ref.read(dioProvider).options.baseUrl;
            final effectiveBase = baseUrl.isNotEmpty
                ? baseUrl
                : 'https://api.tracklovedones.com';
            final quietDio = Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 6),
                validateStatus: (s) => s != null && s < 500,
              ),
            );
            final res = await quietDio.patch(
              '$effectiveBase/api/v1/auth/update-consents',
              data: UpdateConsentsBodyModel(
                realTimeLocation: _locationConsent,
                jobMarketplace: _marketplaceConsent,
                analytics: _analyticsConsent,
                contactsSharing: _contactsConsent,
                phoneSharing: _phoneConsent,
              ).toJson(),
              options: Options(
                headers: {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                  'Authorization': 'Bearer $token',
                },
              ),
            );
            if (res.statusCode == 200 && res.data is Map) {
              msg = res.data['message']?.toString();
            }
          } catch (_) {}
        }
      } else {
        final body = UpdateConsentsBodyModel(
          realTimeLocation: _locationConsent,
          jobMarketplace: _marketplaceConsent,
          analytics: _analyticsConsent,
        );

        final authService = ref.read(authServiceProvider);
        final response = await authService.updateConsentsData(body);
        msg = response.message;
      }

      // Persist in local Hive
      if (box != null) {
        await box.put('consent_location_tracking', _locationConsent);
        await box.put('consent_contacts_sharing', _contactsConsent);
        await box.put('consent_phone_sharing', _phoneConsent);
        await box.put('consent_marketplace_jobs', _marketplaceConsent);
        await box.put('consent_service_analytics', _analyticsConsent);
        await box.put(
          'consent_last_updated_iso',
          DateTime.now().toUtc().toIso8601String(),
        );
      }

      showSuccessSnackBar(
        widget.isHindi
            ? 'सहमति प्राथमिकताएं सफलतापूर्वक अपडेट हो गईं।'
            : (msg ?? 'Consents updated successfully.'),
      );
    } catch (error) {
      // Revert state on failure
      if (mounted) {
        setState(() {
          _locationConsent = oldLocation;
          _contactsConsent = oldContacts;
          _phoneConsent = oldPhone;
          _marketplaceConsent = oldMarketplace;
          _analyticsConsent = oldAnalytics;
        });
      }
      showErrorSnackBar(
        widget.isHindi
            ? 'सहमति अपडेट करने में विफल। कृपया पुनः प्रयास करें।'
            : 'Failed to update consents. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
          _updatingToggle = null;
        });
      }
    }
  }

  void _stopDeviceLocationTracking() {
    try {
      BackgroundLocationService.stop();
      final box = Hive.isBoxOpen('userdata') ? Hive.box('userdata') : null;
      if (box != null) {
        box.put('isLocationSharingActive', false);
        box.put('isTrackingAllowed', false);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    const brandGold = Color(0xFFC5A038);
    const brightGold = Color(0xFFD4AF37);

    return Scaffold(
      backgroundColor: const Color(0xFF0F3D38),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF0F3D38),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.white, size: 24.sp),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isHindi ? 'मेरी सक्रिय सहमतियां' : 'My Active Consents',
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Container(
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
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: brightGold),
                )
              : SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 20.w,
                    vertical: 16.h,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Section Header Card
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(16.r),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              brightGold.withValues(alpha: 0.15),
                              Colors.white.withValues(alpha: 0.04),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16.r),
                          border: Border.all(
                            color: brandGold.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.verified_user_outlined,
                                  color: brightGold,
                                  size: 20.sp,
                                ),
                                SizedBox(width: 8.w),
                                Expanded(
                                  child: Text(
                                    _isCompany
                                        ? (widget.isHindi
                                              ? 'कॉर्पोरेट सहमतियां प्रबंधित करें 🛡️ (DPDPA व IT Act Sec 79)'
                                              : 'Manage Corporate Consents 🛡️ (DPDPA & IT Act Sec 79)')
                                        : _isChild
                                        ? (widget.isHindi
                                              ? 'चाइल्ड सुरक्षा सहमतियां प्रबंधित करें 🛡️ (DPDPA Sec 9)'
                                              : 'Manage Child Safety Consents 🛡️ (DPDPA Sec 9)')
                                        : (widget.isHindi
                                              ? 'अपनी सक्रिय सहमतियां प्रबंधित करें 🛡️ (DPDPA Sec 6(4))'
                                              : 'Manage Your Adult Consents 🛡️ (DPDPA Sec 6(4))'),
                                    style: GoogleFonts.outfit(
                                      color: brightGold,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5.sp,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 8.h),
                            Text(
                              _isCompany
                                  ? (widget.isHindi
                                        ? 'अपने कॉर्पोरेट कंसोल की वैधानिक शर्तों, उम्मीदवार डेटा उद्देश्य सीमा, इरेज़र नियम और लोकेशन फ़ायरवॉल सहमतियों की समीक्षा व प्रबंधन करें।'
                                        : 'Review and manage statutory obligations for your Corporate Console, including applicant data purpose limitation, cascade erasure, and location blindness.')
                                  : _isChild
                                  ? (widget.isHindi
                                        ? 'सत्यापन योग्य अभिभावक सहमति (DPDPA धारा 9) के तहत चाइल्ड सुरक्षा सहमतियों की समीक्षा करें। किसी भी टॉगल को बंद करने पर वह गतिविधि तुरंत रुक जाती है।'
                                        : 'Review child safety permissions configured under Verifiable Parental Consent (DPDPA Sec. 9). Toggling an item off revokes it immediately.')
                                  : (widget.isHindi
                                        ? 'समीक्षा करें और नियंत्रित करें कि आप अपने वयस्क खाते पर किन डेटा प्रोसेसिंग गतिविधियों की अनुमति देते हैं। किसी आइटम को बंद करने पर धारा 6(4) के तहत सहमति वापस हो जाती है।'
                                        : 'Review and control what data processing activities you allow on your adult account. Toggling an item off withdraws consent under Section 6(4) of the DPDP Act, 2023.'),
                              style: GoogleFonts.outfit(
                                color: Colors.white70,
                                fontSize: 12.5.sp,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 20.h),

                      // Consent 1: Location & Safety / Corporate Location Firewall
                      _buildConsentCard(
                        icon: _isCompany
                            ? Icons.shield_outlined
                            : Icons.my_location_rounded,
                        title: _isCompany
                            ? (widget.isHindi
                                  ? 'कॉर्पोरेट लोकेशन फ़ायरवॉल व निजता नियम'
                                  : 'Corporate Location Firewall & Blindness Mandate')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'चाइल्ड लाइव लोकेशन एवं सुरक्षा सर्कल'
                                  : 'Child Live Location & Safety Circle')
                            : (widget.isHindi
                                  ? 'लोकेशन एवं सुरक्षा सुविधाएँ'
                                  : 'Location & Safety Features'),
                        badge: _isCompany
                            ? (widget.isHindi
                                  ? 'उपभोक्ता GPS से पूर्णतः अलग'
                                  : 'Zero Consumer GPS Access')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'अभिभावक सहमति • धारा 9'
                                  : 'Parental Consent • Sec 9 DPDPA')
                            : null,
                        description: _isCompany
                            ? (widget.isHindi
                                  ? 'यह पुष्टि करता है कि आपके कॉर्पोरेट खाते को उपयोगकर्ताओं के लाइव GPS निर्देशांक, इतिहास या निजी परिवार सर्कल तक कोई पहुंच नहीं है; कार्य स्थान केवल स्थिर टेक्स्ट के रूप में रहता है।'
                                  : 'Acknowledges your corporate workspace is permanently blocked from users\' real-time GPS coordinates, location history, and private safety circles.')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'अभिभावक की अनुमति से चाइल्ड सुरक्षा, जियोफेंस अलर्ट और SOS के लिए केवल अनुमोदित पारिवारिक संपर्कों के साथ लाइव लोकेशन साझा करता है।'
                                  : 'Shares live GPS location strictly with parent-approved trusted contacts for child safety, geofence alerts, and SOS under Verifiable Parental Consent.')
                            : (widget.isHindi
                                  ? 'लोकेशन सेवा चालू होने पर परिवार की सुरक्षा, जियोफेंस अलर्ट और SOS के लिए केवल आपके द्वारा स्पष्ट रूप से अधिकृत संपर्कों के साथ लाइव लोकेशन साझा करने की सहमति देता है।'
                                  : 'Consent to processing live location when enabled and sharing only with contacts you expressly authorise for family safety, geofence alerts, and SOS purposes.'),
                        actionNote: _isCompany
                            ? (widget.isHindi
                                  ? 'कार्रवाई: इसे बंद करने पर कॉर्पोरेट लोकेशन-ब्लाइंड नियम की सहमति हट जाती है।'
                                  : 'Action: Turning this off revokes your corporate location-blindness acknowledgement.')
                            : (widget.isHindi
                                  ? 'कार्रवाई: इसे बंद करने पर सभी लोकेशन ब्रॉडकास्टिंग तुरंत रुक जाती है।'
                                  : 'Action: Turning this off stops all live location sharing immediately.'),
                        isActive: _locationConsent,
                        accentColor: const Color(0xFF00E676),
                        isUpdating:
                            _isUpdating && _updatingToggle == 'location',
                        onChanged: (val) {
                          _updateConsentOnToggle(
                            toggleKey: 'location',
                            newValue: val,
                          );
                        },
                      ),
                      SizedBox(height: 16.h),

                      // Consent 2: Local Contacts / Corporate Applicant Data Purpose & Cascade Erasure
                      _buildConsentCard(
                        icon: _isCompany
                            ? Icons.delete_sweep_outlined
                            : Icons.contacts_rounded,
                        title: _isCompany
                            ? (widget.isHindi
                                  ? 'आवेदक डेटा उद्देश्य एवं कैस्केड इरेज़र'
                                  : 'Applicant Data Purpose & Cascade Erasure')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'विश्वसनीय संपर्क पहुंच (केवल स्थानीय)'
                                  : 'Trusted Contacts Access (Local Only)')
                            : (widget.isHindi
                                  ? 'स्थानीय संपर्क पहुंच (Local Contacts)'
                                  : 'Local Contacts Access'),
                        badge: _isCompany
                            ? (widget.isHindi
                                  ? 'DPDPA धारा 6 व 12 अनुपालन'
                                  : 'DPDPA Sec. 6 & 12 Mandate')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'अभिभावक अनुमोदन आवश्यक'
                                  : 'Parent Approval Required')
                            : null,
                        description: _isCompany
                            ? (widget.isHindi
                                  ? 'उम्मीदवारों के बायोडाटा व संपर्क विवरण का उपयोग केवल सक्रिय आवेदन मूल्यांकन के लिए करने और इरेज़र सूचना मिलने पर तुरंत हटाने की प्रतिबद्धता।'
                                  : 'Commits your organization to process candidate resumes and contact details strictly for active applications and purge local records upon erasure notice.')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'केवल डिवाइस पर विश्वसनीय संपर्कों को चुनने की अनुमति देता है; किसी भी अनुरोध को भेजने या स्वीकार करने के लिए अभिभावक की अनुमति आवश्यक है।'
                                  : 'Permits local device contact access to select trusted contacts; sending or accepting connection invites requires Parent Approval.')
                            : (widget.isHindi
                                  ? 'विश्वसनीय संपर्कों को चुनने और जुड़ने के लिए आपके डिवाइस के संपर्कों तक स्थानीय पहुंच की अनुमति देता है। पूरी पता पुस्तिका सर्वर पर अपलोड नहीं की जाती।'
                                  : 'Permits access to contacts on your device locally to select and connect with trusted contacts. Your complete address book is not uploaded to servers.'),
                        actionNote: _isCompany
                            ? (widget.isHindi
                                  ? 'कार्रवाई: इसे बंद करने पर आवेदक डेटा प्रोसेसिंग सहमति वापस हो जाती है।'
                                  : 'Action: Turning this off withdraws applicant data processing & cascade erasure consent.')
                            : (widget.isHindi
                                  ? 'कार्रवाई: इसे बंद करने पर डिवाइस संपर्क पहुंच और मिलान तुरंत रुक जाता है।'
                                  : 'Action: Turning this off stops local address-book access and contact matching immediately.'),
                        isActive: _contactsConsent,
                        accentColor: const Color(0xFF00E676),
                        isUpdating:
                            _isUpdating && _updatingToggle == 'contacts',
                        onChanged: (val) {
                          _updateConsentOnToggle(
                            toggleKey: 'contacts',
                            newValue: val,
                          );
                        },
                      ),
                      SizedBox(height: 16.h),

                      // Consent 3: Phone Number Sharing / Corporate Authorised Representative Contact
                      _buildConsentCard(
                        icon: Icons.phone_in_talk_rounded,
                        title: _isCompany
                            ? (widget.isHindi
                                  ? 'अधिकृत प्रतिनिधि संपर्क एवं संचार'
                                  : 'Authorised Representative Contact & Notices')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'आपातकालीन संपर्क नंबर दृश्यता'
                                  : 'Emergency Contact Number Visibility')
                            : (widget.isHindi
                                  ? 'फ़ोन नंबर साझाकरण'
                                  : 'Phone Number Sharing'),
                        badge: _isCompany
                            ? (widget.isHindi
                                  ? 'SIM-OTP सत्यापित प्रतिनिधि'
                                  : 'Authorised Corporate Rep')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'SIM-गेट अभिभावक नंबर'
                                  : 'SIM-Gate Guardian Number')
                            : null,
                        description: _isCompany
                            ? (widget.isHindi
                                  ? 'सत्यापित कॉर्पोरेट प्रतिनिधि को प्लेटफ़ॉर्म अनुपालन नोटिस, शिकायत अपडेट और आवेदक द्वारा शुरू किए गए संपर्क प्राप्त करने की अनुमति देता है।'
                                  : 'Allows platform compliance notices, takedown alerts, and applicant-initiated communication to reach your verified corporate representative.')
                            : _isChild
                            ? (widget.isHindi
                                  ? 'अभिभावक द्वारा अनुमोदित परिवार सुरक्षा सदस्यों को आपातकालीन कॉल और समन्वय के लिए पंजीकृत फ़ोन नंबर देखने की अनुमति देता है।'
                                  : 'Allows parent-approved family safety circle members to view the registered phone number for emergency calls and guardian coordination.')
                            : (widget.isHindi
                                  ? 'आपके द्वारा स्पष्ट रूप से जुड़े विश्वसनीय नेटवर्क सदस्यों को सुरक्षा समन्वय और आपातकालीन कॉल के लिए आपका फ़ोन नंबर देखने की अनुमति देता है।'
                                  : 'Allows your connected trusted network members to view your verified phone number for emergency calls and safety coordination.'),
                        actionNote: _isCompany
                            ? (widget.isHindi
                                  ? 'कार्रवाई: इसे बंद करने पर वैकल्पिक प्रतिनिधि संपर्क दृश्यता सीमित हो जाती है।'
                                  : 'Action: Turning this off restricts optional representative contact visibility.')
                            : (widget.isHindi
                                  ? 'कार्रवाई: इसे बंद करने पर आपका फ़ोन नंबर नेटवर्क सदस्यों से छिप जाता है।'
                                  : 'Action: Turning this off hides your phone number across your connected network.'),
                        isActive: _phoneConsent,
                        accentColor: brightGold,
                        isUpdating: _isUpdating && _updatingToggle == 'phone',
                        onChanged: (val) {
                          _updateConsentOnToggle(
                            toggleKey: 'phone',
                            newValue: val,
                          );
                        },
                      ),
                      SizedBox(height: 16.h),

                      // Consent 4: Adult Marketplace / Corporate Workspace Terms & Zero-Fee / Child Blocked
                      if (_isCompany || _isAdult)
                        _buildConsentCard(
                          icon: Icons.business_center_rounded,
                          title: _isCompany
                              ? (widget.isHindi
                                    ? 'कॉर्पोरेट शर्तें, मध्यस्थ व शून्य-शुल्क नियम'
                                    : 'Corporate Terms, Intermediary & Zero-Fee Mandate')
                              : (widget.isHindi
                                    ? 'मार्केटप्लेस आवेदन एवं रुचि अभिव्यक्ति'
                                    : 'Marketplace Applications & Expressions of Interest'),
                          badge: _isCompany
                              ? (widget.isHindi
                                    ? 'IT Act धारा 79 • एकमात्र कॉर्पोरेट दायित्व'
                                    : 'IT Act Sec. 79 • Sole Corporate Liability')
                              : (widget.isHindi
                                    ? 'केवल 18+ वयस्क खाते'
                                    : 'Optional • Adult-Only'),
                          description: _isCompany
                              ? (widget.isHindi
                                    ? 'पुष्टि करता है कि Track Loved Ones केवल एक तकनीकी मध्यस्थ है; कंपनी सभी अवसर पोस्टिंग का 100% दायित्व लेती है और आवेदकों से कभी कोई शुल्क नहीं लेगी।'
                                    : 'Confirms Track Loved Ones acts strictly as a passive intermediary under IT Act Sec. 79; your company accepts 100% sole legal responsibility and warrants Zero-Fee postings.')
                              : (widget.isHindi
                                    ? 'जब आप किसी अवसर पर "Apply" या "Express Interest" चुनते हैं, तब आपकी सबमिट की गई जानकारी केवल संबंधित सत्यापित कंपनी को भेजने की अनुमति देता है।'
                                    : 'Authorises transmitting your submitted application or expression of interest to the relevant verified company only when you tap "Apply" or "Express Interest".'),
                          actionNote: _isCompany
                              ? (widget.isHindi
                                    ? 'कार्रवाई: इसे बंद करने पर कॉर्पोरेट अवसर पोस्टिंग की सहमति वापस हो जाती है।'
                                    : 'Action: Turning this off suspends consent for corporate opportunity posting.')
                              : (widget.isHindi
                                    ? 'कार्रवाई: इसे बंद करने पर मार्केटप्लेस आवेदन व प्रोफ़ाइल साझाकरण रुक जाता है।'
                                    : 'Action: Turning this off stops marketplace applications and profile sharing.'),
                          isActive: _marketplaceConsent,
                          accentColor: brightGold,
                          isUpdating:
                              _isUpdating && _updatingToggle == 'marketplace',
                          onChanged: (val) {
                            _updateConsentOnToggle(
                              toggleKey: 'marketplace',
                              newValue: val,
                            );
                          },
                        )
                      else
                        _buildDisabledForChildCard(
                          icon: Icons.business_center_rounded,
                          title: widget.isHindi
                              ? 'नौकरी एवं व्यापार अवसर मार्केटप्लेस'
                              : 'Job & Business Marketplace',
                          reason: widget.isHindi
                              ? 'नाबालिग खातों के लिए पूर्णतः प्रतिबंधित (DPDP अधिनियम धारा 9 और बाल सुरक्षा नियम)।'
                              : 'Permanently blocked for Child accounts under Section 9 of the DPDPA, 2023 and child safety rules.',
                        ),
                      SizedBox(height: 16.h),

                      // Consent 5: Technical, Diagnostic & Usage / Corporate Audit / Child Blocked
                      if (_isCompany || _isAdult)
                        _buildConsentCard(
                          icon: Icons.insights_rounded,
                          title: _isCompany
                              ? (widget.isHindi
                                    ? 'कॉर्पोरेट सहमति ऑडिट लॉग व डायग्नोस्टिक्स'
                                    : 'Corporate Consent Audit Logs & Diagnostics')
                              : (widget.isHindi
                                    ? 'तकनीकी, डायग्नोस्टिक एवं उपयोग जानकारी'
                                    : 'Technical, Diagnostic & Usage Information'),
                          badge: _isCompany
                              ? (widget.isHindi
                                    ? 'DPDPA धारा 6(10) ऑडिट'
                                    : 'Compliance & Security')
                              : (widget.isHindi
                                    ? 'वैकल्पिक • स्थिरता व सुरक्षा'
                                    : 'Optional • Stability & Security'),
                          description: _isCompany
                              ? (widget.isHindi
                                    ? 'कॉर्पोरेट कंसोल सुरक्षा, स्थिरता और DPDPA धारा 6(10) अनुपालन ऑडिट लॉग (टाइमस्टैम्प, मास्क्ड IP, डिवाइस OS) के लिए तकनीकी जानकारी संसाधित करने की अनुमति देता है।'
                                    : 'Allows processing compliance audit metadata and technical diagnostics to maintain statutory DPDPA Sec. 6(10) records and workspace security.')
                              : (widget.isHindi
                                    ? 'ऐप की स्थिरता, सुरक्षा और सेवा सुधार के लिए प्रासंगिक तकनीकी, डायग्नोस्टिक और उपयोग जानकारी (जैसे OS विवरण व क्रैश लॉग) संसाधित करने की सहमति देता है।'
                                    : 'Consent to processing relevant technical, diagnostic, and usage information (OS details, crash logs, interactions) for stability, security, and service improvement.'),
                          actionNote: _isCompany
                              ? (widget.isHindi
                                    ? 'कार्रवाई: इसे बंद करने पर वैकल्पिक डायग्नोस्टिक्स बंद हो जाते हैं (वैधानिक लॉग सुरक्षित रहते हैं)।'
                                    : 'Action: Turning this off disables optional diagnostics while preserving statutory logs.')
                              : (widget.isHindi
                                    ? 'कार्रवाई: इसे बंद करने पर वैकल्पिक डायग्नोस्टिक और उपयोग विश्लेषण बंद हो जाता है।'
                                    : 'Action: Turning this off disables optional diagnostics and usage analytics.'),
                          isActive: _analyticsConsent,
                          accentColor: const Color(0xFF4FC3F7),
                          isUpdating:
                              _isUpdating && _updatingToggle == 'analytics',
                          onChanged: (val) {
                            _updateConsentOnToggle(
                              toggleKey: 'analytics',
                              newValue: val,
                            );
                          },
                        )
                      else
                        _buildDisabledForChildCard(
                          icon: Icons.insights_rounded,
                          title: widget.isHindi
                              ? 'व्यवहार विश्लेषण व YouTube कानून-जागरूकता लिंक'
                              : 'Behavioral Analytics & YouTube Links',
                          reason: widget.isHindi
                              ? 'चाइल्ड प्रोफाइल के लिए पूर्णतः अक्षम: कोई व्यवहार ट्रैकिंग नहीं और YouTube कानून-जागरूकता लिंक ब्लॉक हैं।'
                              : 'Permanently disabled for Child profiles: zero behavioral tracking/profiling and YouTube law-awareness links are blocked.',
                        ),
                      SizedBox(height: 24.h),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildConsentCard({
    required IconData icon,
    required String title,
    required String description,
    required String actionNote,
    required bool isActive,
    required Color accentColor,
    required ValueChanged<bool> onChanged,
    required bool isUpdating,
    String? badge,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: isActive ? accentColor.withValues(alpha: 0.4) : Colors.white12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.r),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accentColor, size: 20.sp),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    if (badge != null) ...[
                      SizedBox(height: 2.h),
                      Text(
                        badge,
                        style: GoogleFonts.outfit(
                          fontSize: 11.sp,
                          color: const Color(0xFFD4AF37),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isUpdating)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.w),
                  child: SizedBox(
                    width: 20.r,
                    height: 20.r,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: accentColor,
                    ),
                  ),
                )
              else
                Switch(
                  value: isActive,
                  activeColor: accentColor,
                  activeTrackColor: accentColor.withValues(alpha: 0.3),
                  inactiveThumbColor: Colors.white54,
                  inactiveTrackColor: Colors.white12,
                  onChanged: _isUpdating ? null : onChanged,
                ),
            ],
          ),
          SizedBox(height: 10.h),
          Text(
            description,
            style: GoogleFonts.outfit(
              fontSize: 12.sp,
              color: Colors.white70,
              height: 1.35,
            ),
          ),
          SizedBox(height: 8.h),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6.r),
            ),
            child: Text(
              actionNote,
              style: GoogleFonts.outfit(
                fontSize: 11.sp,
                color: isActive ? Colors.white60 : Colors.orangeAccent,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisabledForChildCard({
    required IconData icon,
    required String title,
    required String reason,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white38, size: 22.sp),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.outfit(
                          fontSize: 13.5.sp,
                          fontWeight: FontWeight.bold,
                          color: Colors.white60,
                        ),
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7.w,
                        vertical: 2.h,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6.r),
                      ),
                      child: Text(
                        'Locked / Disabled',
                        style: GoogleFonts.outfit(
                          fontSize: 10.sp,
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 6.h),
                Text(
                  reason,
                  style: GoogleFonts.outfit(
                    fontSize: 11.5.sp,
                    color: Colors.white38,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
