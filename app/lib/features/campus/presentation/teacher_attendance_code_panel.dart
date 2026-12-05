import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/widgets/ink_paper.dart';
import '../data/campus_service_repository.dart';
import 'teacher_attendance_panel.dart';

/// The server is the source of truth. Leaving this widget never ends a session.
class TeacherAttendanceCodePanel extends ConsumerStatefulWidget {
  const TeacherAttendanceCodePanel({super.key});
  @override
  ConsumerState<TeacherAttendanceCodePanel> createState() =>
      _TeacherAttendanceCodePanelState();
}

class _TeacherAttendanceCodePanelState
    extends ConsumerState<TeacherAttendanceCodePanel>
    with WidgetsBindingObserver {
  List<CampusSchedule> _courses = [];
  String? _selected, _error;
  AttendanceSessionResult? _session;
  bool _loading = true, _busy = false, _foreground = true, _silent = false;
  int _generation = 0, _remaining = 0;
  final _clock = Stopwatch();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _clock.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _timer?.cancel();
    } else if (!_busy) {
      _load();
    }
  }

  void _apply(AttendanceSessionResult? session) {
    _timer?.cancel();
    _clock
      ..reset()
      ..start();
    _session = session;
    _remaining = session == null
        ? 0
        : math.max(
            0,
            session.expiresAt
                .difference(session.serverNow ?? DateTime.now().toUtc())
                .inSeconds,
          );
    final initial = _remaining;
    if (session == null || initial == 0) {
      _session = null;
      _clock.stop();
      return;
    }
    if (!_foreground) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      final remaining = math.max(0, initial - _clock.elapsed.inSeconds);
      setState(() => _remaining = remaining);
      if (remaining == 0) {
        _timer?.cancel();
        _clock.stop();
        setState(() => _session = null);
      } else if (_clock.elapsed.inSeconds % 30 == 0 && !_loading && !_busy) {
        // Reconcile another device ending/rotating this session, without creating a code.
        _load(silent: true);
      }
    });
  }

  Future<void> _load({bool silent = false}) async {
    if (_busy) return;
    final generation = ++_generation;
    final repository = ref.read(campusServiceRepositoryProvider);
    setState(() {
      _loading = true;
      _silent = silent;
    });
    try {
      if (repository == null) {
        throw const CampusServiceFailure('Sign in to load attendance.');
      }
      final results = await Future.wait([
        repository.schedules(),
        repository.activeAttendanceSessions(),
      ]).timeout(const Duration(seconds: 20));
      if (!mounted || generation != _generation) return;
      final courses = (results[0] as List<CampusSchedule>)
          .where((c) => c.canManage)
          .toList();
      final sessions = results[1] as List<AttendanceSessionResult>;
      setState(() {
        _error = null;
        _courses = courses;
        if (!courses.any((c) => c.id == _selected)) {
          _selected = sessions
              .where((s) => courses.any((c) => c.id == s.scheduleId))
              .firstOrNull
              ?.scheduleId;
        }
        _apply(sessions.where((s) => s.scheduleId == _selected).firstOrNull);
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(
        () => _error = error is CampusServiceFailure ? error.message : 'Could not confirm the active code. Check your connection and retry.',
      );
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _change({bool rotate = false, bool end = false}) async {
    final repository = ref.read(campusServiceRepositoryProvider);
    final selected = _selected;
    if (repository == null || selected == null || _busy || _loading) return;
    ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (end) {
        final session = _session;
        if (session != null) {
          await repository
              .endAttendanceSession(session.id)
              .timeout(const Duration(seconds: 20));
        }
        if (mounted) setState(() => _apply(null));
      } else {
        final session =
            await (rotate
                    ? repository.rotateAttendanceSession(selected)
                    : repository.createAttendanceSession(scheduleId: selected))
                .timeout(const Duration(seconds: 20));
        if (mounted) setState(() => _apply(session));
      }
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error is CampusServiceFailure ? error.message : 'The request may have reached the server. Refresh to confirm the code before sharing it.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final disabled = _busy || _loading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  TeacherAttendancePanel(initialScheduleId: _selected),
            ),
          ),
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('View course attendance'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(child: Text('Class attendance code')),
            IconButton(
              tooltip: 'Refresh attendance code',
              onPressed: disabled ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_loading && !_silent) const LinearProgressIndicator(),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: ValueKey('attendance-course-$_selected'),
          initialValue: _selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Scheduled class'),
          items: _courses
              .map(
                (c) => DropdownMenuItem(
                  value: c.id,
                  child: Text(
                    '${c.title} · ${c.timeLabel} · ${c.roomCode}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: disabled
              ? null
              : (id) {
                  setState(() {
                    _selected = id;
                    _apply(null);
                  });
                  _load();
                },
        ),
        const SizedBox(height: 12),
        const Text(
          'Your code is saved for this class until it ends. Leaving this page does not close it.',
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            key: const Key('attendance_code_error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          TextButton(
            onPressed: disabled ? null : _load,
            child: const Text('Retry loading active code'),
          ),
        ],
        if (!_loading && _courses.isEmpty)
          const Text(
            'Create a scheduled class before generating an attendance code.',
          ),
        const SizedBox(height: 16),
        if (session == null)
          UniPrimaryButton(
            label: _busy ? 'Working…' : 'Generate attendance code',
            onPressed: disabled || _selected == null || _error != null
                ? null
                : () => _change(),
          )
        else ...[
          UniCard(
            tilt: false,
            child: Column(
              children: [
                Text(
                  session.schedule,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(session.location, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                if (_error == null && (!_loading || _silent)) ...[
                  ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: QrImageView(
                        data: session.code,
                        size: 148,
                        semanticsLabel: 'Attendance code ${session.code}',
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    session.code,
                    key: const Key('active_attendance_code'),
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(letterSpacing: 5),
                  ),
                  Text(
                    'Valid until ${campusTimeLabel(session.expiresAt)} MYT · '
                    '${(_remaining ~/ 60).toString().padLeft(2, '0')}:${(_remaining % 60).toString().padLeft(2, '0')} remaining',
                  ),
                ] else
                  const Text('Confirming the saved code…'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: disabled || _error != null
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: session.code),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Attendance code copied.'),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.copy),
                label: const Text('Copy code'),
              ),
              OutlinedButton.icon(
                onPressed: disabled || _error != null
                    ? null
                    : () => _change(rotate: true),
                icon: const Icon(Icons.autorenew),
                label: const Text('New code'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          UniOutlineButton(
            label: 'End session',
            onPressed: disabled ? null : () => _change(end: true),
          ),
        ],
      ],
    );
  }
}
