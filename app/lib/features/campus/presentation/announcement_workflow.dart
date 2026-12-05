import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/card_tilt_surface.dart';
import '../data/campus_service_repository.dart';

Future<void> _openAnnouncementDetails(
  BuildContext context,
  CampusAnnouncement announcement,
) async {
  final reduceMotion = MediaQuery.of(context).disableAnimations;
  await showGeneralDialog<void>(
    context: context,
    barrierLabel: 'Campus announcement',
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.58),
    transitionDuration: reduceMotion
        ? const Duration(milliseconds: 100)
        : const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, _, _) => _AnnouncementModal(
      announcement: announcement,
      onDone: () => Navigator.of(dialogContext).pop(),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: reduceMotion
            ? child
            : ScaleTransition(
                scale: Tween<double>(begin: 0.965, end: 1).animate(curved),
                child: child,
              ),
      );
    },
  );
}

class CampusAnnouncementsWorkflow extends ConsumerStatefulWidget {
  const CampusAnnouncementsWorkflow({super.key, required this.isStaff});

  final bool isStaff;

  @override
  ConsumerState<CampusAnnouncementsWorkflow> createState() =>
      _CampusAnnouncementsWorkflowState();
}

class _CampusAnnouncementsWorkflowState
    extends ConsumerState<CampusAnnouncementsWorkflow> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  String _priority = 'important';
  bool _loading = true;
  bool _publishing = false;
  String? _error;
  List<CampusAnnouncement> _announcements = const [];
  StreamSubscription<List<CampusAnnouncement>>? _announcementSubscription;
  bool _editorOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _watchAnnouncements();
  }

  @override
  void dispose() {
    _announcementSubscription?.cancel();
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.isStaff) ...[
        Text(
          'Publish an announcement',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: AppPrimitives.space2),
        Text(
          'Important messages appear on the Student homepage.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppPrimitives.space4),
        TextField(
          controller: _title,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Announcement title',
            prefixIcon: Icon(Icons.campaign_outlined),
          ),
        ),
        const SizedBox(height: AppPrimitives.space2),
        TextField(
          controller: _message,
          minLines: 3,
          maxLines: 6,
          maxLength: 1200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Message',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: AppPrimitives.space2),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'normal', label: Text('Normal')),
            ButtonSegment(value: 'important', label: Text('Important')),
            ButtonSegment(value: 'urgent', label: Text('Urgent')),
          ],
          selected: {_priority},
          onSelectionChanged: _publishing
              ? null
              : (value) => setState(() => _priority = value.first),
        ),
        const SizedBox(height: AppPrimitives.space4),
        FilledButton.icon(
          onPressed: _publishing ? null : _publish,
          icon: const Icon(Icons.send_rounded),
          label: Text(_publishing ? 'Publishing…' : 'Publish announcement'),
        ),
        const SizedBox(height: AppPrimitives.space6),
      ],
      Row(
        children: [
          Expanded(
            child: Text(
              widget.isStaff ? 'Published messages' : 'Campus announcements',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            tooltip: 'Refresh announcements',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      const SizedBox(height: AppPrimitives.space3),
      if (_loading)
        const Center(child: CircularProgressIndicator.adaptive())
      else if (_error != null)
        _AnnouncementEmpty(icon: Icons.cloud_off_outlined, text: _error!)
      else if (_announcements.isEmpty)
        const _AnnouncementEmpty(
          icon: Icons.notifications_none_rounded,
          text: 'No campus announcements yet.',
        )
      else
        for (var index = 0; index < _announcements.length; index++) ...[
          _AnnouncementCard(
            announcement: _announcements[index],
            onOpen: () async {
              await _openAnnouncementDetails(context, _announcements[index]);
              if (mounted) await _load();
            },
            onEdit: widget.isStaff
                ? () => _editAnnouncement(_announcements[index])
                : null,
            onDelete: widget.isStaff
                ? () => _deleteAnnouncement(_announcements[index])
                : null,
          ),
          if (index != _announcements.length - 1)
            const SizedBox(height: AppPrimitives.space3),
        ],
    ],
  );

  Future<void> _load() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await repository.announcements();
      if (!mounted) return;
      setState(() {
        _announcements = values;
        _loading = false;
      });
    } on CampusServiceFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  void _watchAnnouncements() {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    _announcementSubscription = repository.watchAnnouncements().listen(
      (values) {
        if (!mounted) return;
        setState(() {
          _announcements = values;
          _loading = false;
          _error = null;
        });
      },
      onError: (_) {
        // The initial REST load remains available if Realtime is interrupted.
      },
    );
  }

  Future<void> _publish() async {
    if (_title.text.trim().length < 3 || _message.text.trim().length < 3) {
      setState(() => _error = 'Enter a title and message before publishing.');
      return;
    }
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _publishing = true;
      _error = null;
    });
    try {
      await repository.publishAnnouncement(
        title: _title.text,
        message: _message.text,
        priority: _priority,
      );
      _title.clear();
      _message.clear();
      if (!mounted) return;
      setState(() => _publishing = false);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Announcement published.')),
        );
      }
    } on CampusServiceFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _publishing = false;
        _error = error.message;
      });
    }
  }

  Future<void> _editAnnouncement(CampusAnnouncement announcement) async {
    if (_editorOpen) return;
    _editorOpen = true;
    ({String title, String message, String priority})? result;
    try {
      result =
          await showModalBottomSheet<
            ({String title, String message, String priority})
          >(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => _EditAnnouncementSheet(announcement: announcement),
          );
    } finally {
      _editorOpen = false;
    }
    if (result == null || !mounted) return;
    final repository = ref.read(campusServiceRepositoryProvider);
    try {
      await repository?.updateAnnouncement(
        id: announcement.id,
        title: result.title,
        message: result.message,
        priority: result.priority,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Announcement updated for everyone.')),
        );
      }
    } on CampusServiceFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _deleteAnnouncement(CampusAnnouncement announcement) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete announcement?'),
        content: Text(
          '“${announcement.title}” will be removed from every student device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final repository = ref.read(campusServiceRepositoryProvider);
    try {
      await repository?.deleteAnnouncement(announcement.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Announcement deleted for everyone.')),
        );
      }
    } on CampusServiceFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _EditAnnouncementSheet extends StatefulWidget {
  const _EditAnnouncementSheet({required this.announcement});

  final CampusAnnouncement announcement;

  @override
  State<_EditAnnouncementSheet> createState() => _EditAnnouncementSheetState();
}

