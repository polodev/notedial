import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../widgets.dart';
import 'calls_tab.dart';
import 'contact_list.dart';
import 'keypad_tab.dart';
import 'notes_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.state});
  final AppState state;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  bool _askedBefore = false;
  Timer? _lateRefresh;
  late final Timer _everyMinute;
  late final AppLifecycleListener _lifecycle;
  final _scaffold = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();
  final _number = TextEditingController();

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    // Keeps "15 min ago" right while the app stays open.
    _everyMinute = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
    unawaited(state.device.listen(_dial));
    state.device.inCall.addListener(_callChanged);
    _lifecycle = AppLifecycleListener(onResume: _refreshSoon);
  }

  void _callChanged() {
    if (!state.device.inCall.value) _refreshSoon();
  }

  void _refreshSoon() {
    if (!state.ready) return;
    state.refresh();
    // Android writes a finished call to the log a moment after it ends.
    _lateRefresh?.cancel();
    _lateRefresh = Timer(const Duration(seconds: 2), state.refresh);
  }

  @override
  void dispose() {
    state.device.inCall.removeListener(_callChanged);
    _everyMinute.cancel();
    _lateRefresh?.cancel();
    _lifecycle.dispose();
    _search.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _allowAccess(Future<bool> Function() request) async {
    final canAskAgain = await request();
    await state.refresh();
    if (!canAskAgain && _askedBefore) await state.device.openSettings();
    _askedBefore = true;
  }

  /// Another app asked for the keypad, maybe with a number.
  void _dial(String number) {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {
      _tab = 2;
      if (number.isNotEmpty) _number.text = number;
    });
  }

  void _clearSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(_search.clear);
  }

  void _openFromMenu(Widget screen) {
    _scaffold.currentState?.closeDrawer();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final searching = _search.text.trim().isNotEmpty;
      final light = Theme.of(context).brightness == Brightness.light;
      return AnnotatedRegion(
        value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
        child: PopScope(
          canPop: !searching || _tab == 2,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _clearSearch();
          },
          child: Scaffold(
            key: _scaffold,
            drawer: _menu(),
            body: SafeArea(
              bottom: false,
              child: !state.ready
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      children: [
                        if (_tab != 2) _searchBar(context),
                        ValueListenableBuilder(
                          valueListenable: state.device.inCall,
                          builder: (context, inCall, _) => !inCall
                              ? const SizedBox.shrink()
                              : ListTile(
                                  tileColor: const Color(0xFF137A3A),
                                  textColor: Colors.white,
                                  iconColor: Colors.white,
                                  leading: const Icon(Icons.call),
                                  title: const Text('Return to call'),
                                  onTap: () => tryAction(context, state.device.showCall),
                                ),
                        ),
                        if (state.error case final e?)
                          Padding(padding: const EdgeInsets.all(12), child: Text(e)),
                        Expanded(
                          // Keeps the typed number and scroll position between tabs.
                          child: IndexedStack(
                            index: _tab == 2 ? 2 : (searching ? 3 : _tab),
                            children: [
                              state.phoneAccess
                                  ? CallsTab(state: state)
                                  : EmptyMessage(
                                      'Make NoteDial your phone app to make and answer calls here.\n\n'
                                      'It reads your call log and contacts to show them in this app. '
                                      'It has no internet access, so it cannot send them anywhere.\n\n'
                                      'You can switch back at any time in Android Settings.',
                                      button: 'Set as phone app',
                                      onPressed: () =>
                                          _allowAccess(state.device.requestPhoneAccess),
                                    ),
                              state.contactsAccess
                                  ? ContactList(state: state, people: state.people)
                                  : EmptyMessage(
                                      'Allow contacts access to see your contacts here.',
                                      button: 'Allow access',
                                      onPressed: () =>
                                          _allowAccess(state.device.requestContactsAccess),
                                    ),
                              KeypadTab(state: state, number: _number),
                              if (searching)
                                ContactList(
                                  state: state,
                                  people: findPeople(state, _search.text, includeCalls: true),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                _clearSearch();
                setState(() => _tab = i);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'Contacts',
                ),
                NavigationDestination(icon: Icon(Icons.dialpad), label: 'Keypad'),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _searchBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: SearchBar(
        controller: _search,
        hintText: 'Search contacts',
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(
          scheme.brightness == Brightness.light
              ? scheme.surfaceBright
              : scheme.surfaceContainerHigh,
        ),
        leading: IconButton(
          tooltip: 'Menu',
          icon: const Icon(Icons.menu),
          onPressed: () => _scaffold.currentState?.openDrawer(),
        ),
        trailing: [
          if (_search.text.isNotEmpty)
            IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: _clearSearch),
        ],
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _menu() => Drawer(
    child: SafeArea(
      child: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text('NoteDial', style: TextStyle(fontSize: 20)),
          ),
          ListTile(
            leading: const Icon(Icons.sticky_note_2_outlined),
            title: const Text('Notes'),
            onTap: () => _openFromMenu(NotesScreen(state: state)),
          ),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            onTap: () => _openFromMenu(SettingsScreen(state: state)),
          ),
        ],
      ),
    ),
  );
}
