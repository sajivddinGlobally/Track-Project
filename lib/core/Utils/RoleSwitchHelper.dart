import 'dart:developer';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:track_loved/DrawerScreen/PostBusinessOpportunitiesScreen.dart';
import 'package:track_loved/DrawerScreen/PostJobOpprtunities.dart';
import 'package:track_loved/DrawerScreen/provider/getBussinessProfileProvider.dart';
import 'package:track_loved/HomeScreen/DashboardScreen.dart';
import 'package:track_loved/HomeScreen/provider/getDashbordProvider.dart';
import 'package:track_loved/LoginScreen/AdultOnboardingScreen.dart';
import 'package:track_loved/ProfileScreen/provider/getMyProfileProvider.dart';
import 'package:track_loved/complanyProfile/companyProfileScreen.dart';
import 'package:track_loved/core/AuthService/AuthServiceProvider.dart';
import 'package:track_loved/core/Data/ResponseModel/LoginResModel.dart';
import 'package:track_loved/core/Utils/FcmNotificationService.dart';
import 'package:track_loved/core/Utils/SecureHiveHelper.dart';
import 'package:track_loved/core/Utils/showMessage.dart';

class RoleSwitchHelper {
  RoleSwitchHelper._();

  /// Calls `POST /api/v1/auth/switch-role` and persists the switched token &
  /// user/company flags to Hive without triggering any navigation or toast.
  /// Returns the [LoginResModel] on success, or null (after showing error) on failure.
  static Future<LoginResModel?> performSilentRoleSwitch({
    required WidgetRef ref,
    required String targetRole,
    bool isHindi = false,
  }) async {
    final authService = ref.read(authServiceProvider);
    final response = await authService.switchRoleData(targetRole: targetRole);

    if (response.success != true ||
        response.data?.token == null ||
        response.data!.token!.isEmpty) {
      showErrorSnackBar(
        response.message ??
            (isHindi
                ? 'मोड बदलने में विफल रहा।'
                : 'Failed to switch account mode.'),
      );
      return null;
    }

    final box = Hive.isBoxOpen('userdata')
        ? Hive.box('userdata')
        : await SecureHiveHelper.openUserDataBox();

    final u = response.data?.user;
    final resolvedRole = (u?.role ?? response.data?.role ?? targetRole)
        .trim();
    final normalizedRole = resolvedRole.toLowerCase();

    await box.put('token', response.data!.token);
    await box.put('role', resolvedRole);
    await box.delete('requiresAdultKyc');

    if (u?.id != null && u!.id!.isNotEmpty) {
      await box.put('id', u.id);
    }
    if (u?.name != null) {
      await box.put('name', u!.name);
    }
    if (u?.email != null) {
      await box.put('email', u!.email);
    }
    if (u?.phone != null) {
      await box.put('phone', u!.phone);
    }
    if (u?.profileImage != null && u!.profileImage!.trim().isNotEmpty) {
      await box.put('profileImage', u.profileImage);
    }
    if (u?.isProfileComplete != null) {
      await box.put('isProfileComplete', u!.isProfileComplete);
    }

    final bool paid = u?.isCompanyPaymentCompleted == true;
    final String cStatus =
        u?.companyProfileStatus?.trim().toLowerCase() ?? '';

    if (normalizedRole == 'company') {
      await box.put('isCompanyPaymentCompleted', paid);
      await box.put('isPaymentPending', !paid);
      if (cStatus.isNotEmpty) {
        await box.put(
          'companyProfileStatus',
          u!.companyProfileStatus!.trim(),
        );
      } else {
        await box.delete('companyProfileStatus');
      }
      await box.put(
        'isCompanyProfileComplete',
        cStatus == 'approved' || cStatus == 'pending',
      );
    } else {
      await box.put('isPaymentPending', false);
    }

    final bool requiresAdultReconsent =
        response.requiresAdultReconsent == true ||
        u?.requiresAdultReconsent == true ||
        normalizedRole == 'adult_pending_consent';
    await box.put('requiresAdultReconsent', requiresAdultReconsent);

    final cachedFcm = box.get('fcm_token')?.toString();
    if (cachedFcm != null && cachedFcm.isNotEmpty) {
      FcmNotificationService.syncFcmToken(
        cachedFcm,
        authService: authService,
        force: true,
      );
    }

    ref.invalidate(getDashbordProvider);
    ref.invalidate(getMyProfileProvider);
    ref.invalidate(getBussinessProfileProvider);

    return response;
  }

  static Future<void> switchAccountRole({
    required BuildContext context,
    required WidgetRef ref,
    required String targetRole,
    bool fromOpportunityPopup = false,
    bool isJobPosting = false,
    bool isHindi = false,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);

    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFFC5A038)),
        ),
      ),
    );

    bool loaderClosed = false;
    void closeLoader() {
      if (!loaderClosed && navigator.canPop()) {
        loaderClosed = true;
        navigator.pop();
      }
    }

    try {
      final response = await performSilentRoleSwitch(
        ref: ref,
        targetRole: targetRole,
        isHindi: isHindi,
      );

      closeLoader();

      if (response == null) return;

      final u = response.data?.user;
      final resolvedRole = (u?.role ?? response.data?.role ?? targetRole)
          .trim();
      final normalizedRole = resolvedRole.toLowerCase();
      final bool paid = u?.isCompanyPaymentCompleted == true;
      final String cStatus =
          u?.companyProfileStatus?.trim().toLowerCase() ?? '';
      final bool requiresAdultReconsent =
          response.requiresAdultReconsent == true ||
          u?.requiresAdultReconsent == true ||
          normalizedRole == 'adult_pending_consent';

      showSuccessSnackBar(
        response.message ??
            (normalizedRole == 'company'
                ? (isHindi
                      ? 'कंपनी मोड सक्रिय हो गया।'
                      : 'Switched to Company mode.')
                : (isHindi
                      ? 'पर्सनल मोड सक्रिय हो गया।'
                      : 'Switched to Personal mode.')),
      );

      if (requiresAdultReconsent) {
        navigator.pushAndRemoveUntil(
          CupertinoPageRoute(builder: (_) => const AdultOnboardingScreen()),
          (_) => false,
        );
        return;
      }

      if (normalizedRole == 'company') {
        final bool needsCompanySetup =
            !paid || (cStatus != 'approved' && cStatus != 'pending');

        navigator.pushAndRemoveUntil(
          CupertinoPageRoute(builder: (_) => const DynamicDashboardScreen()),
          (_) => false,
        );

        if (needsCompanySetup) {
          navigator.push(
            CupertinoPageRoute(builder: (_) => const CompanyProfileScreen()),
          );
        } else if (fromOpportunityPopup) {
          navigator.push(
            CupertinoPageRoute(
              builder: (_) => isJobPosting
                  ? const PostJobOpportunitiesScreen()
                  : const PostBusinessOpportunitiesScreen(),
            ),
          );
        }
        return;
      }

      navigator.pushAndRemoveUntil(
        CupertinoPageRoute(builder: (_) => const DynamicDashboardScreen()),
        (_) => false,
      );
    } catch (e) {
      closeLoader();
      log('[RoleSwitch] Failed to switch role to $targetRole: $e');
    }
  }
}
