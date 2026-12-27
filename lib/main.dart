import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/settings_controller.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsController.instance.load();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: JamColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
  runApp(const JamPipeApp());
}

class JamPipeApp extends StatelessWidget {
  const JamPipeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      controller: SettingsController.instance,
      child: MaterialApp(
        title: 'JamPipe',
        debugShowCheckedModeBanner: false,
        theme: buildJamTheme(),
        home: const HomeScreen(),
      ),
    );
  }
}
