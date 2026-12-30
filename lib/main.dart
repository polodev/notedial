import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'device.dart';
import 'notes_db.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(Device(), await NotesDb.open());
  runApp(CallingApp(state: state));
  await state.start();
}

class CallingApp extends StatelessWidget {
  const CallingApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) {
      final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF3B6CB4), brightness: b);
      final back = b == Brightness.light ? scheme.surfaceContainer : scheme.surface;
      return ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: back,
        appBarTheme: AppBarTheme(backgroundColor: back),
      );
    }

    return MaterialApp(
      title: 'NoteDial',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: HomeScreen(state: state),
    );
  }
}
