import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Versión y compilación reales de la app instalada (de `pubspec.yaml`).
final appInfoProvider = FutureProvider<PackageInfo>((ref) => PackageInfo.fromPlatform());
