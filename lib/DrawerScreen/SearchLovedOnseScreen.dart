import 'dart:async';
import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:track_loved/core/Utils/SosSessionStore.dart';
import 'package:track_loved/CustomScreen/CustomScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Data/ResponseModel/LocationSharingReceivedResModel.dart';
import 'package:track_loved/core/Utils/AddressText.dart';
import 'package:track_loved/core/Utils/showMessage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:track_loved/core/Data/BodyModel/TriggerSosBodyModel.dart';
import 'package:url_launcher/url_launcher.dart';

import '../HomeScreen/NotificationScreen.dart';
import 'LiveLocationMapScreen.dart';
import 'provider/searchLovedProvider.dart';

class SearchLovedOnesScreen extends ConsumerStatefulWidget {
  const SearchLovedOnesScreen({super.key});

  @override
  ConsumerState<SearchLovedOnesScreen> createState() =>
      _SearchLovedOnesScreenState();
}

class _SearchLovedOnesScreenState extends ConsumerState<SearchLovedOnesScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;
  Timer? _autoRefreshTimer;

  bool _isHindi = false;
  String _searchQuery = '';
  bool _isSosLoading = false;

  @override
  void initState() {
    super.initState();
    // Auto-refresh the list every 15 seconds so moved positions update automatically
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) {
        ref.invalidate(searchLovedProvider);
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    ref.invalidate(searchLovedProvider);
    await ref.read(searchLovedProvider(_searchQuery).future);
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

  String _formatDateTime(DateTime? date) {
    if (date == null) return _isHindi ? 'उपलब्ध नहीं' : 'Not available';
    final local = date.toLocal();
    final timeStr =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final dateStr =
        '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
    return '$dateStr $timeStr';
  }

  bool _isLocationActive(LocationSharingUser user) {
    if (user.access == false) return false;
    if (user.updatedAt == null) return false;
    final now = DateTime.now().toUtc();
    final updateUtc = user.updatedAt!.isUtc
        ? user.updatedAt!
        : user.updatedAt!.toUtc();
    final diff = now.difference(updateUtc).abs();
    return diff.inMinutes < 10;
  }

  void _viewLocationOnGoogleMap(LocationSharingUser user) {
    final lat = user.latitude;
    final lng = user.longitude;
    final targetId = user.userId;

    if (lat == null || lng == null) {
      if (mounted) {
        showErrorSnackBar(
          _isHindi
              ? 'स्थान निर्देशांक उपलब्ध नहीं हैं'
              : 'Location coordinates not available',
          context,
        );
      }
      return;
    }

    // 1. Immediately launch Google Maps in Directions Route Overview mode (shows route options + Start button)
    // Old link (kept as comment as requested):
    // final oldUri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    final dirUri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );
    final searchUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );

    void showMapError() {
      if (mounted) {
        showErrorSnackBar(
          _isHindi ? 'त्रुटि उत्पन्न हुई' : 'Error opening Google Maps',
          context,
        );
      }
    }

    Future<bool> tryLaunch(Uri u) async {
      try {
        return await launchUrl(u, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    }

    void openMapDirections() async {
      final dirSuccess = await tryLaunch(dirUri);
      if (!dirSuccess) {
        final searchSuccess = await tryLaunch(searchUri);
        if (!searchSuccess) {
          showMapError();
        }
      }
    }

    openMapDirections();

    // 2. Send location-view notification in background asynchronously without blocking navigation
    if (targetId != null && targetId.isNotEmpty) {
      try {
        final authService = ref.read(authServiceProvider);
        authService
            .sendNotificationByIdData(id: targetId)
            .then((_) {})
            .catchError((e) {
              debugPrint('[LocationView] Error sending view notification: $e');
            });
      } catch (e) {
        debugPrint('[LocationView] Error dispatching view notification: $e');
      }
    }
  }

  // Function to send help alert to all connected members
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
      showErrorSnackBar(
        _isHindi
            ? 'त्रुटि: ${e.toString()}'
            : 'Failed to trigger SOS: ${e.toString()}',
        context,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSosLoading = false;
        });
      }
    }
  }

  void _showLocationDetails(LocationSharingUser user) {
    final name = (user.name != null && user.name!.trim().isNotEmpty)
        ? user.name!
        : (_isHindi ? 'अनाम मित्र' : 'Unknown Friend');
    final lat = user.latitude;
    final lng = user.longitude;
    final hasCoordinates = lat != null && lng != null;
    final hasAccess = user.access != false;
    final isActive = _isLocationActive(user);
    final canViewMap = hasAccess && hasCoordinates;
    final coordinatesText = hasCoordinates
        ? 'Lat: ${lat.toStringAsFixed(4)}, Lng: ${lng.toStringAsFixed(4)}'
        : (_isHindi ? 'स्थान उपलब्ध नहीं' : 'Location not available');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            ),
            padding: EdgeInsets.only(
              left: 20.w,
              right: 20.w,
              top: 20.h,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20.h,
            ),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24.r,
                        backgroundColor:
                            (user.profileImage != null &&
                                user.profileImage!.isNotEmpty)
                            ? Colors.transparent
                            : _getAvatarColor(name),
                        backgroundImage:
                            (user.profileImage != null &&
                                user.profileImage!.isNotEmpty)
                            ? NetworkImage(user.profileImage!)
                            : null,
                        child:
                            (user.profileImage == null ||
                                user.profileImage!.isEmpty)
                            ? Text(
                                _getInitials(name),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15.sp,
                                ),
                              )
                            : null,
                      ),
                      SizedBox(width: 14.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontSize: 18.sp,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            SizedBox(height: 2.h),
                            AddressText(
                              latitude: lat,
                              longitude: lng,
                              isHindi: _isHindi,
                              unavailableText: coordinatesText,
                              style: TextStyle(
                                color: Colors.black54,
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, size: 22.sp),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  Divider(height: 24.h),
                  Container(
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F8FB),
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(color: const Color(0xFFDCDFE4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.gps_fixed,
                              size: 16.sp,
                              color: const Color(0xFF0B4F4A),
                            ),
                            SizedBox(width: 8.w),
                            Expanded(
                              child: Text(
                                _isHindi
                                    ? 'सटीक लाइव स्थान'
                                    : 'Precise Live Location',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.sp,
                                  color: Colors.black87,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 8.h),
                        if (hasCoordinates) ...[
                          AddressText(
                            latitude: lat,
                            longitude: lng,
                            isHindi: _isHindi,
                            style: TextStyle(
                              color: Colors.black87,
                              fontSize: 12.5.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          SizedBox(height: 6.h),
                        ],
                        Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8.sp,
                              color: isActive
                                  ? const Color(0xFF2E7D32)
                                  : const Color(0xFFC62828),
                            ),
                            SizedBox(width: 6.w),
                            Expanded(
                              child: Text(
                                isActive
                                    ? (_isHindi
                                          ? 'स्थान सक्रिय (लाइव)'
                                          : 'Location Active (Live)')
                                    : (user.updatedAt != null
                                          ? (_isHindi
                                                ? 'स्थान निष्क्रिय (अंतिम अपडेट: ${_formatDateTime(user.updatedAt)})'
                                                : 'Location Inactive (Last updated: ${_formatDateTime(user.updatedAt)})')
                                          : (_isHindi
                                                ? 'स्थान निष्क्रिय'
                                                : 'Location Inactive')),
                                style: TextStyle(
                                  color: isActive
                                      ? const Color(0xFF2E7D32)
                                      : const Color(0xFFC62828),
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 18.h),
                  SizedBox(
                    width: double.infinity,
                    height: 48.h,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0B4F4A),
                        disabledBackgroundColor: const Color(0xFFB0BEC5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24.r),
                        ),
                      ),
                      icon: Icon(Icons.radar, color: Colors.white, size: 20.sp),
                      label: Text(
                        _isHindi
                            ? 'लाइव ट्रैकिंग मैप देखें'
                            : 'View Live Tracking Map',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5.sp,
                        ),
                      ),
                      onPressed: !canViewMap
                          ? null
                          : () {
                              final targetId = user.userId;
                              if (targetId != null && targetId.isNotEmpty) {
                                try {
                                  final authService = ref.read(
                                    authServiceProvider,
                                  );
                                  authService
                                      .sendNotificationByIdData(id: targetId)
                                      .then((_) {})
                                      .catchError((e) {
                                        log(
                                          '[LocationView] Error sending view notification: $e',
                                        );
                                      });
                                } catch (e) {
                                  log(
                                    '[LocationView] Error dispatching view notification: $e',
                                  );
                                }
                              }
                              Navigator.pop(context);
                              ref.invalidate(searchLovedProvider);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => LiveLocationMapScreen(
                                    user: user,
                                    isHindi: _isHindi,
                                  ),
                                ),
                              );
                            },
                    ),
                  ),
                  SizedBox(height: 10.h),
                  SizedBox(
                    width: double.infinity,
                    height: 46.h,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0B4F4A),
                        side: const BorderSide(
                          color: Color(0xFF0B4F4A),
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24.r),
                        ),
                      ),
                      icon: Icon(Icons.map, size: 19.sp),
                      label: Text(
                        _isHindi
                            ? 'गूगल मैप्स में खोलें'
                            : 'Open in Google Maps',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5.sp,
                        ),
                      ),
                      onPressed: !canViewMap
                          ? null
                          : () {
                              _viewLocationOnGoogleMap(user);
                              Navigator.pop(context);
                              ref.invalidate(searchLovedProvider);
                            },
                    ),
                  ),
                  SizedBox(height: 8.h),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final searchLovedState = ref.watch(searchLovedProvider(_searchQuery));

    return Scaffold(
      backgroundColor: const Color(0xFF002E29),
      key: _scaffoldKey,
      drawer: AppDrawer(isHindi: _isHindi),

      // Floating Action Button for Help Alert
      // floatingActionButton: FloatingActionButton.extended(
      //   onPressed: _isSosLoading ? null : _sendHelpAlertToMembers,
      //   backgroundColor: Colors.red.shade700,
      //   icon: _isSosLoading
      //       ? SizedBox(
      //           width: 20.w,
      //           height: 20.w,
      //           child: const CircularProgressIndicator(
      //             strokeWidth: 2,
      //             color: Colors.white,
      //           ),
      //         )
      //       : Icon(Icons.sos, color: Colors.white, size: 22.sp),
      //   label: Text(
      //     _isSosLoading
      //         ? (_isHindi ? 'भेज रहे हैं...' : 'Sending...')
      //         : (_isHindi ? 'मदद चाहिए' : 'Need Help'),
      //     style: TextStyle(
      //       color: Colors.white,
      //       fontWeight: FontWeight.bold,
      //       fontSize: 14.sp,
      //     ),
      //   ),
      // ),
      appBar: AppBarScreen(
        titleEn: 'Track Loved Ones',
        titleHi: 'प्रियजनों की खोज करें',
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
            MaterialPageRoute(builder: (context) => NotificationScreen()),
          );
        },
      ),
      body: SafeArea(
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 500),
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isHindi
                      ? 'प्रियजनों का लाइव स्थान'
                      : 'Live Location of\nLoved Ones',
                  style: TextStyle(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.25,
                  ),
                ),
                SizedBox(height: 14.h),

                // Search Bar (Static Filtering)
                TextField(
                  controller: _searchController,
                  onChanged: (val) {
                    _debounceTimer?.cancel();
                    _debounceTimer = Timer(
                      const Duration(milliseconds: 300),
                      () {
                        if (mounted) {
                          setState(() => _searchQuery = val.trim());
                        }
                      },
                    );
                  },
                  style: TextStyle(fontSize: 17.sp, color: Colors.black87),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: 10.h,
                      horizontal: 12.w,
                    ),
                    hintText: _isHindi ? 'नाम से खोजें' : 'Search by name',
                    hintStyle: TextStyle(
                      color: Colors.black45,
                      fontSize: 15.sp,
                    ),
                    border: InputBorder.none,
                    prefixIcon: Icon(
                      Icons.search,
                      color: Colors.black45,
                      size: 20.sp,
                    ),
                    suffixIcon:
                        _searchQuery.isNotEmpty ||
                            _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.clear,
                              size: 18.sp,
                              color: Colors.black45,
                            ),
                            onPressed: () {
                              _debounceTimer?.cancel();
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30.r),
                      borderSide: const BorderSide(color: Colors.black45),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30.r),
                      borderSide: const BorderSide(color: Colors.black45),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30.r),
                      borderSide: const BorderSide(color: Colors.black45),
                    ),
                  ),
                ),
                SizedBox(height: 14.h),
                Expanded(
                  child: searchLovedState.when(
                    data: (response) {
                      final users = response.data?.users ?? [];
                      final query = _searchQuery.trim().toLowerCase();
                      final filteredLovedOnes = query.isEmpty
                          ? users
                          : users.where((u) {
                              final name = (u.name ?? '').toLowerCase();
                              return name.contains(query);
                            }).toList();

                      if (filteredLovedOnes.isEmpty) {
                        return RefreshIndicator(
                          color: Colors.white,
                          backgroundColor: const Color(0xFF0B4F4A),
                          onRefresh: _handleRefresh,
                          child: LayoutBuilder(
                            builder: (context, constraints) =>
                                SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: constraints.maxHeight,
                                    ),
                                    child: Center(
                                      child: Padding(
                                        padding: EdgeInsets.all(20.w),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.person_search_outlined,
                                              size: 54.sp,
                                              color: Colors.white38,
                                            ),
                                            SizedBox(height: 12.h),
                                            Text(
                                              _isHindi
                                                  ? 'कोई प्रियजन नहीं मिला'
                                                  : 'No loved ones found',
                                              style: TextStyle(
                                                color: Colors.white70,
                                                fontSize: 14.sp,
                                              ),
                                              textAlign: TextAlign.center,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                          ),
                        );
                      }

                      return RefreshIndicator(
                        color: Colors.white,
                        backgroundColor: const Color(0xFF0B4F4A),
                        onRefresh: _handleRefresh,
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.only(bottom: 80.h),
                          itemCount: filteredLovedOnes.length,
                          itemBuilder: (context, index) {
                            return _buildLovedOneCard(filteredLovedOnes[index]);
                          },
                        ),
                      );
                    },
                    loading: () => const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                    error: (error, stackTrace) => Center(
                      child: Padding(
                        padding: EdgeInsets.all(20.w),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 48.sp,
                              color: Colors.white60,
                            ),
                            SizedBox(height: 12.h),
                            Text(
                              error.toString(),
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 14.sp,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: 16.h),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0B4F4A),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                              ),
                              onPressed: () {
                                ref.invalidate(searchLovedProvider);
                              },
                              child: Text(
                                _isHindi ? 'पुनः प्रयास करें' : 'Retry',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.sp,
                                ),
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildLovedOneCard(LocationSharingUser user) {
    final name = (user.name != null && user.name!.trim().isNotEmpty)
        ? user.name!
        : (_isHindi ? 'अनाम मित्र' : 'Unknown Friend');
    final lat = user.latitude;
    final lng = user.longitude;
    final hasCoordinates = lat != null && lng != null;
    final locationText = hasCoordinates
        ? 'Lat: ${lat.toStringAsFixed(4)}, Lng: ${lng.toStringAsFixed(4)}'
        : (_isHindi ? 'स्थान उपलब्ध नहीं' : 'Location not available');
    // Server says whether this friend currently lets us see their location.
    final hasAccess = user.access != false;
    final isActive = _isLocationActive(user);
    final canViewMap = hasAccess && hasCoordinates;
    final statusColor = isActive
        ? const Color(0xFF2E7D32)
        : (hasAccess ? const Color(0xFFEF6C00) : const Color(0xFFC62828));

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16.r),
          onTap: () {
            if (canViewMap) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      LiveLocationMapScreen(user: user, isHindi: _isHindi),
                ),
              );
            } else {
              _showLocationDetails(user);
            }
          },
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24.r,
                  backgroundColor:
                      (user.profileImage != null &&
                          user.profileImage!.isNotEmpty)
                      ? Colors.transparent
                      : _getAvatarColor(name),
                  backgroundImage:
                      (user.profileImage != null &&
                          user.profileImage!.isNotEmpty)
                      ? NetworkImage(user.profileImage!)
                      : null,
                  child:
                      (user.profileImage == null || user.profileImage!.isEmpty)
                      ? Text(
                          _getInitials(name),
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15.sp,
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
                      SizedBox(height: 3.h),
                      AddressText(
                        latitude: lat,
                        longitude: lng,
                        isHindi: _isHindi,
                        unavailableText: locationText,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 12.5.sp,
                          color: Colors.black54,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Row(
                        children: [
                          Icon(Icons.circle, size: 8.sp, color: statusColor),
                          SizedBox(width: 6.w),
                          Expanded(
                            child: Text(
                              isActive
                                  ? (_isHindi
                                        ? 'स्थान सक्रिय (लाइव)'
                                        : 'Location Active (Live)')
                                  : (!hasAccess
                                        ? (_isHindi
                                              ? 'स्थान साझा बंद'
                                              : 'Location Sharing Off')
                                        : (user.updatedAt != null
                                              ? (_isHindi
                                                    ? 'साझा चालू • आखिरी बार (${_formatDateTime(user.updatedAt)})'
                                                    : 'Sharing Enabled • Last seen (${_formatDateTime(user.updatedAt)})')
                                              : (_isHindi
                                                    ? 'साझा चालू • अपडेट का इंतजार'
                                                    : 'Sharing Enabled • Waiting for update'))),
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w500,
                                color: statusColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.location_on,
                    color: const Color(0xFF0B4F4A),
                    size: 24.sp,
                  ),
                  onPressed: () => _showLocationDetails(user),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}













// import 'dart:async';
// import 'package:flutter/material.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import 'package:flutter_screenutil/flutter_screenutil.dart';
// import 'package:track_loved/CustomScreen/CustomScreen.dart';
// import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
// import 'package:track_loved/core/Data/ResponseModel/LocationSharingReceivedResModel.dart';
// import 'package:track_loved/core/Utils/AddressText.dart';
// import 'package:geolocator/geolocator.dart';
// import 'package:track_loved/core/Data/BodyModel/TriggerSosBodyModel.dart';
// import 'package:url_launcher/url_launcher.dart';

// import '../HomeScreen/NotificationScreen.dart';
// import 'provider/searchLovedProvider.dart';

// class SearchLovedOnesScreen extends ConsumerStatefulWidget {
//   const SearchLovedOnesScreen({super.key});

//   @override
//   ConsumerState<SearchLovedOnesScreen> createState() =>
//       _SearchLovedOnesScreenState();
// }

// class _SearchLovedOnesScreenState extends ConsumerState<SearchLovedOnesScreen> {
//   final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
//   final TextEditingController _searchController = TextEditingController();
//   Timer? _debounceTimer;

//   bool _isHindi = false;
//   String _searchQuery = '';
//   bool _isSosLoading = false;

//   @override
//   void dispose() {
//     _debounceTimer?.cancel();
//     _searchController.dispose();
//     super.dispose();
//   }

//   Future<void> _handleRefresh() async {
//     ref.invalidate(searchLovedProvider);
//     await ref.read(searchLovedProvider(_searchQuery).future);
//   }

//   String _getInitials(String name) {
//     if (name.trim().isEmpty) return '?';
//     final parts = name.trim().split(RegExp(r'\s+'));
//     if (parts.length > 1) {
//       return (parts[0][0] + parts[1][0]).toUpperCase();
//     }
//     return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
//   }

//   Color _getAvatarColor(String name) {
//     final colors = [
//       const Color(0xFF1E88E5),
//       const Color(0xFF43A047),
//       const Color(0xFF8E24AA),
//       const Color(0xFFE91E63),
//       const Color(0xFF00897B),
//       const Color(0xFFFB8C00),
//       const Color(0xFF3949AB),
//     ];
//     if (name.isEmpty) return colors[0];
//     final code = name.codeUnits.fold<int>(0, (prev, elem) => prev + elem);
//     return colors[code % colors.length];
//   }

//   String _formatDateTime(DateTime? date) {
//     if (date == null) return _isHindi ? 'उपलब्ध नहीं' : 'Not available';
//     final local = date.toLocal();
//     final timeStr =
//         '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
//     final dateStr =
//         '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
//     return '$dateStr $timeStr';
//   }

//   void _viewLocationOnGoogleMap(LocationSharingUser user) {
//     final lat = user.latitude;
//     final lng = user.longitude;
//     final targetId = user.userId;

//     if (lat == null || lng == null) {
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               _isHindi
//                   ? 'स्थान निर्देशांक उपलब्ध नहीं हैं'
//                   : 'Location coordinates not available',
//               style: TextStyle(fontSize: 13.sp),
//             ),
//           ),
//         );
//       }
//       return;
//     }

//     // 1. Immediately launch Google Maps in Directions Route Overview mode (shows route options + Start button)
//     // Old link (kept as comment as requested):
//     // final oldUri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
//     final dirUri = Uri.parse(
//       'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
//     );
//     final searchUri = Uri.parse(
//       'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
//     );

//     void showMapError() {
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               _isHindi ? 'त्रुटि उत्पन्न हुई' : 'Error opening Google Maps',
//               style: TextStyle(fontSize: 13.sp),
//             ),
//           ),
//         );
//       }
//     }

//     Future<bool> tryLaunch(Uri u) async {
//       try {
//         return await launchUrl(u, mode: LaunchMode.externalApplication);
//       } catch (_) {
//         return false;
//       }
//     }

//     void openMapDirections() async {
//       final dirSuccess = await tryLaunch(dirUri);
//       if (!dirSuccess) {
//         final searchSuccess = await tryLaunch(searchUri);
//         if (!searchSuccess) {
//           showMapError();
//         }
//       }
//     }

//     openMapDirections();

//     // 2. Send location-view notification in background asynchronously without blocking navigation
//     if (targetId != null && targetId.isNotEmpty) {
//       try {
//         final authService = ref.read(authServiceProvider);
//         authService
//             .sendNotificationByIdData(id: targetId)
//             .then((_) {})
//             .catchError((e) {
//               debugPrint('[LocationView] Error sending view notification: $e');
//             });
//       } catch (e) {
//         debugPrint('[LocationView] Error dispatching view notification: $e');
//       }
//     }
//   }

//   // Function to send help alert to all connected members
//   void _sendHelpAlertToMembers() {
//     showDialog(
//       context: context,
//       builder: (BuildContext context) {
//         return AlertDialog(
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(16.r),
//           ),
//           title: Text(
//             _isHindi ? 'मदद की चेतावनी भेजें' : 'Send Help Alert',
//             style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.bold),
//           ),
//           content: Text(
//             _isHindi
//                 ? 'क्या आप सुनिश्चित हैं कि आप अपने सभी जुड़े हुए सदस्यों को यह संदेश भेजना चाहते हैं कि आपको मदद की आवश्यकता है?'
//                 : 'Are you sure you want to notify all connected members that you need help?',
//             style: TextStyle(fontSize: 14.sp, color: Colors.black87),
//           ),
//           actionsPadding: EdgeInsets.symmetric(
//             horizontal: 16.w,
//             vertical: 12.h,
//           ),
//           actions: [
//             TextButton(
//               onPressed: () => Navigator.pop(context),
//               child: Text(
//                 _isHindi ? 'रद्द करें' : 'Cancel',
//                 style: TextStyle(
//                   color: Colors.grey[700],
//                   fontSize: 14.sp,
//                   fontWeight: FontWeight.w600,
//                 ),
//               ),
//             ),
//             ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: Colors.red.shade700,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(8.r),
//                 ),
//                 padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
//               ),
//               onPressed: _triggerEmergencySos,
//               child: Text(
//                 _isHindi ? 'हाँ, भेजें' : 'Yes, Send',
//                 style: TextStyle(
//                   color: Colors.white,
//                   fontSize: 14.sp,
//                   fontWeight: FontWeight.bold,
//                 ),
//               ),
//             ),
//           ],
//         );
//       },
//     );
//   }

//   Future<void> _triggerEmergencySos() async {
//     Navigator.pop(context);

//     setState(() {
//       _isSosLoading = true;
//     });

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Row(
//           children: [
//             const SizedBox(
//               width: 18,
//               height: 18,
//               child: CircularProgressIndicator(
//                 strokeWidth: 2,
//                 color: Colors.white,
//               ),
//             ),
//             const SizedBox(width: 12),
//             Expanded(
//               child: Text(
//                 _isHindi
//                     ? 'आपातकालीन एसओएस भेजा जा रहा है...'
//                     : 'Sending Emergency SOS alert...',
//                 style: TextStyle(fontSize: 13.5.sp),
//               ),
//             ),
//           ],
//         ),
//         backgroundColor: Colors.red.shade700,
//         duration: const Duration(seconds: 4),
//       ),
//     );

//     try {
//       Position? position;
//       try {
//         position = await Geolocator.getCurrentPosition(
//           locationSettings: const LocationSettings(
//             accuracy: LocationAccuracy.bestForNavigation,
//             timeLimit: Duration(seconds: 8),
//           ),
//         );
//       } catch (_) {
//         position = await Geolocator.getLastKnownPosition();
//       }

//       if (position == null) {
//         if (!mounted) return;
//         ScaffoldMessenger.of(context).hideCurrentSnackBar();
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               _isHindi
//                   ? 'सटीक स्थान प्राप्त नहीं हो सका। कृपया जीपीएस चालू करें।'
//                   : 'Could not fetch current location. Please turn on GPS.',
//               style: TextStyle(fontSize: 13.5.sp),
//             ),
//             backgroundColor: Colors.red.shade700,
//           ),
//         );
//         return;
//       }

//       final body = TriggerSosBodyModel(
//         latitude: position.latitude,
//         longitude: position.longitude,
//         triggerType: "APP_BUTTON",
//         batteryPercentage: 70,
//       );

//       final response = await ref.read(authServiceProvider).triggerSosData(body);

//       if (!mounted) return;
//       ScaffoldMessenger.of(context).hideCurrentSnackBar();

//       if (response.success == true) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               response.message ??
//                   (_isHindi
//                       ? 'आपातकालीन एसओएस अलर्ट सफलतापूर्वक भेजा गया!'
//                       : 'Emergency SOS alert triggered successfully!'),
//               style: TextStyle(fontSize: 13.5.sp, fontWeight: FontWeight.bold),
//             ),
//             backgroundColor: const Color(0xFF0B4F4A),
//             duration: const Duration(seconds: 4),
//           ),
//         );
//       } else {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               response.message ??
//                   (_isHindi
//                       ? 'एसओएस भेजने में विफल रहा।'
//                       : 'Failed to trigger SOS alert.'),
//               style: TextStyle(fontSize: 13.5.sp),
//             ),
//             backgroundColor: Colors.red.shade700,
//           ),
//         );
//       }
//     } catch (e) {
//       if (!mounted) return;
//       ScaffoldMessenger.of(context).hideCurrentSnackBar();
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(
//             _isHindi
//                 ? 'त्रुटि: ${e.toString()}'
//                 : 'Failed to trigger SOS: ${e.toString()}',
//             style: TextStyle(fontSize: 13.5.sp),
//           ),
//           backgroundColor: Colors.red.shade700,
//         ),
//       );
//     } finally {
//       if (mounted) {
//         setState(() {
//           _isSosLoading = false;
//         });
//       }
//     }
//   }

//   void _showLocationDetails(LocationSharingUser user) {
//     final name = (user.name != null && user.name!.trim().isNotEmpty)
//         ? user.name!
//         : (_isHindi ? 'अनाम मित्र' : 'Unknown Friend');
//     final lat = user.latitude;
//     final lng = user.longitude;
//     final hasCoordinates = lat != null && lng != null;
//     final isActive = user.access != false;
//     final canViewMap = isActive && hasCoordinates;
//     final coordinatesText = hasCoordinates
//         ? 'Lat: ${lat.toStringAsFixed(4)}, Lng: ${lng.toStringAsFixed(4)}'
//         : (_isHindi ? 'स्थान उपलब्ध नहीं' : 'Location not available');

//     showModalBottomSheet(
//       context: context,
//       isScrollControlled: true,
//       backgroundColor: Colors.transparent,
//       builder: (context) {
//         return SafeArea(
//           child: Container(
//             decoration: BoxDecoration(
//               color: Colors.white,
//               borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
//             ),
//             padding: EdgeInsets.only(
//               left: 20.w,
//               right: 20.w,
//               top: 20.h,
//               bottom: MediaQuery.of(context).viewInsets.bottom + 20.h,
//             ),
//             child: SingleChildScrollView(
//               physics: const BouncingScrollPhysics(),
//               child: Column(
//                 mainAxisSize: MainAxisSize.min,
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Row(
//                     children: [
//                       CircleAvatar(
//                         radius: 24.r,
//                         backgroundColor:
//                             (user.profileImage != null &&
//                                 user.profileImage!.isNotEmpty)
//                             ? Colors.transparent
//                             : _getAvatarColor(name),
//                         backgroundImage:
//                             (user.profileImage != null &&
//                                 user.profileImage!.isNotEmpty)
//                             ? NetworkImage(user.profileImage!)
//                             : null,
//                         child:
//                             (user.profileImage == null ||
//                                 user.profileImage!.isEmpty)
//                             ? Text(
//                                 _getInitials(name),
//                                 style: TextStyle(
//                                   color: Colors.white,
//                                   fontWeight: FontWeight.bold,
//                                   fontSize: 15.sp,
//                                 ),
//                               )
//                             : null,
//                       ),
//                       SizedBox(width: 14.w),
//                       Expanded(
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             Text(
//                               name,
//                               style: TextStyle(
//                                 fontSize: 18.sp,
//                                 fontWeight: FontWeight.bold,
//                                 color: Colors.black87,
//                               ),
//                               maxLines: 1,
//                               overflow: TextOverflow.ellipsis,
//                             ),
//                             SizedBox(height: 2.h),
//                             AddressText(
//                               latitude: lat,
//                               longitude: lng,
//                               isHindi: _isHindi,
//                               unavailableText: coordinatesText,
//                               style: TextStyle(
//                                 color: Colors.black54,
//                                 fontSize: 13.sp,
//                                 fontWeight: FontWeight.w500,
//                               ),
//                               maxLines: 2,
//                             ),
//                           ],
//                         ),
//                       ),
//                       IconButton(
//                         icon: Icon(Icons.close, size: 22.sp),
//                         onPressed: () => Navigator.pop(context),
//                       ),
//                     ],
//                   ),
//                   Divider(height: 24.h),
//                   Container(
//                     padding: EdgeInsets.all(12.w),
//                     decoration: BoxDecoration(
//                       color: const Color(0xFFF6F8FB),
//                       borderRadius: BorderRadius.circular(12.r),
//                       border: Border.all(color: const Color(0xFFDCDFE4)),
//                     ),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Row(
//                           children: [
//                             Icon(
//                               Icons.gps_fixed,
//                               size: 16.sp,
//                               color: const Color(0xFF0B4F4A),
//                             ),
//                             SizedBox(width: 8.w),
//                             Expanded(
//                               child: Text(
//                                 _isHindi
//                                     ? 'सटीक लाइव स्थान'
//                                     : 'Precise Live Location',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.bold,
//                                   fontSize: 14.sp,
//                                   color: Colors.black87,
//                                 ),
//                                 maxLines: 1,
//                                 overflow: TextOverflow.ellipsis,
//                               ),
//                             ),
//                           ],
//                         ),
//                         SizedBox(height: 8.h),
//                         if (hasCoordinates) ...[
//                           AddressText(
//                             latitude: lat,
//                             longitude: lng,
//                             isHindi: _isHindi,
//                             style: TextStyle(
//                               color: Colors.black87,
//                               fontSize: 12.5.sp,
//                               fontWeight: FontWeight.w500,
//                             ),
//                           ),
//                           SizedBox(height: 6.h),
//                         ],
//                         Row(
//                           children: [
//                             Icon(
//                               Icons.circle,
//                               size: 8.sp,
//                               color: isActive
//                                   ? const Color(0xFF2E7D32)
//                                   : const Color(0xFFC62828),
//                             ),
//                             SizedBox(width: 6.w),
//                             Expanded(
//                               child: Text(
//                                 isActive
//                                     ? (_isHindi
//                                           ? 'स्थान सक्रिय (लाइव)'
//                                           : 'Location Active (Live)')
//                                     : (user.updatedAt != null
//                                           ? (_isHindi
//                                                 ? 'स्थान निष्क्रिय (अंतिम अपडेट: ${_formatDateTime(user.updatedAt)})'
//                                                 : 'Location Inactive (Last updated: ${_formatDateTime(user.updatedAt)})')
//                                           : (_isHindi
//                                                 ? 'स्थान निष्क्रिय'
//                                                 : 'Location Inactive')),
//                                 style: TextStyle(
//                                   color: isActive
//                                       ? const Color(0xFF2E7D32)
//                                       : const Color(0xFFC62828),
//                                   fontSize: 12.sp,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ],
//                     ),
//                   ),
//                   SizedBox(height: 18.h),
//                   SizedBox(
//                     width: double.infinity,
//                     height: 48.h,
//                     child: ElevatedButton.icon(
//                       style: ElevatedButton.styleFrom(
//                         backgroundColor: const Color(0xFF0B4F4A),
//                         disabledBackgroundColor: const Color(0xFFB0BEC5),
//                         shape: RoundedRectangleBorder(
//                           borderRadius: BorderRadius.circular(24.r),
//                         ),
//                       ),
//                       icon: Icon(Icons.map, color: Colors.white, size: 20.sp),
//                       label: Text(
//                         _isHindi
//                             ? 'मानचित्र पर स्थान देखें'
//                             : 'View Location on Map',
//                         style: TextStyle(
//                           color: Colors.white,
//                           fontWeight: FontWeight.bold,
//                           fontSize: 13.5.sp,
//                         ),
//                       ),
//                       onPressed: !canViewMap
//                           ? null
//                           : () {
//                               _viewLocationOnGoogleMap(user);
//                               Navigator.pop(context);
//                               ref.invalidate(searchLovedProvider);
//                             },
//                     ),
//                   ),
//                   SizedBox(height: 8.h),
//                 ],
//               ),
//             ),
//           ),
//         );
//       },
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     final searchLovedState = ref.watch(searchLovedProvider(_searchQuery));

//     return Scaffold(
//       backgroundColor: const Color(0xFF002E29),
//       key: _scaffoldKey,
//       drawer: AppDrawer(isHindi: _isHindi),

//       // Floating Action Button for Help Alert
//       floatingActionButton: FloatingActionButton.extended(
//         onPressed: _isSosLoading ? null : _sendHelpAlertToMembers,
//         backgroundColor: Colors.red.shade700,
//         icon: _isSosLoading
//             ? SizedBox(
//                 width: 20.w,
//                 height: 20.w,
//                 child: const CircularProgressIndicator(
//                   strokeWidth: 2,
//                   color: Colors.white,
//                 ),
//               )
//             : Icon(Icons.sos, color: Colors.white, size: 22.sp),
//         label: Text(
//           _isSosLoading
//               ? (_isHindi ? 'भेज रहे हैं...' : 'Sending...')
//               : (_isHindi ? 'मदद चाहिए' : 'Need Help'),
//           style: TextStyle(
//             color: Colors.white,
//             fontWeight: FontWeight.bold,
//             fontSize: 14.sp,
//           ),
//         ),
//       ),

//       appBar: AppBarScreen(
//         titleEn: 'Track Loved Ones',
//         titleHi: 'प्रियजनों की खोज करें',
//         isHindi: _isHindi,
//         notificationCount: 2,
//         onLanguageChanged: (value) {
//           setState(() {
//             _isHindi = value;
//           });
//         },
//         onNotificationPressed: () {
//           Navigator.push(
//             context,
//             MaterialPageRoute(builder: (context) => NotificationScreen()),
//           );
//         },
//       ),
//       body: SafeArea(
//         child: Center(
//           child: Container(
//             constraints: const BoxConstraints(maxWidth: 500),
//             padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   _isHindi
//                       ? 'प्रियजनों का लाइव स्थान'
//                       : 'Live Location of\nLoved Ones',
//                   style: TextStyle(
//                     fontSize: 20.sp,
//                     fontWeight: FontWeight.bold,
//                     color: Colors.white,
//                     height: 1.25,
//                   ),
//                 ),
//                 SizedBox(height: 14.h),

//                 // Search Bar (Static Filtering)
//                 TextField(
//                   controller: _searchController,
//                   onChanged: (val) {
//                     _debounceTimer?.cancel();
//                     _debounceTimer = Timer(
//                       const Duration(milliseconds: 300),
//                       () {
//                         if (mounted) {
//                           setState(() => _searchQuery = val.trim());
//                         }
//                       },
//                     );
//                   },
//                   style: TextStyle(fontSize: 17.sp, color: Colors.black87),
//                   decoration: InputDecoration(
//                     filled: true,
//                     fillColor: Colors.white,
//                     isDense: true,
//                     contentPadding: EdgeInsets.symmetric(
//                       vertical: 10.h,
//                       horizontal: 12.w,
//                     ),
//                     hintText: _isHindi ? 'नाम से खोजें' : 'Search by name',
//                     hintStyle: TextStyle(
//                       color: Colors.black45,
//                       fontSize: 15.sp,
//                     ),
//                     border: InputBorder.none,
//                     prefixIcon: Icon(
//                       Icons.search,
//                       color: Colors.black45,
//                       size: 20.sp,
//                     ),
//                     suffixIcon:
//                         _searchQuery.isNotEmpty ||
//                             _searchController.text.isNotEmpty
//                         ? IconButton(
//                             icon: Icon(
//                               Icons.clear,
//                               size: 18.sp,
//                               color: Colors.black45,
//                             ),
//                             onPressed: () {
//                               _debounceTimer?.cancel();
//                               _searchController.clear();
//                               setState(() {
//                                 _searchQuery = '';
//                               });
//                             },
//                           )
//                         : null,
//                     enabledBorder: OutlineInputBorder(
//                       borderRadius: BorderRadius.circular(30.r),
//                       borderSide: const BorderSide(color: Colors.black45),
//                     ),
//                     disabledBorder: OutlineInputBorder(
//                       borderRadius: BorderRadius.circular(30.r),
//                       borderSide: const BorderSide(color: Colors.black45),
//                     ),
//                     focusedBorder: OutlineInputBorder(
//                       borderRadius: BorderRadius.circular(30.r),
//                       borderSide: const BorderSide(color: Colors.black45),
//                     ),
//                   ),
//                 ),
//                 SizedBox(height: 14.h),
//                 Expanded(
//                   child: searchLovedState.when(
//                     data: (response) {
//                       final users = response.data?.users ?? [];
//                       final query = _searchQuery.trim().toLowerCase();
//                       final filteredLovedOnes = query.isEmpty
//                           ? users
//                           : users.where((u) {
//                               final name = (u.name ?? '').toLowerCase();
//                               return name.contains(query);
//                             }).toList();

//                       if (filteredLovedOnes.isEmpty) {
//                         return RefreshIndicator(
//                           color: Colors.white,
//                           backgroundColor: const Color(0xFF0B4F4A),
//                           onRefresh: _handleRefresh,
//                           child: LayoutBuilder(
//                             builder: (context, constraints) =>
//                                 SingleChildScrollView(
//                                   physics:
//                                       const AlwaysScrollableScrollPhysics(),
//                                   child: ConstrainedBox(
//                                     constraints: BoxConstraints(
//                                       minHeight: constraints.maxHeight,
//                                     ),
//                                     child: Center(
//                                       child: Padding(
//                                         padding: EdgeInsets.all(20.w),
//                                         child: Column(
//                                           mainAxisAlignment:
//                                               MainAxisAlignment.center,
//                                           children: [
//                                             Icon(
//                                               Icons.person_search_outlined,
//                                               size: 54.sp,
//                                               color: Colors.white38,
//                                             ),
//                                             SizedBox(height: 12.h),
//                                             Text(
//                                               _isHindi
//                                                   ? 'कोई प्रियजन नहीं मिला'
//                                                   : 'No loved ones found',
//                                               style: TextStyle(
//                                                 color: Colors.white70,
//                                                 fontSize: 14.sp,
//                                               ),
//                                               textAlign: TextAlign.center,
//                                             ),
//                                           ],
//                                         ),
//                                       ),
//                                     ),
//                                   ),
//                                 ),
//                           ),
//                         );
//                       }

//                       return RefreshIndicator(
//                         color: Colors.white,
//                         backgroundColor: const Color(0xFF0B4F4A),
//                         onRefresh: _handleRefresh,
//                         child: ListView.builder(
//                           physics: const AlwaysScrollableScrollPhysics(),
//                           padding: EdgeInsets.only(bottom: 80.h),
//                           itemCount: filteredLovedOnes.length,
//                           itemBuilder: (context, index) {
//                             return _buildLovedOneCard(filteredLovedOnes[index]);
//                           },
//                         ),
//                       );
//                     },
//                     loading: () => const Center(
//                       child: CircularProgressIndicator(color: Colors.white),
//                     ),
//                     error: (error, stackTrace) => Center(
//                       child: Padding(
//                         padding: EdgeInsets.all(20.w),
//                         child: Column(
//                           mainAxisAlignment: MainAxisAlignment.center,
//                           children: [
//                             Icon(
//                               Icons.error_outline,
//                               size: 48.sp,
//                               color: Colors.white60,
//                             ),
//                             SizedBox(height: 12.h),
//                             Text(
//                               error.toString(),
//                               style: TextStyle(
//                                 color: Colors.white70,
//                                 fontSize: 14.sp,
//                               ),
//                               textAlign: TextAlign.center,
//                             ),
//                             SizedBox(height: 16.h),
//                             ElevatedButton(
//                               style: ElevatedButton.styleFrom(
//                                 backgroundColor: const Color(0xFF0B4F4A),
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(8.r),
//                                 ),
//                               ),
//                               onPressed: () {
//                                 ref.invalidate(searchLovedProvider);
//                               },
//                               child: Text(
//                                 _isHindi ? 'पुनः प्रयास करें' : 'Retry',
//                                 style: TextStyle(
//                                   color: Colors.white,
//                                   fontSize: 14.sp,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _buildLovedOneCard(LocationSharingUser user) {
//     final name = (user.name != null && user.name!.trim().isNotEmpty)
//         ? user.name!
//         : (_isHindi ? 'अनाम मित्र' : 'Unknown Friend');
//     final lat = user.latitude;
//     final lng = user.longitude;
//     final hasCoordinates = lat != null && lng != null;
//     final locationText = hasCoordinates
//         ? 'Lat: ${lat.toStringAsFixed(4)}, Lng: ${lng.toStringAsFixed(4)}'
//         : (_isHindi ? 'स्थान उपलब्ध नहीं' : 'Location not available');
//     // Server says whether this friend currently lets us see their location.
//     final isActive = user.access != false;
//     final statusColor = isActive
//         ? const Color(0xFF2E7D32)
//         : const Color(0xFFC62828);

//     return Container(
//       margin: EdgeInsets.only(bottom: 12.h),
//       padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(16.r),
//         border: Border.all(color: const Color(0xFFDCDFE4), width: 1),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withValues(alpha: 0.04),
//             blurRadius: 6,
//             offset: const Offset(0, 2),
//           ),
//         ],
//       ),
//       child: Row(
//         children: [
//           CircleAvatar(
//             radius: 24.r,
//             backgroundColor:
//                 (user.profileImage != null && user.profileImage!.isNotEmpty)
//                 ? Colors.transparent
//                 : _getAvatarColor(name),
//             backgroundImage:
//                 (user.profileImage != null && user.profileImage!.isNotEmpty)
//                 ? NetworkImage(user.profileImage!)
//                 : null,
//             child: (user.profileImage == null || user.profileImage!.isEmpty)
//                 ? Text(
//                     _getInitials(name),
//                     style: TextStyle(
//                       color: Colors.white,
//                       fontWeight: FontWeight.bold,
//                       fontSize: 15.sp,
//                     ),
//                   )
//                 : null,
//           ),
//           SizedBox(width: 14.w),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Text(
//                   name,
//                   style: TextStyle(
//                     fontSize: 16.sp,
//                     fontWeight: FontWeight.w600,
//                     color: Colors.black87,
//                   ),
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                 ),
//                 SizedBox(height: 3.h),
//                 AddressText(
//                   latitude: lat,
//                   longitude: lng,
//                   isHindi: _isHindi,
//                   unavailableText: locationText,
//                   maxLines: 2,
//                   style: TextStyle(
//                     fontSize: 12.5.sp,
//                     color: Colors.black54,
//                     fontWeight: FontWeight.w500,
//                   ),
//                 ),
//                 SizedBox(height: 4.h),
//                 Row(
//                   children: [
//                     Icon(Icons.circle, size: 8.sp, color: statusColor),
//                     SizedBox(width: 6.w),
//                     Expanded(
//                       child: Text(
//                         isActive
//                             ? (_isHindi
//                                   ? 'स्थान सक्रिय (लाइव)'
//                                   : 'Location Active (Live)')
//                             : (_isHindi
//                                   ? 'स्थान निष्क्रिय'
//                                   : 'Location Inactive'),
//                         style: TextStyle(
//                           fontSize: 11.5.sp,
//                           fontWeight: FontWeight.w500,
//                           color: statusColor,
//                         ),
//                         maxLines: 1,
//                         overflow: TextOverflow.ellipsis,
//                       ),
//                     ),
//                   ],
//                 ),
//               ],
//             ),
//           ),
//           IconButton(
//             icon: Icon(
//               Icons.location_on,
//               color: const Color(0xFF0B4F4A),
//               size: 24.sp,
//             ),
//             onPressed: () => _showLocationDetails(user),
//           ),
//         ],
//       ),
//     );
//   }
// }


