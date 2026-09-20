import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// EcoCast is dark-only. This provider exists for call-site compatibility
/// but always returns [ThemeMode.dark].
final themeModeProvider = Provider<ThemeMode>((_) => ThemeMode.dark);
