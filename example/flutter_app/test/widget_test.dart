import 'package:flutter_test/flutter_test.dart';
import 'package:reserve_flutter_example/main.dart';

void main() {
  testWidgets('renders login and fetch buttons', (tester) async {
    await tester.pumpWidget(const ReServeExampleApp());

    expect(find.text('ReServe Flutter Example'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Fetch Items'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
  });
}
