import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<TimeOfDay?> showAdaptiveCampusTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  String helpText = 'Select time',
}) {
  if (kIsWeb) {
    return showDialog<TimeOfDay>(
      context: context,
      builder: (_) =>
          _SegmentedTimeDialog(initialTime: initialTime, title: helpText),
    );
  }
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    return _showCupertinoTimePicker(
      context: context,
      initialTime: initialTime,
      title: helpText,
    );
  }
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    initialEntryMode: TimePickerEntryMode.dial,
    helpText: helpText,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
      child: child!,
    ),
  );
}

String formatTime24h(TimeOfDay value) =>
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';

String formatTime12h(TimeOfDay value) {
  final hour = value.hourOfPeriod == 0 ? 12 : value.hourOfPeriod;
  final period = value.period == DayPeriod.am ? 'AM' : 'PM';
  return '$hour:${value.minute.toString().padLeft(2, '0')} $period';
}

Future<TimeOfDay?> _showCupertinoTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  required String title,
}) {
  var selected = initialTime;
  return showCupertinoModalPopup<TimeOfDay>(
    context: context,
    builder: (context) => Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Container(
          height: 350,
          decoration: BoxDecoration(
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.systemBackground,
              context,
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 58,
                child: Row(
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.of(context).pop(selected),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  use24hFormat: false,
                  initialDateTime: DateTime(
                    2020,
                    1,
                    1,
                    initialTime.hour,
                    initialTime.minute,
                  ),
                  minuteInterval: 5,
                  onDateTimeChanged: (value) =>
                      selected = TimeOfDay.fromDateTime(value),
                  selectionOverlayBuilder:
                      (
                        context, {
                        required columnCount,
                        required selectedIndex,
                      }) => CupertinoPickerDefaultSelectionOverlay(
                        background: CupertinoColors.systemGrey5.withValues(
                          alpha: 0.78,
                        ),
                        capStartEdge: selectedIndex == 0,
                        capEndEdge: selectedIndex == columnCount - 1,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SegmentedTimeDialog extends StatefulWidget {
  const _SegmentedTimeDialog({required this.initialTime, required this.title});

  final TimeOfDay initialTime;
  final String title;

  @override
  State<_SegmentedTimeDialog> createState() => _SegmentedTimeDialogState();
}

class _SegmentedTimeDialogState extends State<_SegmentedTimeDialog> {
  late int _hour = widget.initialTime.hourOfPeriod == 0
      ? 12
      : widget.initialTime.hourOfPeriod;
  late int _minute = widget.initialTime.minute;
  late DayPeriod _period = widget.initialTime.period;

  TimeOfDay get _value {
    final normalizedHour = _hour == 12 ? 0 : _hour;
    return TimeOfDay(
      hour: normalizedHour + (_period == DayPeriod.pm ? 12 : 0),
      minute: _minute,
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatTime12h(_value),
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 18),
          FocusTraversalGroup(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: _TimeSegment(
                    label: 'Hour',
                    value: _hour.toString().padLeft(2, '0'),
                    onIncrease: () =>
                        setState(() => _hour = _hour == 12 ? 1 : _hour + 1),
                    onDecrease: () =>
                        setState(() => _hour = _hour == 1 ? 12 : _hour - 1),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    ':',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                Expanded(
                  child: _TimeSegment(
                    label: 'Minute',
                    value: _minute.toString().padLeft(2, '0'),
                    onIncrease: () =>
                        setState(() => _minute = (_minute + 5) % 60),
                    onDecrease: () =>
                        setState(() => _minute = (_minute + 55) % 60),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TimeSegment(
                    label: 'Period',
                    value: _period == DayPeriod.am ? 'AM' : 'PM',
                    onIncrease: _togglePeriod,
                    onDecrease: _togglePeriod,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Use ↑ and ↓ to change a segment. Use Tab or ← → to move.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_value),
        child: const Text('Done'),
      ),
    ],
  );

  void _togglePeriod() => setState(
    () => _period = _period == DayPeriod.am ? DayPeriod.pm : DayPeriod.am,
  );
}

class _TimeSegment extends StatefulWidget {
  const _TimeSegment({
    required this.label,
    required this.value,
    required this.onIncrease,
    required this.onDecrease,
  });

  final String label;
  final String value;
  final VoidCallback onIncrease;
  final VoidCallback onDecrease;

  @override
  State<_TimeSegment> createState() => _TimeSegmentState();
}

class _TimeSegmentState extends State<_TimeSegment> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Focus(
      onFocusChange: (value) => setState(() => _focused = value),
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          widget.onIncrease();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          widget.onDecrease();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          node.nextFocus();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          node.previousFocus();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: _focused
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _focused ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: Column(
          children: [
            IconButton(
              tooltip: 'Increase ${widget.label.toLowerCase()}',
              onPressed: widget.onIncrease,
              icon: const Icon(Icons.keyboard_arrow_up_rounded),
            ),
            Text(
              widget.value,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            IconButton(
              tooltip: 'Decrease ${widget.label.toLowerCase()}',
              onPressed: widget.onDecrease,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
            ),
            Text(widget.label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

