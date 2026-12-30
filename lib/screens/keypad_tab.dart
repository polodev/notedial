import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../phone_utils.dart';
import '../widgets.dart';

class KeypadTab extends StatefulWidget {
  const KeypadTab({super.key, required this.state});
  final AppState state;

  @override
  State<KeypadTab> createState() => _KeypadTabState();
}

class _KeypadTabState extends State<KeypadTab> {
  final _number = TextEditingController();

  static const _keys = [
    ('1', ''), ('2', 'ABC'), ('3', 'DEF'),
    ('4', 'GHI'), ('5', 'JKL'), ('6', 'MNO'),
    ('7', 'PQRS'), ('8', 'TUV'), ('9', 'WXYZ'),
    ('*', ''), ('0', '+'), ('#', ''), //
  ];

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  /// Replaces the selection, or types at the cursor (the end by default).
  void _edit(String insert, {int deleteBefore = 0}) {
    HapticFeedback.selectionClick();
    final text = _number.text;
    final sel = _number.selection;
    var start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    if (start == end) start = (start - deleteBefore).clamp(0, end);
    setState(() {
      _number.value = TextEditingValue(
        text: text.replaceRange(start, end, insert),
        selection: TextSelection.collapsed(offset: start + insert.length),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typed = _number.text;
    final matches = [
      for (final p in widget.state.people)
        if (keypadMatches(typed, name: p.name, number: p.number)) p,
    ];
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: matches.length,
            itemBuilder: (_, i) => ContactRow(state: widget.state, person: matches[i]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _number,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.none,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+*#]'))],
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium,
            decoration: InputDecoration(
              hintText: 'Enter a number',
              border: InputBorder.none,
              prefixIcon: const SizedBox(width: 48),
              suffixIcon: typed.isEmpty
                  ? const SizedBox(width: 48)
                  : GestureDetector(
                      onLongPress: () => setState(_number.clear),
                      child: IconButton(
                        icon: const Icon(Icons.backspace_outlined, semanticLabel: 'Delete'),
                        onPressed: () => _edit('', deleteBefore: 1),
                      ),
                    ),
            ),
          ),
        ),
        for (var row = 0; row < 4; row++)
          Row(
            children: [
              for (final (digit, letters) in _keys.skip(row * 3).take(3))
                Expanded(
                  child: InkWell(
                    onTap: () => _edit(digit),
                    onLongPress: digit == '0' ? () => _edit('+') : null,
                    child: SizedBox(
                      height: 60,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          children: [
                            Text(digit, style: theme.textTheme.headlineSmall),
                            if (letters.isNotEmpty)
                              Text(letters, style: theme.textTheme.labelSmall),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        SizedBox(
          height: 72,
          child: typed.isEmpty
              ? null
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Notes and details',
                      icon: const Icon(Icons.sticky_note_2_outlined),
                      onPressed: () => openPerson(context, widget.state, typed),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ChatButtons(state: widget.state, number: typed),
                      ),
                    ),
                    CallButton(state: widget.state, number: typed),
                  ],
                ),
        ),
      ],
    );
  }
}