class _EditAnnouncementSheetState extends State<_EditAnnouncementSheet> {
  late final TextEditingController _title;
  late final TextEditingController _message;
  late String _priority;
  String? _validationMessage;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.announcement.title);
    _message = TextEditingController(text: widget.announcement.message);
    _priority = widget.announcement.priority;
  }

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      8,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Edit announcement',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _title,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _message,
            minLines: 3,
            maxLines: 6,
            maxLength: 1200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Message'),
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'normal', label: Text('Normal')),
              ButtonSegment(value: 'important', label: Text('Important')),
              ButtonSegment(value: 'urgent', label: Text('Urgent')),
            ],
            selected: {_priority},
            onSelectionChanged: (value) => setState(() {
              _priority = value.first;
              _validationMessage = null;
            }),
          ),
          if (_validationMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _validationMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _submit,
              child: const Text('Save changes'),
            ),
          ),
        ],
      ),
    ),
  );

  void _submit() {
    if (_title.text.trim().length < 3 || _message.text.trim().length < 3) {
      setState(() {
        _validationMessage = 'Enter a valid title and message.';
      });
      return;
    }
    Navigator.of(context)
        .pop((title: _title.text, message: _message.text, priority: _priority));
  }
}

class StudentCampusHero extends ConsumerStatefulWidget {
  const StudentCampusHero({super.key, required this.profileName});

  final String profileName;

  @override
  ConsumerState<StudentCampusHero> createState() => _StudentCampusHeroState();
}

