import 'dart:async';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

/// Google Play Billing with user choice billing (India).
///
/// When the user pays, Google shows its own screen where they pick either
/// Google Play or our own billing (Razorpay):
/// - Google Play: the purchase finishes inside Play, and the server verifies
///   the purchase token ([PlayBillingPurchased]).
/// - Razorpay: Google hands over an external transaction token
///   ([PlayBillingAlternativeChosen]). The app then runs the normal Razorpay
///   checkout, and the server must report that token to Google within 24
///   hours of the payment.
///
/// Off until [enabled] is set to true. Turn it on only after:
/// 1. the one-time product [companyProfileProductId] exists in Play Console,
/// 2. the app is enrolled in user choice billing for India, and
/// 3. the backend has /api/v1/payment/google-play/verify and reports
///    external transactions.
/// Until then the app keeps using Razorpay only, as before.
class PlayBillingService {
  PlayBillingService._();

  static final PlayBillingService instance = PlayBillingService._();

  static const bool enabled = false;

  /// One-time product in Play Console (Monetize > Products > In-app products).
  static const String companyProfileProductId = 'company_profile';

  /// Play Billing only runs on Android; iOS keeps the existing flow.
  static bool get isActive =>
      enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final InAppPurchase _iap = InAppPurchase.instance;
  bool _userChoiceBillingSet = false;

  InAppPurchaseAndroidPlatformAddition get _android =>
      _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();

  /// Shows Google's payment choice for [productId] and waits for the result.
  Future<PlayBillingOutcome> buy(String productId) async {
    try {
      if (!await _iap.isAvailable()) {
        return const PlayBillingFailed('Google Play is not available');
      }
      if (!_userChoiceBillingSet) {
        await _android.setBillingChoice(BillingChoiceMode.userChoiceBilling);
        _userChoiceBillingSet = true;
      }

      // An earlier purchase may be paid but not yet confirmed by our server
      // (app closed, network error, UPI payment that was still pending).
      // Play refuses to sell the item again until it is consumed.
      final unfinished = await _findUnfinishedPurchase(productId);
      if (unfinished != null) {
        log('[PlayBilling] Found unfinished purchase: ${unfinished.status}');
        return unfinished.status == PurchaseStatus.pending
            ? const PlayBillingPending()
            : PlayBillingPurchased(unfinished);
      }

      final response = await _iap.queryProductDetails({productId});
      if (response.error != null) {
        return PlayBillingFailed(response.error!.message);
      }
      if (response.productDetails.isEmpty) {
        return PlayBillingFailed('Product $productId not found on Google Play');
      }
      return await _launchPurchase(response.productDetails.first);
    } catch (e) {
      log('[PlayBilling] buy failed: $e');
      return PlayBillingFailed('$e');
    }
  }

  Future<PlayBillingOutcome> _launchPurchase(ProductDetails product) async {
    final completer = Completer<PlayBillingOutcome>();
    void finish(PlayBillingOutcome outcome) {
      if (!completer.isCompleted) completer.complete(outcome);
    }

    final purchaseSub = _iap.purchaseStream.listen((purchases) {
      for (final purchase in purchases) {
        if (purchase.productID != product.id) continue;
        switch (purchase.status) {
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            finish(PlayBillingPurchased(purchase));
          case PurchaseStatus.pending:
            finish(const PlayBillingPending());
          case PurchaseStatus.canceled:
            finish(const PlayBillingCancelled());
          case PurchaseStatus.error:
            finish(PlayBillingFailed(purchase.error?.message ?? 'Purchase failed'));
        }
      }
    }, onError: (Object e) => finish(PlayBillingFailed('$e')));

    final choiceSub = _android.userChoiceDetailsStream.listen((details) {
      if (details.products.any((p) => p.id == product.id)) {
        finish(PlayBillingAlternativeChosen(details.externalTransactionToken));
      }
    });

    try {
      // Not auto-consumed: we consume only after our server confirms it,
      // so a failed server call never loses a paid purchase.
      final started = await _iap.buyConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
        autoConsume: false,
      );
      if (!started) finish(const PlayBillingFailed('Could not open Google Play'));
      return await completer.future;
    } finally {
      await purchaseSub.cancel();
      await choiceSub.cancel();
    }
  }

  Future<PurchaseDetails?> _findUnfinishedPurchase(String productId) async {
    final past = await _android.queryPastPurchases();
    if (past.error != null) {
      log('[PlayBilling] queryPastPurchases error: ${past.error!.message}');
      return null;
    }
    for (final purchase in past.pastPurchases) {
      if (purchase.productID == productId &&
          (purchase.status == PurchaseStatus.purchased ||
              purchase.status == PurchaseStatus.pending)) {
        return purchase;
      }
    }
    return null;
  }

  /// Call after the server has confirmed the purchase, so the same Google
  /// account can pay again for another company profile later.
  Future<void> consume(PurchaseDetails purchase) async {
    try {
      final result = await _android.consumePurchase(purchase);
      log('[PlayBilling] consume: ${result.responseCode}');
    } catch (e) {
      // Not fatal: the next buy() finds it as unfinished and the server,
      // which already granted it, confirms it again.
      log('[PlayBilling] consume failed: $e');
    }
  }
}

sealed class PlayBillingOutcome {
  const PlayBillingOutcome();
}

/// Paid through Google Play; send the token to the server to verify.
class PlayBillingPurchased extends PlayBillingOutcome {
  const PlayBillingPurchased(this.purchase);

  final PurchaseDetails purchase;

  String get productId => purchase.productID;
  String get purchaseToken => purchase.verificationData.serverVerificationData;
  String? get orderId => purchase.purchaseID;
}

/// The user picked Razorpay on Google's choice screen.
class PlayBillingAlternativeChosen extends PlayBillingOutcome {
  const PlayBillingAlternativeChosen(this.externalTransactionToken);

  /// Send with the Razorpay verification; the server reports it to Google.
  final String externalTransactionToken;
}

/// Payment started but not finished yet (for example a UPI payment).
class PlayBillingPending extends PlayBillingOutcome {
  const PlayBillingPending();
}

class PlayBillingCancelled extends PlayBillingOutcome {
  const PlayBillingCancelled();
}

class PlayBillingFailed extends PlayBillingOutcome {
  const PlayBillingFailed(this.message);

  final String message;
}
