import 'package:flutter/material.dart';

class AppModule {
  const AppModule({
    required this.title,
    required this.description,
    required this.icon,
    required this.firstStep,
  });

  final String title;
  final String description;
  final IconData icon;
  final String firstStep;

  static const List<AppModule> all = [
    AppModule(
      title: 'User & Role Management',
      description:
          'Accounts, profiles, and student, staff, and administrator access.',
      icon: Icons.manage_accounts_outlined,
      firstStep: 'Set up account records, sign-in, role permissions, and profile editing.',
    ),
    AppModule(
      title: 'Facility / Room Booking',
      description:
          'Browse facilities, request a time, and check booking conflicts.',
      icon: Icons.meeting_room_outlined,
      firstStep: 'Create facility records, booking requests, availability checks, and staff decisions.',
    ),
    AppModule(
      title: 'Maintenance Request',
      description:
          'Report a facility issue and follow its progress to completion.',
      icon: Icons.handyman_outlined,
      firstStep: 'Create requests with validation, then add staff assignment and status updates.',
    ),
    AppModule(
      title: 'Notification & Scheduling',
      description: 'Manage campus schedules and send relevant status updates.',
      icon: Icons.notifications_active_outlined,
      firstStep: 'Add schedule records and in-app notifications before connecting push delivery.',
    ),
    AppModule(
      title: 'Attendance Taking via QR Code',
      description: 'Record facility use by scanning a time-limited QR code.',
      icon: Icons.qr_code_scanner,
      firstStep: 'Create facility-use sessions, validate scans, and prevent duplicate check-ins.',
    ),
    AppModule(
      title: 'Messaging / In-App Chat',
      description:
          'Support student-to-admin messages and student-to-student chat.',
      icon: Icons.chat_bubble_outline,
      firstStep: 'Set up conversations, members, message history, and message ownership rules.',
    ),
  ];
}
