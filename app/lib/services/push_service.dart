import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'scout_repository.dart';

class PushService {
  PushService(this._repository);

  final ScoutRepository _repository;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  static bool get isFirebaseReady => Firebase.apps.isNotEmpty;

  String get _platformName {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => defaultTargetPlatform.name,
    };
  }

  Future<void> registerAndListen({
    required String ownerId,
    required void Function(String title, String body) onForegroundMessage,
    required VoidCallback onOpenSummaryRequested,
  }) async {
    if (!isFirebaseReady) {
      debugPrint('PushService: Firebase not configured yet; skipping FCM setup.');
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _repository.upsertDeviceToken(
          ownerId: ownerId,
          fcmToken: token,
          platform: _platformName,
        );
      }

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) async {
        try {
          await _repository.upsertDeviceToken(
            ownerId: ownerId,
            fcmToken: newToken,
            platform: _platformName,
          );
        } catch (err) {
          debugPrint('PushService: token refresh upsert failed: $err');
        }
      });

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title ?? 'Morning Scout';
        final body = message.notification?.body ?? 'New overnight summary ready.';
        onForegroundMessage(title, body);
      });

      await _openedAppSub?.cancel();
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((_) {
        onOpenSummaryRequested();
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        onOpenSummaryRequested();
      }
    } catch (err) {
      debugPrint('PushService: FCM registration skipped due to error: $err');
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
  }
}
