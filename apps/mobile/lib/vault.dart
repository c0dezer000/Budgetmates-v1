import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'budget.dart';

abstract class PlanStore {
  Future<Budget?> load();
  Future<void> write(Budget? value);
}

class DeviceStore implements PlanStore {
  static const key = 'budgetmates.personal.v1';
  final storage = const FlutterSecureStorage(
    // A reset would silently erase the plan, or later the database key.
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  @override
  Future<Budget?> load() async {
    final raw = await storage.read(key: key);
    return raw == null ? null : Budget.decode(raw);
  }

  @override
  Future<void> write(Budget? value) => value == null
      ? storage.delete(key: key)
      : storage.write(key: key, value: value.encode());
}
