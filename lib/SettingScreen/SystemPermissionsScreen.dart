import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:track_loved/core/Utils/BackgroundLocationService.dart';

class SystemPermissionsScreen extends StatefulWidget {
  final bool isHindi;

  const SystemPermissionsScreen({super.key, this.isHindi = false});

  @override
  State<SystemPermissionsScreen> createState() => _SystemPermissionsScreenState();
}

class _SystemPermissionsScreenState extends State<SystemPermissionsScreen> with WidgetsBindingObserver {
  PermissionStatus _locationStatus = PermissionStatus.denied;
  PermissionStatus _backgroundLocationStatus = PermissionStatus.denied;
  PermissionStatus _contactsStatus = PermissionStatus.denied;
  bool _isBatteryUnrestricted = true;
  bool _isLoading = true;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissions();
    }
  }

  Future<void> _checkPermissions() async {
    setState(() => _isLoading = true);
    final loc = await Permission.location.status;
    final bgLoc = await Permission.locationAlways.status;
    final contacts = await Permission.contacts.status;
    final batteryOk = _isAndroid
        ? await BackgroundLocationService.isIgnoringBatteryOptimizations()
        : true;

    if (!mounted) return;
    setState(() {
      _locationStatus = loc;
      _backgroundLocationStatus = bgLoc;
      _contactsStatus = contacts;
      _isBatteryUnrestricted = batteryOk;
      _isLoading = false;
    });
  }

  String _getStatusLabel(PermissionStatus status) {
    if (status.isGranted) {
      return widget.isHindi ? 'सक्रिय (ENABLED)' : 'ENABLED';
    } else if (status.isPermanentlyDenied) {
      return widget.isHindi ? 'स्थायी रूप से अस्वीकृत' : 'PERMANENTLY DENIED';
    } else if (status.isRestricted) {
      return widget.isHindi ? 'प्रतिबंधित (RESTRICTED)' : 'RESTRICTED';
    }
    return widget.isHindi ? 'अस्वीकृत / बंद' : 'DISABLED / NOT GRANTED';
  }

  Color _getStatusColor(PermissionStatus status) {
    if (status.isGranted) return const Color(0xFF00E676);
    if (status.isPermanentlyDenied) return Colors.redAccent;
    return Colors.orangeAccent;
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
          widget.isHindi ? 'डिवाइस हार्डवेयर अनुमतियां' : 'System Hardware Permissions',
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
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Info Banner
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
                    border: Border.all(color: brandGold.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.phonelink_setup_rounded, color: brightGold, size: 20.sp),
                          SizedBox(width: 8.w),
                          Text(
                            widget.isHindi
                                ? 'डिवाइस हार्डवेयर अनुमतियां 📱'
                                : 'Device Hardware Permissions 📱',
                            style: GoogleFonts.outfit(
                              color: brightGold,
                              fontWeight: FontWeight.bold,
                              fontSize: 14.sp,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        widget.isHindi
                            ? 'यह पृष्ठ आपके डिवाइस-स्तरीय OS अनुमतियों की स्थिति प्रदर्शित करता है। DPDP अधिनियम के तहत, आपको इन्हें किसी भी समय रद्द करने की पूर्ण स्वायत्तता है।'
                            : 'This screen displays hardware OS-level parameters. Under the DPDP Act, 2023, you have full autonomy to revoke device permissions at any time via system settings.',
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

                if (_isLoading)
                  Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.r),
                      child: const CircularProgressIndicator(color: brightGold),
                    ),
                  )
                else ...[
                  // Permission 1: GPS Location Access
                  _buildPermissionCard(
                    icon: Icons.location_on_rounded,
                    title: widget.isHindi ? 'जीपीएस लोकेशन एक्सेस (GPS Location)' : 'GPS Location Access',
                    status: _locationStatus,
                    purpose: widget.isHindi
                        ? 'उद्देश्य: केवल आपके द्वारा अधिकृत सर्कल सदस्यों को वास्तविक समय में आपके सटीक निर्देशांक प्रसारित करने के लिए।'
                        : 'Purpose: To broadcast real-time precise coordinates exclusively to your authorized circle.',
                    revokeInstruction: widget.isHindi
                        ? 'रद्द करने का तरीका: नीचे "ओपन सिस्टम सेटिंग्स" पर टैप करें -> Permissions -> Location -> "Don\'t Allow" चुनें।'
                        : 'How to Revoke: Tap below to open your OS Device Settings app -> Permissions -> Location -> Select "Don\'t Allow".',
                  ),
                  SizedBox(height: 16.h),

                  // Permission 2: Background Location ("Allow all the time")
                  _buildPermissionCard(
                    icon: Icons.my_location_rounded,
                    title: widget.isHindi
                        ? 'बैकग्राउंड लोकेशन ("Allow all the time")'
                        : 'Background Location ("Allow all the time")',
                    status: _backgroundLocationStatus,
                    purpose: widget.isHindi
                        ? 'उद्देश्य: ऐप बंद या रीसेंट ऐप्स से हटाने के बाद भी लाइव लोकेशन शेयरिंग और SOS सुरक्षा अलर्ट सक्रिय रखने के लिए।'
                        : 'Purpose: Keeps live location sharing and SOS safety alerts active even when the app is closed or swiped from Recent Apps.',
                    revokeInstruction: widget.isHindi
                        ? 'चालू/बंद करने का तरीका: सिस्टम सेटिंग्स -> Permissions -> Location -> "Allow all the time" चुनें।'
                        : 'How to Manage: Device Settings -> Permissions -> Location -> Select "Allow all the time".',
                    actionLabel: _backgroundLocationStatus.isGranted
                        ? null
                        : (widget.isHindi
                              ? 'बैकग्राउंड लोकेशन चालू करें'
                              : 'Enable Background Location'),
                    onActionTap: _backgroundLocationStatus.isGranted
                        ? null
                        : () async {
                            if (_backgroundLocationStatus.isPermanentlyDenied) {
                              await openAppSettings();
                            } else {
                              await BackgroundLocationService.requestBackgroundLocationWithDisclosure(
                                context,
                                isHindi: widget.isHindi,
                              );
                            }
                            if (mounted) _checkPermissions();
                          },
                  ),
                  SizedBox(height: 16.h),

                  // Battery Optimization Card (Android only)
                  if (_isAndroid) ...[
                    _buildBatteryOptimizationCard(),
                    SizedBox(height: 16.h),
                  ],

                  // Permission 3: Contacts / Address Book
                  _buildPermissionCard(
                    icon: Icons.contacts_rounded,
                    title: widget.isHindi
                        ? 'संपर्क / पता पुस्तिका (Contacts Access)'
                        : 'Contacts / Address Book Access',
                    status: _contactsStatus,
                    purpose: widget.isHindi
                        ? 'उद्देश्य: स्थानीय रूप से संपर्कों को लोड करने के लिए ताकि आप चुनिंदा संपर्कों को ट्रैकिंग अनुमति दे सकें (संपर्क सर्वर पर अपलोड नहीं होते)।'
                        : 'Purpose: Used to locally pull mobile records so you can selectively assign tracking paths (never uploaded to servers).',
                    revokeInstruction: widget.isHindi
                        ? 'रद्द करने का तरीका: नीचे "ओपन सिस्टम सेटिंग्स" पर टैप करें -> Permissions -> Contacts -> "Don\'t Allow" चुनें।'
                        : 'How to Revoke: Tap below to open your OS Device Settings app -> Permissions -> Contacts -> Select "Don\'t Allow".',
                  ),
                  SizedBox(height: 32.h),

                  // Open System OS Settings Button
                  SizedBox(
                    width: double.infinity,
                    height: 48.h,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brightGold,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      icon: Icon(Icons.settings_outlined, color: const Color(0xFF0F3D38), size: 20.sp),
                      label: Text(
                        widget.isHindi
                            ? '⚙️ सिस्टम OS सेटिंग्स पैनल खोलें'
                            : '⚙️ Open System OS Settings Panel',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF0F3D38),
                          fontWeight: FontWeight.bold,
                          fontSize: 14.sp,
                        ),
                      ),
                      onPressed: () async {
                        await openAppSettings();
                      },
                    ),
                  ),
                  SizedBox(height: 24.h),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBatteryOptimizationCard() {
    final statusColor = _isBatteryUnrestricted
        ? const Color(0xFF00E676)
        : Colors.orangeAccent;
    final statusLabel = _isBatteryUnrestricted
        ? (widget.isHindi ? 'अप्रतिबंधित (UNRESTRICTED)' : 'UNRESTRICTED')
        : (widget.isHindi ? 'प्रतिबंधित (OPTIMIZED)' : 'OPTIMIZED');

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.r),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.battery_saver_rounded, color: statusColor, size: 20.sp),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Text(
                  widget.isHindi
                      ? 'बैटरी ऑप्टिमाइज़ेशन (Battery Optimization)'
                      : 'Battery Optimization',
                  style: GoogleFonts.outfit(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6.r),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5), width: 0.8),
                ),
                child: Text(
                  statusLabel,
                  style: GoogleFonts.outfit(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Text(
            widget.isHindi
                ? 'उद्देश्य: Android/OEM बैटरी सेवर (Redmi, Oppo, Vivo, Realme, Samsung आदि) को बैकग्राउंड लोकेशन सर्विस बंद करने से रोकने के लिए इसे "Unrestricted" रखें।'
                : 'Purpose: Set to "Unrestricted" so Android/OEM battery savers (Redmi, Oppo, Vivo, Realme, Samsung, etc.) do not stop live location tracking in the background.',
            style: GoogleFonts.outfit(
              fontSize: 12.sp,
              color: Colors.white70,
              height: 1.35,
            ),
          ),
          if (!_isBatteryUnrestricted) ...[
            SizedBox(height: 10.h),
            SizedBox(
              width: double.infinity,
              height: 40.h,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD4AF37),
                  side: const BorderSide(color: Color(0xFFD4AF37)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                ),
                icon: Icon(Icons.bolt_rounded, size: 18.sp),
                label: Text(
                  widget.isHindi
                      ? 'बैटरी प्रतिबंध हटाएं (Unrestricted)'
                      : 'Allow Unrestricted Battery',
                  style: GoogleFonts.outfit(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () async {
                  await BackgroundLocationService.requestIgnoreBatteryOptimizations();
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPermissionCard({
    required IconData icon,
    required String title,
    required PermissionStatus status,
    required String purpose,
    required String revokeInstruction,
    String? actionLabel,
    VoidCallback? onActionTap,
  }) {
    final statusColor = _getStatusColor(status);
    final statusLabel = _getStatusLabel(status);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.r),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: statusColor, size: 20.sp),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6.r),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5), width: 0.8),
                ),
                child: Text(
                  statusLabel,
                  style: GoogleFonts.outfit(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Text(
            purpose,
            style: GoogleFonts.outfit(
              fontSize: 12.sp,
              color: Colors.white70,
              height: 1.35,
            ),
          ),
          SizedBox(height: 8.h),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(8.r),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: const Color(0xFFD4AF37), size: 15.sp),
                SizedBox(width: 6.w),
                Expanded(
                  child: Text(
                    revokeInstruction,
                    style: GoogleFonts.outfit(
                      fontSize: 11.sp,
                      color: Colors.white60,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onActionTap != null) ...[
            SizedBox(height: 10.h),
            SizedBox(
              width: double.infinity,
              height: 40.h,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD4AF37),
                  side: const BorderSide(color: Color(0xFFD4AF37)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                ),
                icon: Icon(Icons.security_rounded, size: 18.sp),
                label: Text(
                  actionLabel,
                  style: GoogleFonts.outfit(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: onActionTap,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
