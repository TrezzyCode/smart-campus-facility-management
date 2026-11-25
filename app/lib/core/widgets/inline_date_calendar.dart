import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'directional_rim.dart';

import 'package:flutter/services.dart';

/// A single, inline month for date-only choices such as room bookings.
class InlineDateCalendar extends StatefulWidget {
  InlineDateCalendar({
    super.key,
    required this.value,
    required this.firstDate,
    required this.lastDate,
    required this.onChanged,
    this.isDateUnavailable,
  }) : assert(!lastDate.isBefore(firstDate));

  final DateTime value;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onChanged;
  final bool Function(DateTime)? isDateUnavailable;

  @override
  State<InlineDateCalendar> createState() => _InlineDateCalendarState();
}

class _InlineDateCalendarState extends State<InlineDateCalendar> {
  late DateTime _visibleMonth;
  late DateTime _focusedDate;
  final FocusNode _focusNode = FocusNode(debugLabel: 'Booking calendar');

  DateTime get _first => DateUtils.dateOnly(widget.firstDate);
  DateTime get _last => DateUtils.dateOnly(widget.lastDate);

  @override
  void initState() {
    super.initState();
    _focusedDate = _clamp(DateUtils.dateOnly(widget.value));
    _visibleMonth = DateTime(_focusedDate.year, _focusedDate.month);
  }

