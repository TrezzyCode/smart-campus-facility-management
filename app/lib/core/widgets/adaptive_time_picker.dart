import 'package:flutter/material.dart';

import 'time_scrubber.dart';

Future<TimeOfDay?> showAdaptiveCampusTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String helpText = 'Select time',
  TimeOfDay minTime = const TimeOfDay(hour: 0, minute: 0),
  TimeOfDay maxTime = const TimeOfDay(hour: 23, minute: 55),
  int minuteStep = 5,
}) {
  assert(minuteStep > 0 && 60 % minuteStep == 0);
  assert(_minutes(minTime) <= _minutes(maxTime));
  return showDialog<TimeOfDay>(
    context: context,
    builder: (context) => _TimeScrubberDialog(
      initialTime: initialTime,
      title: helpText,
      minTime: minTime,
      maxTime: maxTime,
      minuteStep: minuteStep,
    ),
  );
}

int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;

TimeOfDay _fromMinutes(int value) =>
    TimeOfDay(hour: value ~/ 60, minute: value % 60);

String formatTime24h(TimeOfDay value) =>
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';

String formatTime12h(TimeOfDay value) {
  final hour = value.hourOfPeriod == 0 ? 12 : value.hourOfPeriod;
  final period = value.period == DayPeriod.am ? 'AM' : 'PM';
  return '$hour:${value.minute.toString().padLeft(2, '0')} $period';
}

class _TimeScrubberDialog extends StatefulWidget {
  const _TimeScrubberDialog({
    required this.initialTime,
    required this.title,
    required this.minTime,
    required this.maxTime,
    required this.minuteStep,
  });

  final TimeOfDay initialTime;
  final String title;
  final TimeOfDay minTime;
  final TimeOfDay maxTime;
  final int minuteStep;

  @override
  State<_TimeScrubberDialog> createState() => _TimeScrubberDialogState();
}

class _TimeScrubberDialogState extends State<_TimeScrubberDialog> {
  late TimeOfDay _selected = _fromMinutes(
    ((_minutes(widget.initialTime) / widget.minuteStep).round() *
            widget.minuteStep)
        .clamp(_minutes(widget.minTime), _minutes(widget.maxTime)),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 20),
                TimeScrubber(
                  initialTime: _selected,
                  minTime: widget.minTime,
                  maxTime: widget.maxTime,
                  minuteStep: widget.minuteStep,
                  onChanged: (value) => _selected = value,
                ),
                const SizedBox(height: 12),
                Text(
                  'Drag the ruler or use the arrows to adjust time',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(_selected),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
