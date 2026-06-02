import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartbudget/main.dart';

void main() {
  testWidgets('SmartBudget app loads correctly', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SmartBudgetApp());
    await tester.pumpAndSettle();

    expect(find.text('SmartBudget'), findsOneWidget);
    expect(find.text('Balance total'), findsOneWidget);
  });
}
