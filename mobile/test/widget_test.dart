import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rental_car/app/theme/app_theme.dart';
import 'package:rental_car/core/widgets/app_text_field.dart';
import 'package:rental_car/features/add_vehicle/models/add_vehicle_draft.dart';
import 'package:rental_car/features/add_vehicle/presentation/screens/vehicle_info_screen.dart';
import 'package:rental_car/features/home/presentation/screens/home_screen.dart';
import 'package:rental_car/main.dart';

void main() {
  testWidgets(
    'Add Car shows a back arrow while the Cars screen keeps its menu',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: VehicleInfoScreen(draft: AddVehicleDraft()),
        ),
      );
      await tester.pump();

      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsNothing);

      await tester.pumpWidget(const RentalCar());
      await tester.pump();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsOneWidget);
    },
  );

  testWidgets('Step 1 system back and arrow both confirm entered data', (
    WidgetTester tester,
  ) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    navigatorKey.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => VehicleInfoScreen(draft: AddVehicleDraft()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final modelField = find.descendant(
      of: find.byType(AppTextField).first,
      matching: find.byType(TextFormField),
    );
    await tester.enterText(modelField, 'Civic');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pump();
    expect(tester.widget<TextFormField>(modelField).controller!.text, 'Civic');

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(find.text('Discard changes?'), findsOneWidget);

    await tester.tap(find.text('Discard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('opens the navigation drawer', (WidgetTester tester) async {
    await tester.pumpWidget(const RentalCar());

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();

    expect(find.text('Finovo'), findsNWidgets(2));
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Cars'), findsNWidgets(2));
    expect(find.text('Light mode'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('shows startup errors and retries initialization', (
    WidgetTester tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      RentalCar(
        startupError: 'Backend URL is not configured.',
        onRetry: () async {
          retried = true;
        },
      ),
    );

    expect(find.text('Backend URL is not configured.'), findsOneWidget);
    expect(find.text('Unable to start the app'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(retried, isTrue);
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
