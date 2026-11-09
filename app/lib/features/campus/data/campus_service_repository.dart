import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/backend_providers.dart';

class CampusServiceFailure implements Exception {
  const CampusServiceFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class CampusRoom {
  const CampusRoom({
    required this.id,
    required this.block,
    required this.code,
    required this.name,
    required this.capacity,
  });

  factory CampusRoom.fromJson(Map<String, dynamic> json) => CampusRoom(
    id: json['id'] as String,
    block: json['block'] as String,
    code: json['code'] as String,
    name: json['name'] as String,
    capacity: json['capacity'] as int,
  );

  final String id;
  final String block;
  final String code;
  final String name;
  final int capacity;
}

class CampusBooking {
  const CampusBooking({
    required this.id,
    required this.roomCode,
    required this.roomName,
    required this.block,
    required this.startsAt,
    required this.endsAt,
    required this.status,
  });

  factory CampusBooking.fromJson(Map<String, dynamic> json) {
    final room = json['campus_rooms'] as Map<String, dynamic>;
    return CampusBooking(
      id: json['id'] as String,
      roomCode: room['code'] as String,
      roomName: room['name'] as String,
      block: room['block'] as String,
      startsAt: DateTime.parse(json['starts_at'] as String).toLocal(),
      endsAt: DateTime.parse(json['ends_at'] as String).toLocal(),
      status: json['status'] as String,
    );
  }

  final String id;
  final String roomCode;
  final String roomName;
  final String block;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status;
}

class CampusRoomBookingWindow {
  const CampusRoomBookingWindow({
    required this.roomId,
    required this.startsAt,
    required this.endsAt,
  });

  factory CampusRoomBookingWindow.fromJson(Map<String, dynamic> json) =>
      CampusRoomBookingWindow(
        roomId: json['room_id'] as String,
        startsAt: _timeOfDayFromDatabase(json['starts_at'] as String),
        endsAt: _timeOfDayFromDatabase(json['ends_at'] as String),
      );

  final String roomId;
  final DateTime startsAt;
  final DateTime endsAt;
}

class CampusSchedule {
  const CampusSchedule({
    required this.id,
    required this.title,
    required this.roomId,
    required this.roomCode,
    required this.roomName,
    required this.block,
    required this.weekday,
    required this.startsAt,
    required this.endsAt,
    required this.teacherName,
    required this.createdBy,
    required this.canManage,
  });

  factory CampusSchedule.fromJson(Map<String, dynamic> json) => CampusSchedule(
    id: json['id'] as String,
    title: json['title'] as String,
    roomId: json['room_id'] as String,
    roomCode: json['room_code'] as String,
    roomName: json['room_name'] as String,
    block: json['block'] as String,
    weekday: json['weekday'] as int,
    startsAt: json['starts_at'] as String,
    endsAt: json['ends_at'] as String,
    teacherName: json['teacher_full_name'] as String? ?? 'Campus staff',
    createdBy: json['created_by'] as String,
    canManage: json['can_manage'] as bool? ?? false,
  );

  final String id;
  final String title;
  final String roomId;
  final String roomCode;
  final String roomName;
  final String block;
  final int weekday;
  final String startsAt;
  final String endsAt;
  final String teacherName;
  final String createdBy;
  final bool canManage;

  String get timeLabel =>
      '${_formatStoredTime(startsAt)}–${_formatStoredTime(endsAt)}';
  String get locationLabel => '$block · $roomCode · $roomName';
}

class CampusStudent {
  const CampusStudent({
    required this.id,
    required this.email,
    required this.fullName,
  });

  factory CampusStudent.fromJson(Map<String, dynamic> json) => CampusStudent(
    id: json['id'] as String,
    email: json['email'] as String,
    fullName: json['full_name'] as String,
  );

  final String id;
  final String email;
  final String fullName;
}

class AttendanceTodayItem {
  const AttendanceTodayItem({
    required this.scheduleId,
    required this.title,
    required this.roomCode,
    required this.roomName,
    required this.block,
    required this.startsAt,
    required this.endsAt,
    required this.attended,
  });

