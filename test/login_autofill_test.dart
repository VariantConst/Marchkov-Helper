import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marchkov_helper/screens/login/login_page.dart';

void main() {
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
