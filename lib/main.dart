import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'call_controls.dart';
import 'call_screen.dart';
import 'device.dart';
import 'notes_db.dart';
import 'screens/home_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(Device(), await NotesDb.open());
  runApp(CallingApp(state: state));
  await state.start();
}

/// Started by CallScreenEngine in Kotlin, separately from the rest of the app,
/// so a call never has to wait for the call log or contacts to load.
@pragma('vm:entry-point')
void callMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CallApp(controls: CallControls()));
}

class CallingApp extends StatelessWidget {
  const CallingApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NoteDial',
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: HomeScreen(state: state),
  );
}