  factory AttendanceTodayItem.fromJson(Map<String, dynamic> json) =>
      AttendanceTodayItem(
        scheduleId: json['schedule_id'] as String,
        title: json['title'] as String,
        roomCode: json['room_code'] as String,
        roomName: json['room_name'] as String,
        block: json['block'] as String,
        startsAt: json['starts_at'] as String,
        endsAt: json['ends_at'] as String,
        attended: json['attended'] as bool,
      );

  final String scheduleId;
  final String title;
  final String roomCode;
  final String roomName;
  final String block;
  final String startsAt;
  final String endsAt;
  final bool attended;

  String get timeLabel =>
      '${_formatStoredTime(startsAt)}–${_formatStoredTime(endsAt)}';
  String get locationLabel => '$block · $roomCode · $roomName';
}

class MaintenanceRequestItem {
  const MaintenanceRequestItem({
    required this.id,
    required this.location,
    required this.description,
    required this.photoPath,
    required this.status,
    required this.createdAt,
  });

  factory MaintenanceRequestItem.fromJson(Map<String, dynamic> json) =>
      MaintenanceRequestItem(
        id: json['id'] as String,
        location: json['location'] as String,
        description: json['description'] as String,
        photoPath: json['photo_path'] as String?,
        status: json['status'] as String,
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      );

  final String id;
  final String location;
  final String description;
  final String? photoPath;
  final String status;
  final DateTime createdAt;
}

String _formatStoredTime(String value) {
  final parts = value.split(':');
  final hour24 = int.tryParse(parts.first) ?? 0;
  final minute = parts.length > 1 ? parts[1].padLeft(2, '0') : '00';
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  return '$hour12:$minute ${hour24 < 12 ? 'AM' : 'PM'}';
}

class AttendanceSessionResult {
  const AttendanceSessionResult({
    required this.id,
    required this.code,
    required this.location,
    required this.schedule,
    required this.expiresAt,
  });

  factory AttendanceSessionResult.fromJson(Map<String, dynamic> json) =>
      AttendanceSessionResult(
        id: json['id'] as String,
        code: json['code'] as String,
        location: json['location'] as String,
        schedule: json['schedule_label'] as String,
        expiresAt: DateTime.parse(json['expires_at'] as String).toUtc(),
      );

  final String id;
  final String code;
  final String location;
  final String schedule;
  final DateTime expiresAt;
}

class AttendanceCheckInResult {
  const AttendanceCheckInResult({
    required this.location,
    required this.schedule,
  });

  factory AttendanceCheckInResult.fromJson(Map<String, dynamic> json) =>
      AttendanceCheckInResult(
        location: json['location'] as String,
        schedule: json['schedule_label'] as String,
      );

  final String location;
  final String schedule;
}

class CampusAnnouncement {
  const CampusAnnouncement({
    required this.id,
    required this.title,
    required this.message,
    required this.priority,
    required this.publishedAt,
    required this.updatedAt,
  });

  factory CampusAnnouncement.fromJson(Map<String, dynamic> json) =>
      CampusAnnouncement(
        id: json['id'] as String,
        title: json['title'] as String,
        message: json['message'] as String,
        priority: json['priority'] as String,
        publishedAt: DateTime.parse(json['published_at'] as String).toLocal(),
        updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
      );

  final String id;
  final String title;
  final String message;
  final String priority;
  final DateTime publishedAt;
  final DateTime updatedAt;

  bool get isImportant => priority == 'important' || priority == 'urgent';
}

class CampusServiceRepository {
  CampusServiceRepository(this._client);

  final SupabaseClient _client;

