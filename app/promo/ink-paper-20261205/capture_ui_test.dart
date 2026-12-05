// Offline visual audit: flutter test tool/capture_theme_review_test.dart
// Uses the real app/screens with in-memory fixtures. Never connects to Supabase.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uniserve_app/app.dart';
import 'package:uniserve_app/core/theme/app_theme.dart';
import 'package:uniserve_app/features/authentication/application/authentication_providers.dart';
import 'package:uniserve_app/features/authentication/data/authentication_repository.dart';
import 'package:uniserve_app/features/authentication/domain/campus_profile.dart';
import 'package:uniserve_app/features/campus/data/campus_service_repository.dart';
import 'package:uniserve_app/features/campus/data/messaging_repository.dart';
import 'package:uniserve_app/core/widgets/ink_paper.dart';
import 'package:uniserve_app/features/campus/presentation/chat_contact_picker.dart';
import 'package:uniserve_app/features/campus/presentation/teacher_attendance_panel.dart';
import 'package:uniserve_app/features/campus/presentation/teacher_attendance_code_panel.dart';

import '../../test/features/campus/attendance_models_test.dart'
    show attendanceReportJson;

SupabaseClient fixtureClient() => SupabaseClient(
  'https://example.test',
  'fixture',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

class _Auth extends AuthenticationRepository {
  _Auth() : super(fixtureClient());
  @override
  String get currentUserId => 'film-demo';
  @override
  bool get hasSession => true;
  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();
  @override
  Future<CampusProfile?> restoreProfile() async => const CampusProfile(
    id: 'film-demo',
    email: 'student@example.test',
    fullName: 'Alex Tan',
    role: CampusAccountRole.student,
    isActive: true,
  );
}

class _Campus extends CampusServiceRepository {
  _Campus() : super(fixtureClient());
  bool teacherMode = false;
  @override Future<List<MaintenanceRequestItem>> maintenanceRequests() async => [];
  List<CampusSchedule> get lessons => [
    CampusSchedule(
      id: 'course-design',
      title: 'Software Design',
      roomId: 'A101',
      roomCode: 'A101',
      roomName: 'Seminar Room',
      block: 'Block A',
      weekday: 6,
      startsAt: '18:00',
      endsAt: '19:30',
      teacherName: 'Maya Chen',
      createdBy: 'film-teacher',
      canManage: teacherMode,
    ),
    CampusSchedule(
      id: 'course-data',
      title: 'Database Systems',
      roomId: 'B201',
      roomCode: 'B201',
      roomName: 'Computer Lab',
      block: 'Block B',
      weekday: 6,
      startsAt: '20:00',
      endsAt: '21:30',
      teacherName: 'Sam Lee',
      createdBy: 'film-teacher',
      canManage: teacherMode,
    ),
  ];
  @override
  Future<List<CampusSchedule>> schedules() async => lessons;
  @override
  Future<List<CampusBooking>> myBookings() async => [
    CampusBooking(
      id: 'demo-booking',
      roomCode: 'A102',
      roomName: 'Study Room',
      block: 'Block A',
      startsAt: DateTime(2026, 12, 5, 17),
      endsAt: DateTime(2026, 12, 5, 18),
      status: 'confirmed',
    ),
  ];
  @override
  Future<DateTime> campusNow() async => DateTime(2026, 12, 5, 15);
  @override
  Future<Set<String>> bookedRoomIds({
    required DateTime startsAt,
    required DateTime endsAt,
  }) async => {'A103'};
  @override
  Future<List<CampusRoomBookingWindow>> roomBookingWindows(
    DateTime date,
  ) async => [];
  @override
  Future<List<CampusAnnouncement>> unreadAnnouncements() async => [];
  @override
  Future<List<CampusAnnouncement>> announcements() async => [
    CampusAnnouncement(
      id: 'film-announcement',
      title: 'A week of new ideas',
      message: 'Join Campus Innovation Week in the Main Hall. Explore student projects, meet your campus teams and find your next collaboration.\n\nMonday to Friday, 10 AM to 4 PM. All students are welcome.',
      priority: 'important',
      publishedAt: DateTime(2026, 12, 4),
      updatedAt: DateTime(2026, 12, 4),
    ),
  ];
  @override
  Future<void> markAnnouncementRead(
    String id, {
    DateTime? expectedVersion,
  }) async {}
  @override
  Stream<void> watchScheduleChanges() => const Stream.empty();
  @override
  Stream<List<CampusAnnouncement>> watchAnnouncements() =>
      Stream.fromFuture(announcements());
  @override
  Future<List<CampusStudent>> students() async => [];
  @override
  Future<List<CampusRoom>> rooms({String? block}) async => [
    for (final r in [
      ('A101', 'Seminar Room', 24),
      ('A102', 'Study Room', 8),
      ('A103', 'Tutorial Room', 30),
      ('B201', 'Computer Lab', 32),
      ('B202', 'Project Room', 12),
      ('C301', 'Innovation Lab', 20),
    ])
      CampusRoom(
        id: r.$1,
        block: 'Block ${r.$1[0]}',
        code: r.$1,
        name: r.$2,
        capacity: r.$3,
      ),
  ];
  @override
  Future<List<CampusSchedule>> teacherAttendanceCourses() async => lessons;
  @override
  Future<List<AttendanceSessionResult>> activeAttendanceSessions() async => [
    AttendanceSessionResult(
      id: 'demo-session',
      code: '031428',
      location: 'Block A · Room A101',
      schedule: 'Software Design',
      scheduleId: 'course-design',
      serverNow: DateTime.utc(2026, 12, 5, 10, 15),
      expiresAt: DateTime.utc(2026, 12, 5, 11, 30),
    ),
  ];
  @override
  Future<TeacherAttendanceReport> teacherAttendanceReport({
    required String scheduleId,
    required DateTime date,
  }) async => TeacherAttendanceReport.fromJson(
    attendanceReportJson(
      id: scheduleId,
      title: 'Software Design',
      students: [
        {
          'student_id': 'alex',
          'full_name': 'Alex Tan',
          'email': 'alex@example.test',
          'student_number': 'STU-001',
          'status': 'attended',
          'checked_in_at': '2026-12-05T10:02:00Z',
          'reported_ip': '192.0.2.18',
          'device_name': 'Android phone',
        },
        {
          'student_id': 'maya',
          'full_name': 'Jamie Lim',
          'email': 'jamie@example.test',
          'student_number': 'STU-002',
          'status': 'attended',
          'checked_in_at': '2026-12-05T10:04:00Z',
          'reported_ip': '192.0.2.24',
          'device_name': 'Campus tablet',
        },
        {
          'student_id': 'sam',
          'full_name': 'Sam Lee',
          'email': 'sam@example.test',
          'student_number': 'STU-003',
          'status': 'absent',
        },
      ],
    )..['can_adjust'] = true
          ..['server_now'] = '2026-12-05T12:00:00Z'
          ..['starts_at'] = '2026-12-05T10:00:00Z'
          ..['ends_at'] = '2026-12-05T11:30:00Z'
          ..['location'] = 'Block A · Room A101',
  );
}

class _Typing implements TypingSession {
  @override
  String get userId => 'film-demo';
  @override
  Stream<String?> get remoteTyping => const Stream.empty();
  @override
  Future<void> send({required String name, required bool typing}) async {}
  @override
  Future<void> dispose() async {}
}

class _Messaging extends MessagingRepository {
  _Messaging() : super(fixtureClient());
  @override
  String get currentUserId => 'film-demo';
  @override
  Stream<List<AppNotification>> notifications() => Stream.value([]);
  @override
  Future<void> refreshNotifications() async {}
  @override
  Future<void> markVisibleNotificationsRead(Set<String> ids) async {}
  @override
  Future<List<ChatContact>> contacts() async => [
    const ChatContact(
      id: 'film-staff',
      fullName: 'Maya Chen',
      email: 'support@example.test',
      role: 'staff',
    ),
  ];
  @override
  Future<String> openConversation(String id) async => 'film-topic';
  @override
  Future<String?> conversationSubject(String id) async =>
      'Room booking question';
  @override
  Future<bool> isConversationOpen(String id) async => true;
  @override
  TypingSession typingSession(String topic) => _Typing();
  @override
  Stream<List<ChatReaction>> reactions({String? conversationId}) =>
      Stream.value([
        const ChatReaction(messageId: 'msg3', userId: 'film-demo', emoji: '❤️'),
      ]);
  @override
  Future<Map<String, ChatSenderProfile>> visibleChatSenders(
    List<String> ids,
  ) async => const {};
  List<ChatMessage> messages(bool direct) => [
    ChatMessage(
      id: 'msg1',
      senderId: 'other',
      senderName: direct ? 'Maya Chen' : 'Jamie Lim',
      body: direct
          ? 'Hi Alex, the study room is available after 3 PM.'
          : 'Project check-in at the library at 2?',
      createdAt: DateTime(2026, 12, 5, 10),
      updatedAt: DateTime(2026, 12, 5, 10),
    ),
    ChatMessage(
      id: 'msg2',
      senderId: currentUserId,
      senderName: 'Alex Tan',
      body: direct
          ? 'Great, can I book it for our team?'
          : 'Yes! I will bring the notes.',
      createdAt: DateTime(2026, 12, 5, 10, 1),
      updatedAt: DateTime(2026, 12, 5, 10, 1),
    ),
    ChatMessage(
      id: 'msg3',
      senderId: 'other',
      senderName: direct ? 'Maya Chen' : 'Jamie Lim',
      body: direct
          ? 'Absolutely. Choose your time under Book a space.'
          : 'See you there.',
      createdAt: DateTime(2026, 12, 5, 10, 2),
      updatedAt: DateTime(2026, 12, 5, 10, 2),
    ),
  ];
  @override
  Stream<List<ChatMessage>> communityMessages() =>
      Stream.value(messages(false));
  @override
  Stream<List<ChatMessage>> directMessages(String id) =>
      Stream.value(messages(true));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final channel in [
      'com.llfbandit.app_links/messages',
      'com.llfbandit.app_links/events',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(channel), (_) async => null);
    }
    for (final entry in {
      'Newsreader': [
        'assets/fonts/Newsreader-Regular.ttf',
        'assets/fonts/Newsreader-Italic.ttf',
      ],
      'Inter': [
        'assets/fonts/Inter-Regular.ttf',
        'assets/fonts/Inter-Medium.ttf',
        'assets/fonts/Inter-SemiBold.ttf',
        'assets/fonts/Inter-Bold.ttf',
      ],
      'UniLucide': ['assets/fonts/lucide.ttf'],
      'MaterialIcons': ['fonts/MaterialIcons-Regular.otf'],
    }.entries) {
      final loader = FontLoader(entry.key);
      for (final path in entry.value) {
        loader.addFont(rootBundle.load(path));
      }
      await loader.load();
    }
  });
  for (final mode in [
    AppAppearance.uniserve,
    AppAppearance.light,
    AppAppearance.dark,
  ]) {
    testWidgets('capture ${mode.name} main screens and child surfaces', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(860, 1900);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // Test-only capture harness lives outside test/ to avoid PNG writes in CI.
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({
        AppTheme.accountKey(AppTheme.appearanceKey, 'film-demo'): mode.name,
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authenticationRepositoryProvider.overrideWithValue(_Auth()),
            campusServiceRepositoryProvider.overrideWithValue(_Campus()),
            messagingRepositoryProvider.overrideWithValue(_Messaging()),
          ],
          child: const RepaintBoundary(
            key: Key('capture'),
            child: UniServeApp(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3300));
      await tester.pumpAndSettle();
      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          for (final asset in [
            'assets/textures/paper_grain.png',
            'assets/brand/uniserve_mark.png',
          ]) {
            await precacheImage(
              AssetImage(asset),
              tester.element(find.byKey(const Key('capture'))),
            );
          }
        });
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('capture')),
        );
        final labels = <String, dynamic>{};
        for (final label in [
          'Software Design',
          'Book a space',
          'Messages',
          'Your campus day',
          'Check in',
          'Schedule',
          'Save profile',
          'Change password',
          'Report an issue',
          'A week of new ideas',
        ]) {
          final match = find.text(label).hitTestable();
          if (match.evaluate().isNotEmpty) {
            final rect = tester.getRect(match.first);
            labels[label] = {
              'x': rect.left,
              'y': rect.top,
              'w': rect.width,
              'h': rect.height,
            };
          }
        }
        for (final entry
            in find.byType(UniCard).hitTestable().evaluate().indexed) {
          final rect = tester.getRect(find.byWidget(entry.$2.widget));
          labels['card-${entry.$1}'] = {
            'x': rect.left,
            'y': rect.top,
            'w': rect.width,
            'h': rect.height,
          };
        }
        await tester.runAsync(() async {
          await File(
            'promo/ink-paper-20261205/public/captures/${mode.name}-$name.layout.json',
          ).writeAsString(
            jsonEncode({
              'width': 430,
              'height': 950,
              'pixelRatio': 3,
              'elements': labels,
            }),
          );
        });

        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 3);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          await File(
            'promo/ink-paper-20261205/public/captures/${mode.name}-$name.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
        });
      }

      await capture('home');
      await tester.tap(find.byTooltip('Services'));
      await capture('services');
      await tester.tap(find.text('Book a space').hitTestable());
      await capture('booking');
      if (mode == AppAppearance.uniserve) {
        await tester.tap(find.textContaining('A101 ·').hitTestable().first);
        await capture('availability');
        // Close availability sheet (no booking is submitted).
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
      }
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Schedule').hitTestable());
      await capture('schedule');
      await tester.tap(find.byKey(const Key('schedule_month_picker')));
      await capture('calendar');
      await tester.tap(find.byKey(const Key('schedule_month_picker')));
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      if (mode == AppAppearance.uniserve) {
        await tester.tap(find.text('Announcements').hitTestable());
        await capture('announcements');
        await tester.tap(find.text('A week of new ideas').hitTestable());
        await capture('announcement-detail');
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Report an issue').hitTestable());
        await capture('maintenance');
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Inbox'));
      await capture('inbox');
      if (mode == AppAppearance.uniserve) {
        await tester.tap(find.text('Staff chat'));
        await tester.pumpAndSettle();
        tester
            .widget<ChatContactPicker>(find.byType(ChatContactPicker))
            .onSelected(
              const ChatContact(
                id: 'film-staff',
                fullName: 'Maya Chen',
                email: 'support@example.test',
                role: 'staff',
              ),
            );
        await capture('private-chat');
      }
      await tester.tap(find.byTooltip('Account'));
      await capture('account');
      expect(find.byKey(const Key('appearance_selector')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
  testWidgets('capture teacher QR, roster and correction', (tester) async {
    tester.view.physicalSize = const Size(860, 1900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Campus()..teacherMode = true;
    Future<void> mount(Widget child) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusServiceRepositoryProvider.overrideWithValue(repo)],
          child: RepaintBoundary(
            key: const Key('teacher-capture'),
            child: MaterialApp(debugShowCheckedModeBanner: false, theme: AppTheme.uniserve, home: child),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> snap(String name) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final b = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('teacher-capture')),
      );
      final boxes=<String,dynamic>{};
      for(final type in [AlertDialog,UniCard]) {
        for(final e in find.byType(type).hitTestable().evaluate().indexed) {
          final rect=tester.getRect(find.byWidget(e.$2.widget));
          boxes['$type-${e.$1}']={'x':rect.left,'y':rect.top,'w':rect.width,'h':rect.height};
        }
      }
      await tester.runAsync(() async {await File('promo/ink-paper-20261205/public/captures/$name.layout.json').writeAsString(jsonEncode(boxes));});

      await tester.runAsync(() async {
        final im = await b.toImage(pixelRatio: 3);
        final bytes = await im.toByteData(format: ui.ImageByteFormat.png);
        await File('promo/ink-paper-20261205/public/captures/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        im.dispose();
      });
    }

    await mount(
      const Scaffold(
        appBar: null,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: TeacherAttendanceCodePanel(),
          ),
        ),
      ),
    );
    await snap('teacher-code');
    await mount(
      TeacherAttendancePanel(
        initialDate: DateTime(2026, 12, 5),
        initialScheduleId: 'course-design',
      ),
    );
    await snap('teacher-report');
    final edit = find.byKey(const ValueKey('edit_attendance_alex'));
    await tester.scrollUntilVisible(
      edit,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(tester.element(edit), alignment: .5);
    await tester.pumpAndSettle();
    await snap('teacher-student');
    await Scrollable.ensureVisible(tester.element(edit), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.pumpAndSettle();
    await snap('teacher-correction');
    await tester.pumpWidget(const SizedBox());
  });
}
