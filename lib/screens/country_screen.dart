import 'package:material_ui/material_ui.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../app_state.dart';
import '../countries.dart';

/// Picks the country used for numbers saved without a country code.
class CountryScreen extends StatefulWidget {
  const CountryScreen({super.key, required this.state});
  final AppState state;

  @override
  State<CountryScreen> createState() => _CountryScreenState();
}

class _CountryScreenState extends State<CountryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final found = [
      for (final e in countryNames.entries)
        if (e.value.toLowerCase().contains(q)) e,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Country')),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Used for numbers saved without a country code.'),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Search country',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: found.length,
              itemBuilder: (_, i) {
                final code = IsoCode.values.byName(found[i].key);
                return ListTile(
                  title: Text(found[i].value),
                  subtitle: Text('+${PhoneNumber(isoCode: code, nsn: '').countryCode}'),
                  trailing: code == widget.state.country ? const Icon(Icons.check) : null,
                  onTap: () {
                    widget.state.setCountry(code);
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