  @override
  void didUpdateWidget(covariant InlineDateCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(oldWidget.value, widget.value)) {
      _focusedDate = _clamp(DateUtils.dateOnly(widget.value));
      _visibleMonth = DateTime(_focusedDate.year, _focusedDate.month);
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  DateTime _clamp(DateTime value) {
    if (value.isBefore(_first)) return _first;
    if (value.isAfter(_last)) return _last;
    return value;
  }

  bool _available(DateTime date) =>
      !date.isBefore(_first) &&
      !date.isAfter(_last) &&
      !(widget.isDateUnavailable?.call(date) ?? false);

  void _showMonth(int offset) {
    final candidate = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + offset,
    );
    if (candidate.isAfter(DateTime(_last.year, _last.month)) ||
        candidate.isBefore(DateTime(_first.year, _first.month))) {
      return;
    }
    setState(() {
      _visibleMonth = candidate;
      final lastDay = DateUtils.getDaysInMonth(candidate.year, candidate.month);
      _focusedDate = _clamp(
        DateTime(
          candidate.year,
          candidate.month,
          _focusedDate.day.clamp(1, lastDay),
        ),
      );
    });
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    DateTime? next;
    if (key == LogicalKeyboardKey.arrowLeft) {
      next = DateTime(
        _focusedDate.year,
        _focusedDate.month,
        _focusedDate.day - 1,
      );
    } else if (key == LogicalKeyboardKey.arrowRight) {
      next = DateTime(
        _focusedDate.year,
        _focusedDate.month,
        _focusedDate.day + 1,
      );
    } else if (key == LogicalKeyboardKey.arrowUp) {
      next = DateTime(
        _focusedDate.year,
        _focusedDate.month,
        _focusedDate.day - 7,
      );
    } else if (key == LogicalKeyboardKey.arrowDown) {
      next = DateTime(
        _focusedDate.year,
        _focusedDate.month,
        _focusedDate.day + 7,
      );
    } else if (key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.pageDown) {
      final shift = HardwareKeyboard.instance.isShiftPressed;
      final offset =
          (key == LogicalKeyboardKey.pageUp ? -1 : 1) * (shift ? 12 : 1);
      final month = DateTime(_focusedDate.year, _focusedDate.month + offset);
      next = DateTime(
        month.year,
        month.month,
        _focusedDate.day.clamp(
          1,
          DateUtils.getDaysInMonth(month.year, month.month),
        ),
      );
    } else if (key == LogicalKeyboardKey.home) {
      next = DateTime(_focusedDate.year, _focusedDate.month);
    } else if (key == LogicalKeyboardKey.end) {
      next = DateTime(
        _focusedDate.year,
        _focusedDate.month,
        DateUtils.getDaysInMonth(_focusedDate.year, _focusedDate.month),
      );
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space) {
      if (_available(_focusedDate)) widget.onChanged(_focusedDate);
      return KeyEventResult.handled;
    }
    if (next == null) return KeyEventResult.ignored;
    setState(() {
      _focusedDate = _clamp(next!);
      _visibleMonth = DateTime(_focusedDate.year, _focusedDate.month);
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final firstDay = localizations.firstDayOfWeekIndex;
    final dayCount = DateUtils.getDaysInMonth(
      _visibleMonth.year,
      _visibleMonth.month,
    );
    final leading =
        (DateTime(_visibleMonth.year, _visibleMonth.month).weekday % 7 -
            firstDay +
            7) %
        7;
    final rows = ((leading + dayCount) / 7).ceil();
    final canGoBack = _visibleMonth.isAfter(
      DateTime(_first.year, _first.month),
    );
    final canGoForward = _visibleMonth.isBefore(
      DateTime(_last.year, _last.month),
    );

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _onKeyEvent,
      child: CustomPaint(
        foregroundPainter:
            (Theme.of(context)
                        .extension<AppSemanticTokens>()
                        ?.showcaseEffects ??
                    false) &&
                !MediaQuery.highContrastOf(context)
            ? DirectionalRimPainter(
                accent: Color.lerp(colors.primary, colors.secondary, .32)!,
                radius: 20,
                strength: .63,
              )
            : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      localizations.formatMonthYear(_visibleMonth),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                      semanticsLabel: localizations.formatMonthYear(
                        _visibleMonth,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: canGoBack ? () => _showMonth(-1) : null,
                    icon: const Icon(Icons.chevron_left, size: 16),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: canGoForward ? () => _showMonth(1) : null,
                    icon: const Icon(Icons.chevron_right, size: 16),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: List.generate(7, (index) {
                  final weekday = (firstDay + index) % 7;
                  return Expanded(
                    child: SizedBox(
                      height: 36,
                      child: Center(
                        child: Text(
                          localizations.narrowWeekdays[weekday],
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              for (var row = 0; row < rows; row++)
                Row(
                  children: List.generate(7, (column) {
                    final day = row * 7 + column - leading + 1;
                    return Expanded(
                      child: day < 1 || day > dayCount
                          ? const SizedBox(height: 48)
                          : _dayCell(
                              context,
                              DateTime(
                                _visibleMonth.year,
                                _visibleMonth.month,
                                day,
                              ),
                            ),
                    );
                  }),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dayCell(BuildContext context, DateTime date) {
    final colors = Theme.of(context).colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final selected = DateUtils.isSameDay(date, widget.value);
    final today = DateUtils.isSameDay(date, DateTime.now());
    final available = _available(date);
    final unavailable = widget.isDateUnavailable?.call(date) ?? false;
    final focused =
        _focusNode.hasFocus && DateUtils.isSameDay(date, _focusedDate);
    final foreground = selected ? colors.onPrimary : colors.onSurface;

    return Semantics(
      label: today
          ? 'Today, ${localizations.formatFullDate(date)}'
          : localizations.formatFullDate(date),
      button: true,
      selected: selected,
      enabled: available,
      child: InkWell(
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(24),
        onTap: available
            ? () {
                _focusNode.requestFocus();
                setState(() => _focusedDate = date);
                widget.onChanged(date);
              }
            : null,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: selected ? colors.primary : null,
                border: focused
                    ? Border.all(color: colors.primary, width: 2)
                    : null,
                borderRadius: BorderRadius.circular(19),
              ),
              child: ExcludeSemantics(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      '${date.day}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: available
                            ? foreground
                            : colors.onSurface.withValues(alpha: 0.38),
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        decoration: unavailable
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (today)
                      Positioned(
                        bottom: 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: selected ? colors.onPrimary : colors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 4),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
