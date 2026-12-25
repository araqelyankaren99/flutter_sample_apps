import 'dart:convert';

import 'package:flutter/services.dart';

/// Result of a successful FIDO registration or authentication.
class FidoResult {
  const FidoResult({
    required this.accessJwt,
    required this.deviceId,
    required this.userVerified,
    required this.alreadyRegistered,
  });

  factory FidoResult.fromJson(Map<String, dynamic> json) => FidoResult(
    accessJwt: json['accessJwt'] as String? ?? '',
    deviceId: json['deviceID'] as String? ?? '',
    userVerified: json['userVerified'] as bool? ?? false,
    alreadyRegistered: json['alreadyRegistered'] as bool? ?? false,
  );

  final String accessJwt;

  /// The credential id, which the server also uses to identify the device.
  final String deviceId;
  final bool userVerified;

  /// True when registration found an existing credential and signed in instead.
  final bool alreadyRegistered;
}

/// Calls the native FIDO implementations (`LineFidoHandler.kt` and
/// `LineFidoHandler.swift`).
///
/// Methods throw a [PlatformException] on failure; its code is one of the
/// `legacyChannelCode` values defined in `LineFidoClient`.
class FidoService {
  const FidoService({required this.serverUrl});

  static const _channel = MethodChannel('FLUTTER_SPARSA_PLATFORM_CHANNEL');

  final String serverUrl;

  Future<FidoResult> register(String username, {String? displayName}) async =>
      _parse(
        await _invoke('PLATFORM_CHANNEL_FIDO_REG', username, {
          if (displayName != null) 'DIX_USER_DISPLAY_NAME': displayName,
        }),
      );

  Future<FidoResult> authenticate(String username) async =>
      _parse(await _invoke('PLATFORM_CHANNEL_FIDO_AUTH', username));

  Future<void> deleteDevice(String username, String deviceId) => _invoke(
    'PLATFORM_CHANNEL_DELETE_DEVICE',
    username,
    {'DIX_DEVICE_ID': deviceId},
  );

  Future<void> deleteAllDevices(String username) =>
      _invoke('PLATFORM_CHANNEL_DELETE_ALL_DEVICES', username);

  Future<String?> _invoke(
    String method,
    String username, [
    Map<String, Object?> extra = const {},
  ]) => _channel.invokeMethod<String>(method, {
    'FIDO_IN_PARAM_SERVER_URL': serverUrl,
    'DIX_USER_DIGITAL_ADDRESS': username,
    ...extra,
  });

  FidoResult _parse(String? response) =>
      FidoResult.fromJson(jsonDecode(response!) as Map<String, dynamic>);
}
