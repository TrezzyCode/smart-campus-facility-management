import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../data/campus_service_repository.dart';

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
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
          _AnnouncementCard(announcement: _announcements[index]),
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
}

class StudentAnnouncementHomePanel extends ConsumerStatefulWidget {
  const StudentAnnouncementHomePanel({super.key});

  @override
  ConsumerState<StudentAnnouncementHomePanel> createState() =>
      _StudentAnnouncementHomePanelState();
}

class _StudentAnnouncementHomePanelState
    extends ConsumerState<StudentAnnouncementHomePanel> {
  List<CampusAnnouncement> _unread = const [];
  bool _presented = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    if (_unread.isEmpty) return const SizedBox.shrink();
    final announcement = _unread.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppPrimitives.space5),
      child: _AnnouncementCard(
        announcement: announcement,
        unreadCount: _unread.length,
        onTap: () => _showAnnouncement(announcement),
      ),
    );
  }

  Future<void> _load() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    try {
      final values = await repository.unreadAnnouncements();
      if (!mounted) return;
      setState(() => _unread = values);
      if (values.isNotEmpty && !_presented) {
        _presented = true;
        await _showAnnouncement(values.first);
      }
    } on CampusServiceFailure {
      // The service card remains available after Migration 5 is installed.
    }
  }

  Future<void> _showAnnouncement(CampusAnnouncement announcement) async {
    if (!mounted) return;
    final colors = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: CircleAvatar(
          backgroundColor: announcement.isImportant
              ? colors.errorContainer
              : colors.primaryContainer,
          child: Icon(
            Icons.campaign_rounded,
            color: announcement.isImportant
                ? colors.onErrorContainer
                : colors.onPrimaryContainer,
          ),
        ),
        title: Text(announcement.title, textAlign: TextAlign.center),
        content: SingleChildScrollView(child: Text(announcement.message)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
    final repository = ref.read(campusServiceRepositoryProvider);
    try {
      await repository?.markAnnouncementRead(announcement.id);
    } on CampusServiceFailure {
      return;
    }
    if (!mounted) return;
    setState(() {
      _unread = _unread.where((item) => item.id != announcement.id).toList();
    });
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.announcement,
    this.unreadCount,
    this.onTap,
  });

  final CampusAnnouncement announcement;
  final int? unreadCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = announcement.priority == 'urgent'
        ? colors.error
        : colors.primary;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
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
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (unreadCount != null)
                          Badge(label: Text('$unreadCount')),
                      ],
                    ),
                    const SizedBox(height: AppPrimitives.space1),
                    Text(
                      announcement.message,
                      maxLines: onTap == null ? 4 : 2,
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

