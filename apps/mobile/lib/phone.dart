import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/timezone.dart' as tz;

import 'data/records.dart';

/// A notification the phone shows later.
typedef Alert = ({DateTime at, String title, String body});

/// How an unlock request ended.
enum Unlock { done, cancelled, noScreenLock, tooManyTries, failed }

/// What the app asks of the phone. Tests use one that only pretends.
abstract interface class Phone {
  Future<bool> alertsAllowed();

  /// Shows the phone's permission question when it is needed.
  Future<bool> askForAlerts();

  /// Replaces every waiting alert.
  Future<void> setAlerts(List<Alert> next);

  /// Asks for the phone's own fingerprint, face or screen lock.
  Future<Unlock> unlock(String why);

  /// Keeps the screen out of the recent apps view.
  Future<void> hidePreview(bool hide);

  /// Lets the person choose where to keep a copy. False when they do not.
  Future<bool> saveFile(File from, String name);

  /// Copies the file the person chooses, or null.
  Future<File?> openFile();

  /// Uses the phone's own camera or gallery, so the app needs no permission.
  Future<List<Uint8List>> pickPhotos({required bool camera});

  /// Photos taken just before Android closed the app.
  Future<List<Uint8List>> lostPhotos();
}

/// Used when no phone is given. It never unlocks anything.
final class NoPhone implements Phone {
  const NoPhone();
  @override
  Future<bool> alertsAllowed() async => false;
  @override
  Future<bool> askForAlerts() async => false;
  @override
  Future<void> setAlerts(List<Alert> next) async {}
  @override
  Future<Unlock> unlock(String why) async => Unlock.failed;
  @override
  Future<void> hidePreview(bool hide) async {}
  @override
  Future<bool> saveFile(File from, String name) async => false;
  @override
  Future<File?> openFile() async => null;
  @override
  Future<List<Uint8List>> pickPhotos({required bool camera}) async => [];
  @override
  Future<List<Uint8List>> lostPhotos() async => [];
}

final class DevicePhone implements Phone {
  static const _privacy = MethodChannel('ph.budgetmates.app/privacy');
  static const _files = MethodChannel('ph.budgetmates.app/files');
  final _alerts = FlutterLocalNotificationsPlugin();
  final _auth = LocalAuthentication();
  Future<void>? _started;

  Future<AndroidFlutterLocalNotificationsPlugin?> _ready() async {
    await (_started ??= _alerts.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
    ));
    return _alerts
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
  }

  @override
  Future<bool> alertsAllowed() async =>
      await (await _ready())?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> askForAlerts() async =>
      await (await _ready())?.requestNotificationsPermission() ?? false;

  @override
  Future<void> setAlerts(List<Alert> next) async {
    await _ready();
    await _alerts.cancelAll();
    for (final (i, a) in next.indexed) {
      await _alerts.zonedSchedule(
        id: i,
        title: a.title,
        body: a.body,
        scheduledDate: tz.TZDateTime.from(a.at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'bills',
            'Bill reminders',
            channelDescription: 'Reminders before a bill is due',
            visibility: NotificationVisibility.private,
          ),
        ),
        // Exact alarms need a permission that Google limits to clock apps.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<Unlock> unlock(String why) async {
    try {
      return await _auth.authenticate(localizedReason: why)
          ? Unlock.done
          : Unlock.cancelled;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout => Unlock.cancelled,
        LocalAuthExceptionCode.noCredentialsSet => Unlock.noScreenLock,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout => Unlock.tooManyTries,
        _ => Unlock.failed,
      };
    } on PlatformException {
      return Unlock.failed;
    }
  }

  @override
  Future<void> hidePreview(bool hide) =>
      _privacy.invokeMethod<void>('hidePreview', hide);

  @override
  Future<bool> saveFile(File from, String name) async =>
      await _files.invokeMethod<bool>('save', {
        'path': from.path,
        'name': name,
      }) ??
      false;

  @override
  Future<File?> openFile() async {
    final folder = Directory(
      '${(await getTemporaryDirectory()).path}/budgetmates',
    );
    await folder.create(recursive: true);
    final copy = File('${folder.path}/open.backup');
    final chosen = await _files.invokeMethod<bool>('open', {'path': copy.path});
    return chosen ?? false ? copy : null;
  }

  @override
  Future<List<Uint8List>> lostPhotos() async {
    if (!Platform.isAndroid) return [];
    final lost = await ImagePicker().retrieveLostData();
    return [for (final f in lost.files ?? <XFile>[]) await f.readAsBytes()];
  }

  @override
  Future<List<Uint8List>> pickPhotos({required bool camera}) async {
    // Large enough to read small print, and a fraction of the full size.
    const side = 2000.0, quality = 80;
    final picker = ImagePicker();
    try {
      final one = camera
          ? await picker.pickImage(
              source: ImageSource.camera,
              maxWidth: side,
              maxHeight: side,
              imageQuality: quality,
            )
          : null;
      final files = camera
          ? [?one]
          : await picker.pickMultiImage(
              maxWidth: side,
              maxHeight: side,
              imageQuality: quality,
            );
      return [for (final f in files) await f.readAsBytes()];
    } on PlatformException catch (e) {
      throw RecordsProblem(switch (e.code) {
        'no_available_camera' => 'This phone has no camera app',
        'camera_access_denied' => 'The camera is off for Budgetmates',
        _ => 'The photo could not be opened',
      });
    }
  }
}
