import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:track_loved/core/Utils/SosSessionStore.dart';
import 'package:track_loved/CustomScreen/CustomScreen.dart';
import 'package:track_loved/HomeScreen/NotificationScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Data/ResponseModel/trackFriendModel.dart';
import 'package:track_loved/DrawerScreen/provider/NetworkLocationPermissionsProvider.dart';

import '../core/Data/BodyModel/TriggerSosBodyModel.dart';
import '../core/Utils/ChildPendingApprovalHelper.dart';
import '../core/Utils/FcmNotificationService.dart';
import '../core/Utils/showMessage.dart';

class NetworkLocationPermissionsScreen extends ConsumerStatefulWidget {
  const NetworkLocationPermissionsScreen({super.key});

  @override
  ConsumerState<NetworkLocationPermissionsScreen> createState() =>
      _NetworkLocationPermissionsScreenState();
}

class _NetworkLocationPermissionsScreenState
    extends ConsumerState<NetworkLocationPermissionsScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  bool _isHindi = false;
  final Set<String> _updatingIds = {};
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    FcmNotificationService.childApprovalRefreshNotifier.addListener(
      _onChildApprovalResult,
    );
  }

  void _onChildApprovalResult() {
    if (!mounted) return;
    setState(() {});
    ref.invalidate(networkLocationPermissionsProvider);
  }

  void _onScroll() {
    if (_scrollController.hasClients) {
      final maxScroll = _scrollController.position.maxScrollExtent;
      final currentScroll = _scrollController.position.pixels;
      if (currentScroll >= maxScroll - 250) {
        ref
            .read(networkLocationPermissionsProvider(_searchQuery).notifier)
            .fetchNextPage();
      }
    }
  }

  /// Scroll-based pagination only fires when the user can scroll. If the
  /// loaded cards don't fill the screen yet, load the next page right away
  /// (after layout, so maxScrollExtent is up to date).
  void _loadMoreIfListDoesNotFillScreen(
    NetworkLocationPermissionsState? prev,
    NetworkLocationPermissionsState next,
  ) {
    final firstLoadFinished = prev?.isLoading == true && !next.isLoading;
    final gotNewItems = next.friends.length > (prev?.friends.length ?? 0);
    if (!(firstLoadFinished || gotNewItems)) return;
    if (next.isLoading || next.isLoadingMore || !next.hasNextPage) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        setState(() {
          _searchQuery = val.trim();
        });
      }
    });
  }

  @override
  void dispose() {
    FcmNotificationService.childApprovalRefreshNotifier.removeListener(
      _onChildApprovalResult,
    );
    _debounceTimer?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _getInitials(String name) {
    if (name.trim().isEmpty) return '?';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length > 1) {
      return (parts[0][0] + parts[1][0]).toUpperCase();
    }
    return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
  }

  Color _getAvatarColor(String name) {
    final colors = [
      const Color(0xFF1E88E5),
      const Color(0xFF43A047),
      const Color(0xFF8E24AA),
      const Color(0xFFE91E63),
      const Color(0xFF00897B),
      const Color(0xFFFB8C00),
      const Color(0xFF3949AB),
    ];
    if (name.isEmpty) return colors[0];
    final code = name.codeUnits.fold<int>(0, (prev, elem) => prev + elem);
    return colors[code % colors.length];
  }

  bool _isSosLoading = false;

  void _sendHelpAlertToMembers() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
          title: Text(
            _isHindi ? 'मदद की चेतावनी भेजें' : 'Send Help Alert',
            style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold),
          ),
          content: Text(
            _isHindi
                ? 'क्या आप सुनिश्चित हैं कि आप अपने सभी जुड़े हुए सदस्यों को यह संदेश भेजना चाहते हैं कि आपको मदद की आवश्यकता है?'
                : 'Are you sure you want to notify all connected members that you need help?',
            style: TextStyle(fontSize: 14.sp, color: Colors.black87),
          ),
          actionsPadding: EdgeInsets.symmetric(
            horizontal: 16.w,
            vertical: 12.h,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                _isHindi ? 'रद्द करें' : 'Cancel',
                style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.r),
                ),
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              ),
              onPressed: _triggerEmergencySos,
              child: Text(
                _isHindi ? 'हाँ, भेजें' : 'Yes, Send',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _triggerEmergencySos() async {
    Navigator.pop(context);

    setState(() {
      _isSosLoading = true;
    });

    showErrorSnackBar(
      _isHindi
          ? 'आपातकालीन एसओएस भेजा जा रहा है...'
          : 'Sending Emergency SOS alert...',
      context,
    );

    try {
      Position? position;

      // 1. Check and request permission if needed
      try {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
      } catch (_) {}

      // 2. Fetch fresh high-accuracy position (uses Google Fused Location,
      // giving sufficient time for the user to tap "Turn on" on the system dialog)
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          ),
        );
      } catch (_) {
        // Fallback A: Cached position
        try {
          position = await Geolocator.getLastKnownPosition();
        } catch (_) {}

        // Fallback B: Quick low-accuracy (Cell/WiFi)
        if (position == null) {
          try {
            position = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.low,
                timeLimit: Duration(seconds: 4),
              ),
            );
          } catch (_) {}
        }
      }

      // If location is still unavailable, notify user but do NOT block SOS (Emergency Fail-safe)
      if (position == null && mounted) {
        showErrorSnackBar(
          _isHindi
              ? 'स्थान उपलब्ध नहीं है, बिना जीपीएस के आपातकालीन एसओएस भेजा जा रहा है...'
              : 'GPS unavailable. Sending Emergency SOS without location...',
          context,
        );
      }

      final body = TriggerSosBodyModel(
        latitude: position?.latitude,
        longitude: position?.longitude,
        triggerType: "APP_BUTTON",
        batteryPercentage: 70,
      );

      final response = await ref.read(authServiceProvider).triggerSosData(body);

      if (response.success == true) {
        // Keep sending live location to the SOS session after the alert;
        // without this, receivers only ever see the trigger-time location.
        await SosSessionStore.markActive(response.data?.sosId);
      }

      if (!mounted) return;

      if (response.success == true) {
        showSuccessSnackBar(
          response.message ??
              (_isHindi
                  ? 'आपातकालीन एसओएस अलर्ट सफलतापूर्वक भेजा गया!'
                  : 'Emergency SOS alert triggered successfully!'),
          context,
        );
      } else {
        showErrorSnackBar(
          response.message ??
              (_isHindi
                  ? 'एसओएस भेजने में विफल रहा।'
                  : 'Failed to trigger SOS alert.'),
          context,
        );
      }
    } catch (e) {
      if (!mounted) return;
    } finally {
      if (mounted) {
        setState(() {
          _isSosLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locationState = ref.watch(
      networkLocationPermissionsProvider(_searchQuery),
    );
    ref.listen(
      networkLocationPermissionsProvider(_searchQuery),
      _loadMoreIfListDoesNotFillScreen,
    );
    final friends = locationState.friends;
    final isCompany =
        Hive.isBoxOpen('userdata') &&
        Hive.box('userdata').get('role')?.toString().trim().toLowerCase() ==
            'company';
    final activeCount = friends
        .where((u) => u.sharingMyLocation == true)
        .length;

    // Filter list based on search query matching friend name locally as well
    final filteredFriends = friends.where((item) {
      if (_searchQuery.isEmpty) return true;
      final name = item.friend?.name ?? '';
      return name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF002E29),
      key: _scaffoldKey,
      drawer: AppDrawer(isHindi: _isHindi),
      appBar: AppBarScreen(
        titleEn: "Network Location Permissions",
        titleHi: "नेटवर्क स्थान अनुमतियाँ",
        isHindi: _isHindi,
        onLanguageChanged: (value) {
          setState(() {
            _isHindi = value;
          });
        },
        onNotificationPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => NotificationScreen()),
          );
        },
      ),

      floatingActionButton: isCompany
          ? null
          : FloatingActionButton.extended(
              onPressed: _isSosLoading ? null : _sendHelpAlertToMembers,
              backgroundColor: Colors.red.shade700,
              icon: _isSosLoading
                  ? SizedBox(
                      width: 20.w,
                      height: 20.w,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(Icons.sos, color: Colors.white, size: 22.sp),
              label: Text(
                _isSosLoading
                    ? (_isHindi ? 'भेज रहे हैं...' : 'Sending...')
                    : (_isHindi ? 'मदद चाहिए' : 'Need Help'),
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14.sp,
                ),
              ),
            ),

      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(networkLocationPermissionsProvider);
          await ref
              .read(networkLocationPermissionsProvider(_searchQuery).notifier)
              .refresh();
        },
        color: const Color(0xFF0B4F4A),
        child: SafeArea(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 500),
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Title inside body
                  Text(
                    _isHindi
                        ? 'नेटवर्क स्थान\nअनुमतियाँ'
                        : 'Network Location\nPermissions',
                    style: TextStyle(
                      fontSize: 20.sp,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                  SizedBox(height: 14.h),

                  // Search Bar
                  Container(
                    height: 48.h,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24.r),
                      border: Border.all(color: const Color(0xFFDCDFE4)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    padding: EdgeInsets.symmetric(horizontal: 14.w),
                    alignment: Alignment.center,
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      style: TextStyle(fontSize: 15.sp, color: Colors.black87),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 10.h),
                        hintText: _isHindi ? 'नाम खोजें' : 'Search Name',
                        hintStyle: TextStyle(
                          color: Colors.black45,
                          fontSize: 14.sp,
                        ),
                        border: InputBorder.none,
                        prefixIcon: Icon(
                          Icons.search,
                          color: Colors.black45,
                          size: 20.sp,
                        ),
                        prefixIconConstraints: BoxConstraints(
                          minWidth: 32.w,
                          minHeight: 32.h,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.clear,
                                  size: 18.sp,
                                  color: Colors.black45,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  SizedBox(height: 14.h),

                  // User Cards List or Loader
                  Expanded(
                    child:
                        locationState.isLoading && locationState.friends.isEmpty
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          )
                        : (locationState.errorMessage != null &&
                              locationState.friends.isEmpty)
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(height: 80.h),
                              Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.person_search_outlined,
                                      size: 54.sp,
                                      color: Colors.white38,
                                    ),
                                    SizedBox(height: 12.h),
                                    Text(
                                      locationState.errorMessage!,
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 14.sp,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : filteredFriends.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(height: 80.h),
                              Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.person_search_outlined,
                                      size: 54.sp,
                                      color: Colors.white38,
                                    ),
                                    SizedBox(height: 12.h),
                                    Text(
                                      _isHindi
                                          ? 'कोई स्वीकृत कनेक्शन नहीं मिला'
                                          : 'No accepted connections found',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 14.sp,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            // Space so the last card can scroll above the
                            // "Need Help" SOS button instead of hiding behind it
                            padding: EdgeInsets.only(bottom: 90.h),
                            itemCount:
                                filteredFriends.length +
                                (locationState.isLoadingMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index == filteredFriends.length) {
                                return Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16.h),
                                  child: const Center(
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                    ),
                                  ),
                                );
                              }
                              return _buildUserCard(filteredFriends[index]);
                            },
                          ),
                  ),
                  // Center(
                  //   child: Padding(
                  //     padding: EdgeInsets.symmetric(vertical: 8.h),
                  //     child: Column(
                  //       mainAxisSize: MainAxisSize.min,
                  //       children: [
                  //         Text(
                  //           _isHindi ? 'सक्रिय कनेक्शन' : 'ACTIVE CONNECTIONS',
                  //           style: TextStyle(
                  //             fontSize: 12.5.sp,
                  //             fontWeight: FontWeight.w600,
                  //             color: Colors.white,
                  //             letterSpacing: 0.8,
                  //           ),
                  //         ),
                  //         SizedBox(height: 4.h),
                  //         Text(
                  //           '$activeCount',
                  //           style: TextStyle(
                  //             fontSize: 18.sp,
                  //             fontWeight: FontWeight.bold,
                  //             color: Colors.white,
                  //           ),
                  //         ),
                  //       ],
                  //     ),
                  //   ),
                  // ),
                  // Save Permissions Button
                  // Padding(
                  //   padding: EdgeInsets.only(bottom: 16.h, top: 4.h),
                  //   child: SizedBox(
                  //     width: double.infinity,
                  //     height: 48.h,
                  //     child: ElevatedButton(
                  //       onPressed: () {
                  //         ScaffoldMessenger.of(context).showSnackBar(
                  //           SnackBar(
                  //             content: Text(
                  //               _isHindi
                  //                   ? 'अनुमतियाँ सफलतापूर्वक सहेजी गईं!'
                  //                   : 'Permissions saved successfully!',
                  //               style: TextStyle(fontSize: 13.5.sp),
                  //             ),
                  //             backgroundColor: const Color(0xFF0B4F4A),
                  //           ),
                  //         );
                  //       },
                  //       style: ElevatedButton.styleFrom(
                  //         backgroundColor: const Color(0xFF0B4F4A),
                  //         elevation: 0,
                  //         shape: RoundedRectangleBorder(
                  //           borderRadius: BorderRadius.circular(24.r),
                  //         ),
                  //       ),
                  //       child: Text(
                  //         _isHindi ? 'अनुमतियाँ सहेजें' : 'Save Permissions',
                  //         style: TextStyle(
                  //           color: Colors.white,
                  //           fontWeight: FontWeight.w600,
                  //           fontSize: 15.sp,
                  //         ),
                  //       ),
                  //     ),
                  //   ),
                  // ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmLocationPermissionDialog(String friendName) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
          title: Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                color: const Color(0xFF0B4F4A),
                size: 24.sp,
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  _isHindi ? 'स्थान अनुमति दें?' : 'Share Location?',
                  style: TextStyle(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            _isHindi
                ? 'जब आप स्पष्ट रूप से लोकेशन की अनुमति देते हैं, तो हम लाइव लोकेशन कोऑर्डिनेट्स, टाइमस्टैम्प, जियोफेंस/बाउंड्री की स्थिति और SOS इमरजेंसी ट्रिगर्स इकट्ठा करेंगे। हम यह जानकारी केवल उन संपर्कों (कॉन्टेक्ट्स) के साथ साझा करेंगे जिन्हें आपने अपनी सुरक्षा के लिए विशेष रूप से अधिकृत किया है।'
                : 'We will collect Live location coordinates, timestamps, geofence/boundary status, and SOS emergency triggers when you explicitly enable location permissions and share solely with contacts you expressly authorize for your safety purposes.',
            style: TextStyle(fontSize: 14.sp, color: Colors.black87),
          ),
          actionsPadding: EdgeInsets.symmetric(
            horizontal: 16.w,
            vertical: 12.h,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                _isHindi ? 'नहीं' : 'No',
                style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0B4F4A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8.r),
                ),
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                _isHindi ? 'हाँ, अनुमति दें' : 'Yes, Allow',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  Widget _buildUserCard(FriendElement item) {
    final friend = item.friend;
    final friendId = friend?.id ?? '';
    final name = friend?.name ?? 'Unknown';
    final profileImage = friend?.profileImage?.trim();
    final isShared = item.sharingMyLocation ?? false;
    final isPendingParentApproval =
        ChildPendingApprovalHelper.isLocationPending(
          friendId,
          currentServerValue: isShared,
        );
    final avatarColor = _getAvatarColor(name);

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFDCDFE4), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22.r,
            backgroundColor: avatarColor,
            backgroundImage: (profileImage != null && profileImage.isNotEmpty)
                ? NetworkImage(profileImage)
                : null,
            child: (profileImage == null || profileImage.isEmpty)
                ? Text(
                    _getInitials(name),
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14.sp,
                    ),
                  )
                : null,
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 2.h),
                Text(
                  isPendingParentApproval
                      ? (_isHindi
                            ? 'माता-पिता की अनुमति लंबित है'
                            : 'Waiting for parent approval')
                      : isShared
                      ? (_isHindi
                            ? 'ट्रैक नेटवर्क पर स्थान साझा किया गया'
                            : 'Location shared on Track Network')
                      : (_isHindi
                            ? 'ट्रैक नेटवर्क पर स्थान छिपा हुआ है'
                            : 'Location hidden on Track Network'),
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w500,
                    color: isPendingParentApproval
                        ? const Color(0xFFE6A100)
                        : isShared
                        ? const Color(0xFF2E7D32)
                        : const Color(0xFFC62828),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: isPendingParentApproval
                ? () {
                    showSuccessSnackBar(
                      _isHindi
                          ? 'अनुमति अनुरोध पहले ही आपके माता-पिता को भेजा जा चुका है।'
                          : 'Approval request already sent to your parent. Please wait.',
                    );
                  }
                : null,
            child: IgnorePointer(
              ignoring: isPendingParentApproval,
              child: Transform.scale(
                scale: 0.85,
                child: Switch(
                  value: isShared,
                  activeTrackColor: const Color(0xFF0B4F4A),
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: const Color(0xFFB0BEC5),
                  trackOutlineColor: WidgetStateProperty.all(
                    Colors.transparent,
                  ),
                  // Ignore taps while the previous request is running or pending parent approval.
                  onChanged:
                      (_updatingIds.contains(friend?.id) ||
                          isPendingParentApproval)
                      ? null
                      : (bool value) async {
                          final id = friend?.id;
                          if (id == null) return;
                          if (value) {
                            final confirmed =
                                await _confirmLocationPermissionDialog(name);
                            if (!confirmed || !mounted) return;
                          }
                          final previous = item.sharingMyLocation ?? false;
                          final isChildAccount =
                              Hive.isBoxOpen('userdata') &&
                              Hive.box('userdata')
                                      .get('role')
                                      ?.toString()
                                      .trim()
                                      .toLowerCase() ==
                                  'child';
                          setState(() {
                            if (!isChildAccount) {
                              item.sharingMyLocation = value;
                            }
                            _updatingIds.add(id);
                          });
                          if (!isChildAccount) {
                            ref
                                .read(
                                  networkLocationPermissionsProvider(
                                    _searchQuery,
                                  ).notifier,
                                )
                                .updateFriendSharingLocally(id, value);
                          }
                          try {
                            final res = await ref
                                .read(authServiceProvider)
                                .locationSharing(id: id, value: value);
                            final isApprovalRequired =
                                res is Map &&
                                res['parentApprovalRequired'] == true;
                            if (isApprovalRequired) {
                              await ChildPendingApprovalHelper.markLocationPending(
                                id,
                                previous: previous,
                                requested: value,
                              );
                              if (mounted) {
                                setState(
                                  () => item.sharingMyLocation = previous,
                                );
                              }
                              ref
                                  .read(
                                    networkLocationPermissionsProvider(
                                      _searchQuery,
                                    ).notifier,
                                  )
                                  .updateFriendSharingLocally(id, previous);
                              final serverMsg = res['message']
                                  ?.toString()
                                  .trim();
                              showSuccessSnackBar(
                                (serverMsg != null && serverMsg.isNotEmpty)
                                    ? serverMsg
                                    : (_isHindi
                                          ? 'अनुमति अनुरोध आपके माता-पिता को भेज दिया गया है।'
                                          : 'Approval request sent to your parent.'),
                              );
                            } else if (isChildAccount) {
                              if (mounted) {
                                setState(() => item.sharingMyLocation = value);
                              }
                              ref
                                  .read(
                                    networkLocationPermissionsProvider(
                                      _searchQuery,
                                    ).notifier,
                                  )
                                  .updateFriendSharingLocally(id, value);
                            }
                          } catch (_) {
                            // Server rejected it: put the switch back to the
                            // state the server still has.
                            if (mounted) {
                              setState(() => item.sharingMyLocation = previous);
                            }
                            ref
                                .read(
                                  networkLocationPermissionsProvider(
                                    _searchQuery,
                                  ).notifier,
                                )
                                .updateFriendSharingLocally(id, previous);
                          } finally {
                            if (mounted) {
                              setState(() => _updatingIds.remove(id));
                            }
                          }
                        },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
