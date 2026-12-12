import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/screens/login/login_page.dart';

void main() {
  testWidgets('long press requests Android autofill for the active field',
      (tester) async {
    const channel = MethodChannel('marchkov/autofill');
    final messenger = tester.binding.defaultBinaryMessenger;
    final requests = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(home: LoginPage()));
    for (final index in [0, 1]) {
      final input = find.byType(EditableText).at(index);
      if (index == 0) await tester.enterText(input, 'sample');
      await tester.longPress(input);
      await tester.pumpAndSettle();
      expect(find.text('自动填充'), findsOneWidget);
      await tester.tap(find.text('自动填充'));
      await tester.pumpAndSettle();
      expect(requests, hasLength(index + 1));
      expect(requests.last.method, 'request');
      final args = requests.last.arguments as Map;
      expect(args.keys, unorderedEquals(['id', 'bounds']));
      expect(args['id'], tester.state<EditableTextState>(input).autofillId);
      expect(args['bounds'], hasLength(4));
    }
  });

  testWidgets('login groups username and password for native autofill',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: LoginPage()));
    final fields =
        tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields, hasLength(2));
    expect(fields.first.autofillHints, [AutofillHints.username]);
    expect(fields.last.autofillHints, [AutofillHints.password]);
    expect(fields.last.obscureText, isTrue);
    expect(fields.last.autocorrect, isFalse);
    expect(fields.last.enableSuggestions, isFalse);
    await tester.showKeyboard(find.byType(TextField).first);
    final configs = tester.testTextInput.setClientArgs!['fields'] as List;
    expect(configs.map((field) => field['autofill']['hints']), [
      [AutofillHints.username],
      [AutofillHints.password],
    ]);
    final group = find.byType(AutofillGroup);
    expect(group, findsOneWidget);
    expect(find.descendant(of: group, matching: find.byType(TextField)),
        findsNWidgets(2));
    expect(tester.widget<AutofillGroup>(group).onDisposeAction,
        AutofillContextAction.cancel);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump();
    final password = tester.widget<TextField>(find.byType(TextField).last);
    expect(password.obscureText, isFalse);
    expect(password.autofillHints, [AutofillHints.password]);
  });
}
