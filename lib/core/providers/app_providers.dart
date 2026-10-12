import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';

// Current active locale (en / ar)
final localeProvider = StateProvider<String>((ref) => 'ar');

// Global Auth State
final authStateProvider = StateProvider<bool>((ref) => false);

// Theme mode provider (light/dark)
final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);