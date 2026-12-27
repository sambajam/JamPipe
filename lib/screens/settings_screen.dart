import 'package:material_ui/material_ui.dart';

import '../services/settings_controller.dart';
import '../theme.dart';
import '../utils/app_strings.dart';

/// Tela de configurações: idioma do aplicativo e filtros de conteúdo.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = SettingsScope.of(context);
    final settings = controller.settings;
    final strings = controller.strings;
    final filters = settings.filters;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          strings.settingsTitle,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _sectionTitle(strings.appSection),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.appLanguageLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      strings.appLanguageHint,
                      style: const TextStyle(
                        fontSize: 12,
                        color: JamColors.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _languageChip(
                          context,
                          controller,
                          AppLanguage.pt,
                          'Português',
                        ),
                        _languageChip(
                          context,
                          controller,
                          AppLanguage.en,
                          'English',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _sectionTitle(strings.contentFiltersSection),
              Padding(
                padding: const EdgeInsets.only(bottom: 8, left: 2, right: 2),
                child: Text(
                  strings.contentFiltersHint,
                  style: const TextStyle(fontSize: 12, color: JamColors.muted),
                ),
              ),
              _card(
                child: Column(
                  children: [
                    _dropdown(
                      label: strings.regionLabel,
                      icon: Icons.public_rounded,
                      value: filters.region,
                      items: <String, String>{
                        for (final code in AppStrings.regions)
                          code: strings.regionName(code),
                      },
                      onChanged: (value) => controller.setFilters(
                        filters.copyWith(region: value),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _dropdown(
                      label: strings.contentLanguageLabel,
                      icon: Icons.translate_rounded,
                      value: filters.contentLanguage,
                      items: <String, String>{
                        '': strings.anyLanguageLabel,
                        ...AppStrings.contentLanguageNames,
                      },
                      onChanged: (value) => controller.setFilters(
                        filters.copyWith(contentLanguage: value),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _dropdown(
                      label: strings.genreLabel,
                      icon: Icons.category_rounded,
                      value: filters.genre,
                      items: <String, String>{
                        for (final key in AppStrings.genres)
                          key: strings.genreName(key),
                      },
                      onChanged: (value) => controller.setFilters(
                        filters.copyWith(genre: value),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _dropdown(
                      label: strings.yearLabel,
                      icon: Icons.calendar_month_rounded,
                      value: filters.year,
                      items: <String, String>{
                        '': strings.anyLabel,
                        for (final year in _years()) year: year,
                      },
                      onChanged: (value) => controller.setFilters(
                        filters.copyWith(year: value),
                      ),
                    ),
                    if (filters.isActive) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: controller.clearFilters,
                          style: TextButton.styleFrom(
                            foregroundColor: JamColors.primary,
                          ),
                          icon: const Icon(
                            Icons.filter_alt_off_rounded,
                            size: 17,
                          ),
                          label: Text(strings.clearFilters),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static List<String> _years() {
    final current = DateTime.now().year;
    return <String>[for (var year = current; year >= 2008; year--) '$year'];
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: JamColors.muted,
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: JamColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JamColors.border),
      ),
      child: child,
    );
  }

  Widget _languageChip(
    BuildContext context,
    SettingsController controller,
    AppLanguage language,
    String label,
  ) {
    final selected = controller.language == language;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => controller.setLanguage(language),
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: selected ? JamColors.onPrimary : JamColors.muted,
      ),
      selectedColor: JamColors.primary,
      backgroundColor: JamColors.surfaceHigh,
      side: BorderSide(
        color: selected ? Colors.transparent : JamColors.border,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    );
  }

  Widget _dropdown({
    required String label,
    required IconData icon,
    required String value,
    required Map<String, String> items,
    required ValueChanged<String> onChanged,
  }) {
    final safeValue = items.containsKey(value)
        ? value
        : (items.containsKey('') ? '' : items.keys.first);
    return DropdownButtonFormField<String>(
      initialValue: safeValue,
      isExpanded: true,
      dropdownColor: JamColors.surfaceHigh,
      iconEnabledColor: JamColors.muted,
      style: const TextStyle(fontSize: 14, color: JamColors.text),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 13, color: JamColors.muted),
        floatingLabelStyle: const TextStyle(color: JamColors.primary),
        prefixIcon: Icon(icon, size: 19, color: JamColors.primary),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 38,
          minHeight: 38,
        ),
        isDense: true,
        filled: true,
        fillColor: JamColors.surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: JamColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: JamColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: JamColors.primary, width: 1.5),
        ),
      ),
      items: [
        for (final entry in items.entries)
          DropdownMenuItem<String>(
            value: entry.key,
            child: Text(
              entry.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, color: JamColors.text),
            ),
          ),
      ],
      onChanged: (newValue) {
        if (newValue != null) onChanged(newValue);
      },
    );
  }
}
