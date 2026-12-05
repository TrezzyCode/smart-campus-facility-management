import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/theme/uni_icons.dart';
import 'package:uniserve_app/features/campus/presentation/messaging_workflow.dart';

void main() {
  testWidgets('chat input stays visible and sends typed text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var sends = 0;
    var attachments = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: LiquidChatComposer(
              controller: controller,
              sending: false,
              hint: 'Write a message',
              onChanged: (_) {},
              onSend: () => sends++,
              onAddAttachment: () => attachments++,
            ),
          ),
        ),
      ),
    );

    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, LucideIcons.arrowUp),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    await tester.tap(find.byTooltip('Add attachment'));

    expect(sends, 1);
    expect(attachments, 1);
    expect(tester.takeException(), isNull);
  });
}