  Future<List<CampusRoom>> rooms({String? block}) async {
    try {
      var query = _client
          .from('campus_rooms')
          .select('id,block,code,name,capacity')
          .eq('is_active', true);
      if (block != null) query = query.eq('block', block);
      final rows = await query.order('code');
      return (rows as List<dynamic>)
          .map((row) => CampusRoom.fromJson(row as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<Set<String>> bookedRoomIds({
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'get_room_availability_local',
        params: {
          'booking_date': _dateForDatabase(startsAt),
          'start_time': _timeForDatabase(startsAt),
          'end_time': _timeForDatabase(endsAt),
        },
      );
      return rows
          .where((row) => (row as Map<String, dynamic>)['is_booked'] as bool)
          .map((row) => (row as Map<String, dynamic>)['room_id'] as String)
          .toSet();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<CampusRoomBookingWindow>> roomBookingWindows(
    DateTime date,
  ) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'get_room_booking_windows_local',
        params: {'booking_date': _dateForDatabase(date)},
      );
      return rows
          .map(
            (row) =>
                CampusRoomBookingWindow.fromJson(row as Map<String, dynamic>),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> createBooking({
    required String roomId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    try {
      await _client.rpc<Object?>(
        'create_room_booking_local',
        params: {
          'target_room_id': roomId,
          'booking_date': _dateForDatabase(startsAt),
          'start_time': _timeForDatabase(startsAt),
          'end_time': _timeForDatabase(endsAt),
        },
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<DateTime> campusNow() async {
    try {
      final value = await _client.rpc<String>('campus_current_datetime');
      return DateTime.parse(value);
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<CampusBooking>> myBookings() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        throw const CampusServiceFailure('Sign in to view your bookings.');
      }
      final rows = await _client
          .from('room_bookings')
          .select(
            'id,starts_at,ends_at,status,'
            'campus_rooms!inner(block,code,name)',
          )
          .eq('user_id', userId)
          .order('starts_at', ascending: false);
      return (rows as List<dynamic>)
          .map((row) => CampusBooking.fromJson(row as Map<String, dynamic>))
          .toList();
    } on CampusServiceFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<CampusSchedule>> schedules() async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'list_visible_class_schedules',
      );
      return rows
          .map((row) => CampusSchedule.fromJson(row as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<CampusStudent>> students() async {
    try {
      final rows = await _client.rpc<List<dynamic>>('list_active_students');
      return rows
          .map((row) => CampusStudent.fromJson(row as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> createSchedule({
    required String title,
    required String roomId,
    required int weekday,
    required String startsAt,
    required String endsAt,
    required List<String> studentIds,
  }) async {
    try {
      await _client.rpc<Object?>(
        'create_class_schedule_with_students',
        params: {
          'class_title': title.trim(),
          'target_room_id': roomId,
          'class_weekday': weekday,
          'class_start': startsAt,
          'class_end': endsAt,
          'student_ids': studentIds,
        },
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<String>> scheduleStudentIds(String scheduleId) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'get_schedule_student_ids',
        params: {'target_schedule_id': scheduleId},
      );
      return rows.cast<String>();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> updateSchedule({
    required String scheduleId,
    required String title,
    required String roomId,
    required int weekday,
    required String startsAt,
    required String endsAt,
    required List<String> studentIds,
  }) async {
    try {
      await _client.rpc<Object?>(
        'update_class_schedule_with_students',
        params: {
          'target_schedule_id': scheduleId,
          'class_title': title.trim(),
          'target_room_id': roomId,
          'class_weekday': weekday,
          'class_start': startsAt,
          'class_end': endsAt,
          'student_ids': studentIds,
        },
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> deleteSchedule(String scheduleId) async {
    try {
      await _client.rpc<Object?>(
        'delete_class_schedule',
        params: {'target_schedule_id': scheduleId},
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<AttendanceTodayItem>> attendanceToday() async {
    try {
      final rows = await _client.rpc<List<dynamic>>('get_attendance_today');
      return rows
          .map(
            (row) => AttendanceTodayItem.fromJson(row as Map<String, dynamic>),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<String> uploadMaintenancePhoto({
    required Uint8List bytes,
    required String extension,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const CampusServiceFailure('Sign in to upload a photo.');
    }
    if (bytes.length > 5 * 1024 * 1024) {
      throw const CampusServiceFailure('Choose an image smaller than 5 MB.');
    }
    final normalized = switch (extension.toLowerCase()) {
      'png' => 'png',
      'webp' => 'webp',
      _ => 'jpg',
    };
    final contentType = normalized == 'png'
        ? 'image/png'
        : normalized == 'webp'
        ? 'image/webp'
        : 'image/jpeg';
    final path = '$userId/${DateTime.now().microsecondsSinceEpoch}.$normalized';
    try {
      await _client.storage
          .from('maintenance-photos')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
      return path;
    } on StorageException catch (error) {
      throw CampusServiceFailure(error.message);
    }
  }

  Future<void> createMaintenanceRequest({
    required String location,
    required String description,
    String? photoPath,
  }) async {
    try {
      await _client.rpc<Object?>(
        'create_maintenance_request',
        params: {
          'request_location': location.trim(),
          'request_description': description.trim(),
          'request_photo_path': photoPath,
        },
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<MaintenanceRequestItem>> maintenanceRequests() async {
    try {
      final rows = await _client
          .from('maintenance_requests')
          .select('id,location,description,photo_path,status,created_at')
          .order('created_at', ascending: false);
      return (rows as List<dynamic>)
          .map(
            (row) =>
                MaintenanceRequestItem.fromJson(row as Map<String, dynamic>),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> updateMaintenanceRequest({
    required String id,
    required String location,
    required String description,
    String? photoPath,
  }) async {
    try {
      await _client.rpc<Object?>(
        'update_maintenance_request',
        params: {
          'target_request_id': id,
          'request_location': location.trim(),
          'request_description': description.trim(),
          'request_photo_path': photoPath,
        },
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> deleteMaintenanceRequest(String id) async {
    try {
      await _client.rpc<Object?>(
        'delete_maintenance_request',
        params: {'target_request_id': id},
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> updateMaintenanceStatus({
    required String id,
    required String status,
  }) async {
    try {
      await _client.rpc<Object?>(
        'update_maintenance_request_status',
        params: {'target_request_id': id, 'next_status': status},
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<String?> maintenancePhotoUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      return await _client.storage
          .from('maintenance-photos')
          .createSignedUrl(path, 3600);
    } on StorageException {
      return null;
    }
  }

  Future<AttendanceSessionResult> createAttendanceSession({
    required String scheduleId,
  }) async {
    try {
      final response = await _client.rpc<Map<String, dynamic>>(
        'create_attendance_session_for_schedule',
        params: {'target_schedule_id': scheduleId},
      );
      return AttendanceSessionResult.fromJson(response);
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<AttendanceCheckInResult> checkInAttendance({
    required String code,
    required String deviceName,
    required String localIp,
  }) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'check_in_attendance',
        params: {
          'session_code': code,
          'student_device_name': deviceName,
          'student_local_ip': localIp == 'Unavailable' ? null : localIp,
        },
      );
      if (rows.isEmpty) {
        throw const CampusServiceFailure(
          'The attendance session could not be found.',
        );
      }
      return AttendanceCheckInResult.fromJson(
        rows.first as Map<String, dynamic>,
      );
    } on CampusServiceFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> endAttendanceSession(String sessionId) async {
    try {
      await _client.rpc<Object?>(
        'end_attendance_session',
        params: {'target_session_id': sessionId},
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<List<CampusAnnouncement>> announcements() async {
    try {
      final rows = await _client
          .from('announcements')
          .select('id,title,message,priority,published_at,updated_at')
          .eq('is_active', true)
          .order('published_at', ascending: false);
      return (rows as List<dynamic>)
          .map(
            (row) => CampusAnnouncement.fromJson(row as Map<String, dynamic>),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Stream<List<CampusAnnouncement>> watchAnnouncements() => _client
      .from('announcements')
      .stream(primaryKey: ['id'])
      .eq('is_active', true)
      .order('published_at', ascending: false)
      .map(
        (rows) => rows
            .map((row) => CampusAnnouncement.fromJson(row))
            .toList(growable: false),
      );

  Future<List<CampusAnnouncement>> unreadAnnouncements() async {
    try {
      final rows = await _client.rpc<List<dynamic>>('get_unread_announcements');
      return rows
          .map(
            (row) => CampusAnnouncement.fromJson(row as Map<String, dynamic>),
          )
          .toList();
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> publishAnnouncement({
    required String title,
    required String message,
    required String priority,
  }) async {
    try {
      await _client.rpc<Object?>(
        'publish_announcement',
        params: {
          'announcement_title': title.trim(),
          'announcement_message': message.trim(),
          'announcement_priority': priority,
        },
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> updateAnnouncement({
    required String id,
    required String title,
    required String message,
    required String priority,
  }) async {
    try {
      await _client.rpc<Object?>(
        'update_announcement',
        params: {
          'target_announcement_id': id,
          'announcement_title': title.trim(),
          'announcement_message': message.trim(),
          'announcement_priority': priority,
        },
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> deleteAnnouncement(String id) async {
    try {
      await _client.rpc<Object?>(
        'delete_announcement',
        params: {'target_announcement_id': id},
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  Future<void> markAnnouncementRead(String announcementId) async {
    try {
      await _client.rpc<Object?>(
        'mark_announcement_read',
        params: {'target_announcement_id': announcementId},
      );
    } on PostgrestException catch (error) {
      throw CampusServiceFailure(_messageFor(error));
    }
  }

  String _messageFor(PostgrestException error) {
    final message = error.message.toLowerCase();
    if (message.contains('attendance session has expired')) {
      return 'This attendance session has expired.';
    }
    if (error.code == '42702') {
      return 'The attendance database fix is not installed yet. Run Migration 5.';
    }
    if (message.contains('attendance session not found')) {
      return 'The code is incorrect or the session has ended.';
    }
    if (message.contains('staff access required')) {
      return 'This action requires a staff or administrator account.';
    }
    if (message.contains('student access required')) {
      return 'Attendance check-in requires a student account.';
    }
    if (message.contains('invalid input syntax for type inet')) {
      return 'The device network address is unavailable. Reconnect and try again.';
    }
    if (message.contains('duplicate key') ||
        message.contains('already checked') ||
        message.contains('already recorded')) {
      return 'Attendance has already been recorded for this session.';
    }
    if (message.contains('not enrolled')) {
      return 'This class is not assigned to your student account.';
    }
    if (message.contains('three hours before class')) {
      return 'You can generate the attendance code from 3 hours before class until the class ends.';
    }
    if (message.contains('scheduled class time')) {
      return 'Attendance can only be taken during the scheduled class time.';
    }
    if (message.contains('schedule belongs to another room')) {
      return 'Choose a schedule that uses the selected room.';
    }
    if (message.contains('schedule not found')) {
      return 'That class is no longer available. Refresh the schedule.';
    }
    if (message.contains('already has a class')) {
      return 'That room already has a class during the selected time.';
    }
    if (message.contains('end time')) {
      return 'The class end time must be later than its start time.';
    }
    if (message.contains('room is already booked')) {
      return 'That room is already booked for the selected time.';
    }
    if (message.contains('booking must start in the future')) {
      return 'That start time has already passed according to campus time. Choose a later date and time.';
    }
    if (message.contains('opening hours')) {
      return 'Bookings are available from 8:00 AM to 8:00 PM.';
    }
    if (message.contains('two hours')) {
      return 'Each booking can be no longer than 2 hours.';
    }
    if (message.contains('not authorized') ||
        message.contains('permission denied')) {
      return 'Your account does not have permission for this action.';
    }
    if (message.contains('function') || message.contains('relation')) {
      return 'The campus database update has not been installed yet.';
    }
    if (error.code == 'P0001') return error.message;
    return 'The campus service could not complete this request. '
        'Please refresh and try again (${error.code ?? 'database error'}).';
  }
}

final campusServiceRepositoryProvider = Provider<CampusServiceRepository?>((
  ref,
) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : CampusServiceRepository(client);
});

String _dateForDatabase(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

String _timeForDatabase(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';

DateTime _timeOfDayFromDatabase(String value) {
  final parts = value.split(':');
  return DateTime(
    2000,
    1,
    1,
    int.tryParse(parts.first) ?? 0,
    parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
  );
}
