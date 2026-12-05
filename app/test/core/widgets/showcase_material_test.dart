import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/core/widgets/ink_paper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final mode in [AppAppearance.light,AppAppearance.dark]) {
    testWidgets('$mode service surfaces remain usable at narrow width and high contrast', (tester) async {
      tester.view.physicalSize = const Size(320,700);tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
      var opened=false;
      await tester.pumpWidget(MaterialApp(theme: mode == AppAppearance.light ? AppTheme.light : AppTheme.dark,
        home: Scaffold(body: MediaQuery(data: const MediaQueryData(highContrast: true),child: ListView(
          padding: const EdgeInsets.all(20),children: [UniCard(onTap: ()=>opened=true,child: const Text('Browse rooms')),
          UniPrimaryButton(label:'Book',onPressed: (){})])))));
      await tester.pumpAndSettle();await tester.tap(find.text('Browse rooms'));
      expect(opened,isTrue);expect(tester.takeException(),isNull);
    });
  }
}
