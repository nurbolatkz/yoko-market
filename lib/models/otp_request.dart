/// Where the login code was sent.
enum OtpChannel {
  whatsapp,
  sms;

  /// Today's backend sends no `channel` → SMS (the only channel it has).
  static OtpChannel parse(String? v) =>
      v == 'whatsapp' ? OtpChannel.whatsapp : OtpChannel.sms;

  String get apiValue => name;
}

/// Answer of `POST /auth/request-otp`
/// (waiting-backend-endpoints/whatsapp-otp.md).
class OtpRequest {
  const OtpRequest({
    required this.ttl,
    required this.channel,
    this.resendAfter = 60,
    this.whatsappUnavailable = false,
  });

  /// Seconds the code stays valid.
  final int ttl;

  /// Where the server actually sent the code — it may differ from what the
  /// app asked for (no WhatsApp on the number → SMS).
  final OtpChannel channel;

  /// Seconds before a new code may be requested.
  final int resendAfter;

  /// WhatsApp was asked for, the number has none, so the code went by SMS —
  /// the code screen says so.
  final bool whatsappUnavailable;

  OtpRequest asWhatsappFallback() => OtpRequest(
    ttl: ttl,
    channel: channel,
    resendAfter: resendAfter,
    whatsappUnavailable: true,
  );

  factory OtpRequest.fromJson(Map<String, dynamic> j) => OtpRequest(
    ttl: (j['ttl'] as num?)?.toInt() ?? 300,
    channel: OtpChannel.parse(j['channel'] as String?),
    resendAfter: (j['resend_after'] as num?)?.toInt() ?? 60,
  );
}
