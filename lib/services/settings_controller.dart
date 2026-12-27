import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../utils/app_strings.dart';

/// Guarda as preferências no aparelho (SharedPreferences no Android,
/// NSUserDefaults no iPhone). Se o canal não existir, o app segue com os
/// valores em memória.
class SettingsStore {
  const SettingsStore._();

  static const MethodChannel _channel = MethodChannel(
    'com.jampipe.app/settings',
  );

  static Future<String?> load() async {
    try {
      return await _channel.invokeMethod<String>('load');
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String data) async {
    try {
      await _channel.invokeMethod<void>('save', <String, dynamic>{'data': data});
    } catch (_) {
      // Sem armazenamento nativo: mantém apenas em memória.
    }
  }
}

/// Preferências do aplicativo, lidas e salvas no aparelho.
class SettingsController extends ChangeNotifier {
  SettingsController({AppSettings initial = const AppSettings()})
    : _settings = initial {
    currentAppLanguage = initial.language;
  }

  static final SettingsController instance = SettingsController();

  AppSettings _settings;

  AppSettings get settings => _settings;
  AppLanguage get language => _settings.language;
  ContentFilters get filters => _settings.filters;
  AppStrings get strings => AppStrings(_settings.language);

  Future<void> load() async {
    final raw = await SettingsStore.load();
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _settings = AppSettings.fromJson(Map<String, dynamic>.from(decoded));
        currentAppLanguage = _settings.language;
        notifyListeners();
      }
    } catch (_) {
      // Dados antigos ou inválidos: mantém o padrão.
    }
  }

  Future<void> setLanguage(AppLanguage language) async {
    if (language == _settings.language) return;
    _settings = _settings.copyWith(language: language);
    currentAppLanguage = language;
    notifyListeners();
    await _persist();
  }

  Future<void> setFilters(ContentFilters filters) async {
    if (filters == _settings.filters) return;
    _settings = _settings.copyWith(filters: filters);
    notifyListeners();
    await _persist();
  }

  Future<void> clearFilters() => setFilters(const ContentFilters());

  Future<void> _persist() async {
    await SettingsStore.save(jsonEncode(_settings.toJson()));
  }
}

/// Deixa as preferências disponíveis para todas as telas e reconstrói quem
/// depende delas quando algo muda.
class SettingsScope extends InheritedNotifier<SettingsController> {
  const SettingsScope({
    super.key,
    required SettingsController controller,
    required super.child,
  }) : super(notifier: controller);

  static SettingsController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SettingsScope>();
    return scope?.notifier ?? SettingsController.instance;
  }
}
