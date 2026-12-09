import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'registration_api.dart';

class PushNotificationClient {
  PushNotificationClient._();

  static final instance = PushNotificationClient._();

  StreamSubscription<String>? _tokenRefreshSubscription;
  String? _registeredInstallationId;
  int _generation = 0;

  Future<String?> register({
    required RegistrationApi api,
    required String sessionToken,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    final generation = ++_generation;

    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        return 'Push notifications are disabled. You can enable them in device settings.';
      }

      final initialRegistration = messaging.onRegistered.first;
      await messaging.register();
      final installationId = await initialRegistration;
      if (installationId.trim().isEmpty) {
        return 'Firebase did not provide an installation ID for this device.';
      }
      if (generation != _generation) {
        await messaging.unregister();
        return null;
      }
      _registeredInstallationId = installationId;
      await _registerToken(
        api: api,
        sessionToken: sessionToken,
        installationId: installationId,
      );
      if (generation != _generation) {
        await api.unregisterPushDevice(
          sessionToken: sessionToken,
          installationId: installationId,
        );
        await messaging.unregister();
        _registeredInstallationId = null;
        return null;
      }
      await _tokenRefreshSubscription?.cancel();
      _tokenRefreshSubscription = messaging.onRegistered.listen((freshId) {
        unawaited(
          _refreshInstallation(
            api: api,
            sessionToken: sessionToken,
            installationId: freshId,
            generation: generation,
          ),
        );
      });
      return null;
    } on FirebaseException catch (error) {
      return 'Push notifications are unavailable: ${error.message ?? error.code}';
    } on MissingPluginException catch (error) {
      return 'Push notifications are unavailable in this build: ${error.message}';
    } on RegistrationApiException catch (error) {
      return 'Could not register this device for push notifications: ${error.message}';
    }
  }

  Future<String?> unregister({
    required RegistrationApi api,
    required String sessionToken,
  }) async {
    _generation++;
    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = null;
    final installationId = _registeredInstallationId;
    _registeredInstallationId = null;
    String? errorMessage;
    if (installationId != null) {
      try {
        await api.unregisterPushDevice(
          sessionToken: sessionToken,
          installationId: installationId,
        );
      } on RegistrationApiException catch (error) {
        errorMessage =
            'Could not remove this device from push notifications: ${error.message}';
      }
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseMessaging.instance.unregister();
      } on FirebaseException catch (error) {
        errorMessage ??=
            'Could not clear the local push registration: ${error.message ?? error.code}';
      } on MissingPluginException catch (error) {
        errorMessage ??=
            'Could not clear the local push registration: ${error.message}';
      }
    }
    return errorMessage;
  }

  Future<void> _registerToken({
    required RegistrationApi api,
    required String sessionToken,
    required String installationId,
  }) {
    final platform = defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    return api.registerPushDevice(
      sessionToken: sessionToken,
      installationId: installationId,
      platform: platform,
    );
  }

  Future<void> _refreshInstallation({
    required RegistrationApi api,
    required String sessionToken,
    required String installationId,
    required int generation,
  }) async {
    if (generation != _generation) return;
    final previousId = _registeredInstallationId;
    if (previousId != null && previousId != installationId) {
      try {
        await api.unregisterPushDevice(
          sessionToken: sessionToken,
          installationId: previousId,
        );
      } on RegistrationApiException catch (error) {
        debugPrint('Could not remove the previous push installation: $error');
      }
    }

    if (generation != _generation) return;
    _registeredInstallationId = installationId;
    try {
      await _registerToken(
        api: api,
        sessionToken: sessionToken,
        installationId: installationId,
      );
      if (generation != _generation) {
        await api.unregisterPushDevice(
          sessionToken: sessionToken,
          installationId: installationId,
        );
        _registeredInstallationId = null;
      }
    } on RegistrationApiException catch (error) {
      debugPrint('Could not update the registered push installation: $error');
    }
  }
}
