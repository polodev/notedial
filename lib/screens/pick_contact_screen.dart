import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';
import '../widgets.dart';
import 'contact_list.dart';

/// Lets the user pick one contact, returned through Navigator.pop.
class PickContactScreen extends StatefulWidget {
  const PickContactScreen({super.key, required this.state});
  final AppState state;

  @override
  State<PickContactScreen> createState() => _PickContactScreenState();
}

class _PickContactScreenState extends State<PickContactScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final found = findPeople(widget.state, _query);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(hintText: 'Add a favorite', border: InputBorder.none),
        ),
      ),
      body: found.isEmpty
          ? const EmptyMessage('Nobody found.')
          : ListView.builder(
              itemCount: found.length,
              itemBuilder: (_, i) => ListTile(
                leading: PersonAvatar(name: found[i].name, photo: found[i].photo),
                title: Text(found[i].name),
                subtitle: Text(widget.state.matcher.pretty(found[i].number)),
                onTap: () => Navigator.pop<Person>(context, found[i]),
              ),
            ),
    );
  }
}
