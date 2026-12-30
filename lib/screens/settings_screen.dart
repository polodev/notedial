import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../countries.dart';
import '../device.dart';
import '../widgets.dart';
import 'country_screen.dart';

const website = 'https://polodev.github.io/notedial/';
const supportEmail = 'support@englishing.app';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text('Chat buttons', style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final app in ChatApp.values)
            SwitchListTile(
              secondary: ChatIcon(app),
              title: Text(app.label),
              subtitle: Text(
                app.opensChat ? 'Opens the chat' : 'Copies the number and opens ${app.label}',
              ),
              value: state.chatApps.contains(app),
              onChanged: (on) => state.setChatApp(app, on),
            ),
          const Divider(),
          ListTile(
            title: const Text('Country'),
            subtitle: Text(countryNames[state.country.name] ?? state.country.name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => CountryScreen(state: state))),
          ),
          ListTile(
            title: const Text('Contact us or report a concern'),
            subtitle: const Text(supportEmail),
            trailing: const Icon(Icons.mail_outline, size: 20),
            onTap: () => tryAction(
              context,
              () => state.device.openLink('mailto:$supportEmail?subject=NoteDial'),
            ),
          ),
          for (final (title, page) in const [
            ('Privacy policy', 'privacy.html'),
            ('Terms of service', 'terms.html'),
            ('Child safety', 'child-safety.html'),
          ])
            ListTile(
              title: Text(title),
              trailing: const Icon(Icons.open_in_new, size: 20),
              onTap: () => tryAction(context, () => state.device.openLink('$website$page')),
            ),
        ],
      ),
    ),
  );
}