class _StudentCampusHeroState extends ConsumerState<StudentCampusHero> {
  List<CampusAnnouncement> _unread = const [];
  CampusAnnouncement? _latest;
  final Set<String> _presentedVersions = {};
  StreamSubscription<List<CampusAnnouncement>>? _announcementSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _watchAnnouncements();
  }

  @override
  void dispose() {
    _announcementSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final announcement = _latest;
    final isAnnouncement = announcement != null;
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final signature = context.appTokens.signature;
    final showcase = context.appTokens.showcaseEffects;
    final greetingName = widget.profileName.trim().isEmpty
        ? 'Student'
        : widget.profileName.trim();
    return Semantics(
      button: isAnnouncement,
      label: isAnnouncement
          ? 'Campus announcement: ${announcement.title}'
          : 'Greeting for $greetingName',
      child: GlassSurface(
        radius: 28,
        gradient: showcase
            ? AppShowcaseMaterial.heroGradient(
                colors,
                Theme.of(context).brightness,
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: signature
                    ? [
                        const Color(0xE608080A),
                        colors.primary.withValues(alpha: 0.36),
                        const Color(0xC9121215),
                      ]
                    : dark
                    ? const [
                        Color(0xFF081422),
                        Color(0xFF183652),
                        Color(0xFF4D6F91),
                      ]
                    : const [
                        Color(0xFF10233A),
                        Color(0xFF4E7098),
                        Color(0xFF95BCE9),
                      ],
              ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: isAnnouncement
                ? () => _showAnnouncement(announcement)
                : null,
            borderRadius: BorderRadius.circular(28),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Stack(
                children: [
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Icon(
                      isAnnouncement
                          ? Icons.campaign_rounded
                          : Icons.wb_sunny_outlined,
                      color: Colors.white.withValues(alpha: 0.22),
                      size: 34,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                isAnnouncement
                                    ? '${announcement.priority.toUpperCase()} CAMPUS UPDATE'
                                    : 'UNISERVE',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Colors.white70,
                                      letterSpacing: 1.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ),
                            if (_unread.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.17),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${_unread.length} NEW',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          isAnnouncement
                              ? announcement.title
                              : 'Hi $greetingName,\nhave a nice day at campus!',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                height: 1.12,
                                letterSpacing: -0.5,
                              ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          isAnnouncement ? announcement.message : 'Your bookings, schedule, and campus services are ready.',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Colors.white.withValues(alpha: 0.86),
                                height: 1.45,
                              ),
                        ),
                        if (isAnnouncement) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Icon(
                                Icons.touch_app_outlined,
                                color: Colors.white70,
                                size: 17,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                'Tap to read the full announcement',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _load() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    try {
      final values = await Future.wait([
        repository.unreadAnnouncements(),
        repository.announcements(),
      ]);
      if (!mounted) return;
      final unread = values[0];
      final all = values[1];
      setState(() {
        _unread = unread;
        _latest = unread.isNotEmpty ? unread.first : all.firstOrNull;
      });
      if (unread.isNotEmpty) {
        final first = unread.first;
        final version = '${first.id}:${first.updatedAt.toIso8601String()}';
        if (_presentedVersions.add(version)) {
          await _showAnnouncement(first);
        }
      }
    } on CampusServiceFailure {
      // The service card remains available after Migration 5 is installed.
    }
  }

  void _watchAnnouncements() {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    _announcementSubscription = repository.watchAnnouncements().listen(
      (_) => _load(),
      onError: (_) {
        // REST loading remains the fallback when Realtime is unavailable.
      },
    );
  }

  Future<void> _showAnnouncement(CampusAnnouncement announcement) async {
    if (!mounted) return;
    await _openAnnouncementDetails(context, announcement);
    if (!mounted) return;
    final repository = ref.read(campusServiceRepositoryProvider);
    try {
      final unread = await repository?.unreadAnnouncements();
      if (!mounted) return;
      setState(() {
        if (unread != null) _unread = unread;
      });
    } on CampusServiceFailure {
      return;
    }
  }
}

class _AnnouncementModal extends ConsumerStatefulWidget {
  const _AnnouncementModal({required this.announcement, required this.onDone});

  final CampusAnnouncement announcement;
  final VoidCallback onDone;

  @override
  ConsumerState<_AnnouncementModal> createState() => _AnnouncementModalState();
}

class _AnnouncementModalState extends ConsumerState<_AnnouncementModal> {
  bool _saving = true;
  bool _versionChanged = false;
  String? _readError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  Future<void> _markRead() async {
    if (!mounted) return;
    setState(() {
      _saving = true;
      _readError = null;
      _versionChanged = false;
    });
    try {
      final repository = ref.read(campusServiceRepositoryProvider);
      if (repository == null) {
        throw const CampusServiceFailure(
          'Sign in to mark this announcement as read.',
        );
      }
      await repository
          .markAnnouncementRead(
            widget.announcement.id,
            expectedVersion: widget.announcement.updatedAt,
          )
          .timeout(const Duration(seconds: 12));
    } catch (error) {
      if (mounted) {
        setState(() {
          _versionChanged = error is AnnouncementVersionChanged;
          _readError = _versionChanged
              ? (error as AnnouncementVersionChanged).message
              : 'Could not save read status. Try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final announcement = widget.announcement;
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final urgent = announcement.priority == 'urgent';
    final accent = urgent ? colors.error : colors.primary;
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 620),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Material(
                  color: colors.surface.withValues(alpha: dark ? 0.92 : 0.90),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: 0.62),
                      ),
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark ? 0.44 : 0.18,
                          ),
                          blurRadius: 42,
                          offset: const Offset(0, 18),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Icon(
                                  Icons.campaign_rounded,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'CAMPUS ANNOUNCEMENT',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                            letterSpacing: 1.25,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        announcement.priority.toUpperCase(),
                                        style: TextStyle(
                                          color: accent,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          Text(
                            announcement.title,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                  letterSpacing: -0.4,
                                ),
                          ),
                          const SizedBox(height: 12),
                          Flexible(
                            child: SingleChildScrollView(
                              child: Text(
                                announcement.message,
                                style: Theme.of(context).textTheme.bodyLarge
                                    ?.copyWith(
                                      color: colors.onSurfaceVariant,
                                      height: 1.55,
                                    ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Published ${_announcementDate(announcement.publishedAt)}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            height: 52,
                            child: FilledButton(
                              onPressed: _saving
                                  ? null
                                  : _versionChanged
                                  ? widget.onDone
                                  : _readError != null
                                  ? _markRead
                                  : widget.onDone,
                              child: Text(
                                _saving
                                    ? 'Saving read status…'
                                    : _versionChanged
                                    ? 'Close and refresh'
                                    : _readError != null
                                    ? 'Try again'
                                    : 'Done',
                              ),
                            ),
                          ),
                          if (_readError != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _readError!,
                              style: TextStyle(color: colors.error),
                            ),
                            if (!_versionChanged)
                              TextButton(
                                onPressed: widget.onDone,
                                child: const Text('Close'),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.announcement,
    required this.onOpen,
    this.onEdit,
    this.onDelete,
  });

  final CampusAnnouncement announcement;
  final VoidCallback onOpen;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = announcement.priority == 'urgent'
        ? colors.error
        : colors.primary;
    return CardTiltSurface(
      radius: 20,
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(AppPrimitives.space4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: accent.withValues(alpha: 0.12),
                  child: Icon(Icons.campaign_outlined, color: accent),
                ),
                const SizedBox(width: AppPrimitives.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              announcement.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (onEdit != null || onDelete != null)
                            PopupMenuButton<String>(
                              tooltip: 'Manage announcement',
                              onSelected: (value) {
                                if (value == 'edit') onEdit?.call();
                                if (value == 'delete') onDelete?.call();
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(Icons.edit_outlined),
                                    title: Text('Edit'),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(
                                      Icons.delete_outline_rounded,
                                      color: colors.error,
                                    ),
                                    title: Text(
                                      'Delete',
                                      style: TextStyle(color: colors.error),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: AppPrimitives.space1),
                      Text(
                        announcement.message,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: AppPrimitives.space2),
                      Text(
                        '${announcement.priority.toUpperCase()} · ${_announcementDate(announcement.publishedAt)}',
                        style: TextStyle(
                          color: accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnnouncementEmpty extends StatelessWidget {
  const _AnnouncementEmpty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppPrimitives.space6),
      child: Column(
        children: [
          Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: AppPrimitives.space2),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

String _announcementDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/'
    '${value.month.toString().padLeft(2, '0')}/${value.year}';
