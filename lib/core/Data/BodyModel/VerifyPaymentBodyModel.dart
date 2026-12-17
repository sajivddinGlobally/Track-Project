class VerifyPaymentBodyModel {
  final String? razorpayOrderId;
  final String? razorpayPaymentId;
  final String? razorpaySignature;

  /// Set only when the user picked Razorpay on Google Play's payment choice
  /// screen (user choice billing). The server must report it to Google.
  final String? externalTransactionToken;

  VerifyPaymentBodyModel({
    this.razorpayOrderId,
    this.razorpayPaymentId,
    this.razorpaySignature,
    this.externalTransactionToken,
  });

  factory VerifyPaymentBodyModel.fromJson(Map<String, dynamic> json) =>
      VerifyPaymentBodyModel(
        razorpayOrderId: json["razorpay_order_id"],
        razorpayPaymentId: json["razorpay_payment_id"],
        razorpaySignature: json["razorpay_signature"],
        externalTransactionToken: json["external_transaction_token"],
      );

  Map<String, dynamic> toJson() => {
        "razorpay_order_id": razorpayOrderId,
        "razorpay_payment_id": razorpayPaymentId,
        "razorpay_signature": razorpaySignature,
        if (externalTransactionToken != null)
          "external_transaction_token": externalTransactionToken,
      };
}
