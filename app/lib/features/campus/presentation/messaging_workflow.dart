import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/theme/uni_tokens.dart';
import '../../../core/widgets/ink_paper.dart';

import '../../../core/theme/uni_icons.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/glass_action_sheet.dart';
import '../../../core/widgets/edge_refresh.dart';
import '../../../core/widgets/directional_rim.dart';
import '../../../core/widgets/spring_pressable.dart';
import '../../authentication/domain/campus_profile.dart';
import '../data/messaging_repository.dart';
import 'chat_contact_picker.dart';

enum _MessageSection { community, privateChat }

Future<void> showCampusMessagingSheet({
  required BuildContext context,
  required CampusProfile profile,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: 0.38),
  builder: (sheetContext) {
    final colors = Theme.of(sheetContext).colorScheme;
    final dark = Theme.of(sheetContext).brightness == Brightness.dark;
    final compactHeight = MediaQuery.sizeOf(sheetContext).height < 520;
    return FractionallySizedBox(
      heightFactor: compactHeight ? 1 : 0.92,
      child: Padding(
        padding: compactHeight
            ? EdgeInsets.fromLTRB(4, 0, 4, 4)
            : EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(compactHeight ? 22 : 32),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: dark ? 0.86 : 0.9),
                border: Border.all(
                  color: Colors.white.withValues(alpha: dark ? 0.12 : 0.62),
                ),
                borderRadius: BorderRadius.circular(compactHeight ? 22 : 32),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.38 : 0.16),
                    blurRadius: 36,
                    offset: Offset(0, 14),
                  ),
                ],
              ),
              child: CustomPaint(
                foregroundPainter:
                    (Theme.of(sheetContext)
                                .extension<AppSemanticTokens>()
                                ?.showcaseEffects ??
                            false) &&
                        !MediaQuery.highContrastOf(sheetContext)
                    ? DirectionalRimPainter(
                        accent: Color.lerp(
                          colors.primary,
                          colors.secondary,
                          .32,
                        )!,
                        radius: compactHeight ? 22 : 32,
                        strength: .8,
                      )
                    : null,
                child: Column(
                  children: [
                    if (!compactHeight) ...[
                      SizedBox(height: 9),
                      Container(
                        width: 38,
                        height: 5,
                        decoration: BoxDecoration(
                          color: colors.onSurfaceVariant.withValues(
                            alpha: 0.34,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ],
                    Padding(
                      padding: compactHeight
                          ? EdgeInsets.fromLTRB(14, 4, 6, 2)
                          : EdgeInsets.fromLTRB(18, 12, 10, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Messages',
                              style:
                                  (compactHeight
                                          ? Theme.of(sheetContext)
                                                .textTheme
                                                .titleMedium
                                          : Theme.of(sheetContext)
                                                .textTheme
                                                .titleLarge)
                                      ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          SpringPressable(
                            child: IconButton(
                              tooltip: 'Close messages',
                              onPressed: () => Navigator.of(sheetContext).pop(),
                              icon: Icon(Icons.close_rounded),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: AnimatedPadding(
                        duration: Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: EdgeInsets.fromLTRB(
                          compactHeight ? 10 : 16,
                          0,
                          compactHeight ? 10 : 16,
                          (compactHeight ? 2 : 8) +
                              MediaQuery.viewInsetsOf(sheetContext).bottom,
                        ),
                        child: CampusMessagingWorkflow(profile: profile),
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
  },
);

class CampusMessagingWorkflow extends ConsumerStatefulWidget {
  const CampusMessagingWorkflow({
    super.key,
    required this.profile,
    this.active = true,
  });
  final CampusProfile profile;
  final bool active;

  @override
  ConsumerState<CampusMessagingWorkflow> createState() =>
      _CampusMessagingWorkflowState();
}

class _CampusMessagingWorkflowState
    extends ConsumerState<CampusMessagingWorkflow>
    with WidgetsBindingObserver {
  final _composer = TextEditingController();
  _MessageSection _section = _MessageSection.community;
  List<ChatContact> _contacts = [];
  List<AiReviewDraft> _aiReviews = [];
  ChatContact? _contact;
  String? _conversationId;
  String? _conversationSubject;
  TypingSession? _typingSession;
  StreamSubscription<String?>? _typingSubscription;
  StreamSubscription<List<AppNotification>>? _notificationSubscription;
  List<AppNotification> _latestNotifications = [];
  final Set<String> _pendingReadIds = {};
  Set<String> _loadedMessageIds = {};
  bool _contactsInFlight = false;
  bool _contactsReloadRequested = false;
  String? _unreadDirectSignature;
  int _avatarRefreshEpoch = 0;
  bool _appActive = true;
  Timer? _typingStopTimer;
  String? _remoteTypingName;
  bool _typingSent = false;
  bool _loadingContacts = false;
  bool _loadingAiReviews = false;
  bool _sending = false;
  bool _refreshingMessages = false;
  String? _error;

  bool get _isStudent => widget.profile.role == CampusAccountRole.student;
  bool get _isStaff => widget.profile.role == CampusAccountRole.staff;
  bool get _isAdmin => widget.profile.role == CampusAccountRole.admin;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_isStaff) _section = _MessageSection.privateChat;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notificationSubscription = ref
          .read(messagingRepositoryProvider)
          ?.notifications()
          .listen(_onNotifications);
      if (!_isAdmin) _loadContacts();
      if (_isStaff) _loadAiReviews();
      if (_section == _MessageSection.community) {
        _openTypingChannel('community');
        _markVisibleNotifications();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSubscription?.cancel();
    _typingStopTimer?.cancel();
    _typingSubscription?.cancel();
    _typingSession?.dispose();
    _composer.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CampusMessagingWorkflow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _markVisibleNotifications();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (_appActive) _markVisibleNotifications();
  }

  void _onNotifications(List<AppNotification> notifications) {
    if (!mounted) return;
    _latestNotifications = notifications;
    if (mounted) {
      setState(() {}); // Reflect unread tab dots from the existing stream.
    }
    _pendingReadIds.removeWhere(
      (id) => !notifications.any((item) => item.id == id && !item.isRead),
    );
    final unreadDirectIds =
        notifications
            .where((item) => item.kind == 'direct_message' && !item.isRead)
            .map((item) => item.id)
            .toList()
          ..sort();
    final signature = unreadDirectIds.join('|');
    if (signature != _unreadDirectSignature) {
      _unreadDirectSignature = signature;
      if (!_isAdmin) {
        unawaited(_loadContacts(silent: true));
      }
    }
    _markVisibleNotifications();
  }

  void _markVisibleNotifications() {
    if (!mounted ||
        !widget.active ||
        !_appActive ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final kind = _section == _MessageSection.community
        ? 'community_message'
        : 'direct_message';
    final conversationId = _section == _MessageSection.community
        ? null
        : _conversationId;
    if (kind == 'direct_message' && conversationId == null) return;
    final visible = _latestNotifications.where(
      (item) =>
          !item.isRead &&
          _loadedMessageIds.contains(item.entityId) &&
          item.kind == kind &&
          (conversationId == null || item.conversationId == conversationId),
    );
    final fresh = visible.where((item) => !_pendingReadIds.contains(item.id));
    if (fresh.isEmpty) return;
    final ids = fresh.map((item) => item.id).toSet();
    _pendingReadIds.addAll(ids);
    unawaited(_markVisibleRead(kind, conversationId, ids));
  }

  Future<void> _refreshMessages() async {
    if (_refreshingMessages) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    _refreshingMessages = true;
    try {
      await repository.refreshNotifications();
      await _loadContacts(silent: true);
      if (_isStaff) await _loadAiReviews();
      if (_section == _MessageSection.community) {
        await repository.communityMessages().first.timeout(
          Duration(seconds: 12),
        );
      } else if (_conversationId != null) {
        final conversationId = _conversationId!;
        final open = await repository.isConversationOpen(conversationId);
        if (!mounted || _conversationId != conversationId) return;
        if (!open) {
          await _closeTypingChannel();
          if (!mounted || _conversationId != conversationId) return;
          setState(() {
            _conversationId = null;
            _conversationSubject = null;
            _remoteTypingName = null;
            _composer.clear();
          });
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(
                'This topic was resolved. Start a new topic to continue.',
              ),
            ),
          );
          return;
        }
        await repository
            .directMessages(conversationId)
            .first
            .timeout(Duration(seconds: 12));
      }
      if (mounted) setState(() => _avatarRefreshEpoch++);
    } finally {
      _refreshingMessages = false;
    }
  }

  Future<void> _refreshMessagesFromButton() async {
    try {
      await _refreshMessages();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Could not refresh. Try again.')),
        );
      }
    }
  }

  Future<void> _markVisibleRead(
    String kind,
    String? conversationId,
    Set<String> ids,
  ) async {
    try {
      await ref
          .read(messagingRepositoryProvider)
          ?.markVisibleNotificationsRead(ids);
    } catch (_) {
      _pendingReadIds.removeAll(ids);
    }
  }

  void _messagesRendered(List<ChatMessage> messages) {
    if (!mounted) return;
    _loadedMessageIds = messages.map((message) => message.id).toSet();
    _markVisibleNotifications();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(messagingRepositoryProvider);
    if (repository == null) {
      return _ChatEmpty('Supabase is not configured for this run.');
    }
    final compactHeight = MediaQuery.sizeOf(context).height < 520;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isStudent)
            if (UniTokens.isActive(context))
              UniSegmented<_MessageSection>(
                unread: {
                  if (_latestNotifications.any(
                    (n) => !n.isRead && n.kind == 'community_message',
                  ))
                    _MessageSection.community,
                  if (_latestNotifications.any(
                    (n) => !n.isRead && n.kind == 'direct_message',
                  ))
                    _MessageSection.privateChat,
                },
                values: [
                  _MessageSection.community,
                  _MessageSection.privateChat,
                ],
                labels: ['Community', 'Staff chat'],
                selected: _section,
                onSelected: _changeSection,
              )
            else
              SegmentedButton<_MessageSection>(
                style: SegmentedButton.styleFrom(
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerLow,
                  foregroundColor: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant,
                  selectedBackgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  selectedForegroundColor: Theme.of(context)
                      .colorScheme
                      .onPrimaryContainer,
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  textStyle: Theme.of(context).textTheme.labelLarge,
                ),
                segments: [
                  ButtonSegment(
                    value: _MessageSection.community,
                    icon: Icon(Icons.groups_outlined),
                    label: Text('Community'),
                  ),
                  ButtonSegment(
                    value: _MessageSection.privateChat,
                    icon: Icon(Icons.support_agent_outlined),
                    label: Text('Staff chat'),
                  ),
                ],
                selected: {_section},
                onSelectionChanged: (value) => _changeSection(value.first),
              ),
          if (_isAdmin && !compactHeight)
            _ChatHeading(
              title: 'Student community moderation',
              subtitle: 'Edit or remove community content when required.',
              icon: Icons.admin_panel_settings_outlined,
            ),
          if (_isStaff && !compactHeight)
            _ChatHeading(
              title: 'Chat with student',
              subtitle: 'Choose a student for a private conversation.',
              icon: Icons.forum_outlined,
            ),
          if (_isStaff && !compactHeight) ...[
            SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _loadingAiReviews ? null : _showAiReviewQueue,
              icon: _loadingAiReviews
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    )
                  : Icon(Icons.auto_awesome_outlined),
              label: Text(
                _aiReviews.isEmpty
                    ? 'AI review queue'
                    : 'AI review queue · ${_aiReviews.length}',
              ),
            ),
          ],
          SizedBox(height: compactHeight ? 4 : 12),
          if (_section == _MessageSection.privateChat) ...[
            if (_loadingContacts)
              LinearProgressIndicator()
            else if (_contacts.isEmpty)
              _ChatEmpty('No available accounts for private chat.')
            else if (compactHeight)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: _contactPicker(compact: true)),
                  if (_isStaff) ...[
                    SizedBox(width: 4),
                    Badge(
                      isLabelVisible: _aiReviews.isNotEmpty,
                      label: Text('${_aiReviews.length}'),
                      child: IconButton(
                        tooltip: 'AI review queue',
                        onPressed: _loadingAiReviews
                            ? null
                            : _showAiReviewQueue,
                        icon: Icon(Icons.auto_awesome_outlined),
                      ),
                    ),
                  ],
                  SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Start a new topic',
                    onPressed: _contact == null ? null : _startNewTopic,
                    icon: Icon(Icons.add_comment_outlined),
                  ),
                  if (_conversationId != null) ...[
                    SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Resolve conversation',
                      onPressed: _resolveConversation,
                      icon: Icon(Icons.check_circle_outline_rounded),
                    ),
                  ],
                ],
              )
            else
              _contactPicker(compact: false),
            if (_contact != null && !compactHeight) ...[
              SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _startNewTopic,
                      icon: Icon(Icons.add_comment_outlined),
                      label: Text('New topic'),
                    ),
                  ),
                  if (_conversationId != null)
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _resolveConversation,
                        icon: Icon(Icons.check_circle_outline_rounded),
                        label: Text('Resolve'),
                      ),
                    ),
                ],
              ),
            ],
            SizedBox(height: compactHeight ? 4 : 10),
          ],
          if (_section == _MessageSection.privateChat &&
              _conversationId != null)
            _ConversationTopicLabel(
              subject: _conversationSubject ?? 'Campus support',
              onRefresh: () => unawaited(_refreshMessagesFromButton()),
            ),
          Expanded(
            child: CampusEdgeRefresh(
              onRefresh: _refreshMessages,
              child: _section == _MessageSection.community
                  ? _MessageList(
                      key: ValueKey('community-$_avatarRefreshEpoch'),
                      stream: repository.communityMessages(),
                      repository: repository,
                      currentUserId: repository.currentUserId,
                      active: widget.active,
                      onMessagesRendered: _messagesRendered,
                      canModerate: _isAdmin,
                      onActions: _messageActions,
                      direct: false,
                      reactions: repository.reactions(),
                    )
                  : _conversationId == null
                  ? _ScrollableChatEmpty(
                      _contact == null
                          ? 'Choose an account to open the private chat.'
                          : 'Start a new topic to continue this chat.',
                    )
                  : _MessageList(
                      key: ValueKey(
                        'direct-$_conversationId-$_avatarRefreshEpoch',
                      ),
                      stream: repository.directMessages(_conversationId!),
                      repository: repository,
                      currentUserId: repository.currentUserId,
                      active: widget.active,
                      onMessagesRendered: _messagesRendered,
                      canModerate: false,
                      onActions: _messageActions,
                      direct: true,
                      reactions: repository.reactions(
                        conversationId: _conversationId!,
                      ),
                    ),
            ),
          ),
          TypingIndicator(name: _remoteTypingName),
          if ((_section == _MessageSection.community &&
                  (_isStudent || _isAdmin)) ||
              (_section == _MessageSection.privateChat &&
                  _conversationId != null))
            LiquidChatComposer(
              controller: _composer,
              sending: _sending,
              hint: _section == _MessageSection.community
                  ? 'Message the student community'
                  : 'Write a private message',
              onChanged: _onComposerChanged,
              onAddAttachment: () => _attachmentActions(repository),
              onSend: () => _section == _MessageSection.community
                  ? _sendCommunity(repository)
                  : _sendDirect(repository),
            ),
          if (_error != null)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  Widget _contactPicker({required bool compact}) {
    final repository = ref.read(messagingRepositoryProvider);
    return ChatContactPicker(
      contacts: _contacts,
      selected: _contacts.any((contact) => contact.id == _contact?.id)
          ? _contact
          : null,
      label: _isStudent ? 'Select staff account' : 'Select student',
      avatarUrl: (path) => repository?.avatarUrl(path),
      onSelected: _openContact,
      compact: compact,
    );
  }

  Future<void> _changeSection(_MessageSection section) async {
    setState(() {
      _section = section;
      _loadedMessageIds = {};
      _composer.clear();
      _error = null;
      _remoteTypingName = null;
    });
    if (section == _MessageSection.community) {
      await _openTypingChannel('community');
      _markVisibleNotifications();
    } else if (_conversationId != null) {
      await _openTypingChannel('direct:$_conversationId');
      _markVisibleNotifications();
    } else {
      await _closeTypingChannel();
    }
    _markVisibleNotifications();
  }

  Future<void> _loadContacts({bool silent = false}) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    if (_contactsInFlight) {
      _contactsReloadRequested = true;
      return;
    }
    _contactsInFlight = true;
    if (!silent) {
      setState(() {
        _loadingContacts = true;
        _error = null;
      });
    }
    try {
      final contacts = await repository.contacts().timeout(
        const Duration(seconds: 12),
      );
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _loadingContacts = false;
        if (_contact != null) {
          for (final item in contacts) {
            if (item.id == _contact!.id) {
              _contact = item;
              break;
            }
          }
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingContacts = false;
          if (!silent) {
            _error = error is MessagingFailure
                ? error.message
                : 'Could not load contacts. Try again.';
          }
        });
      }
    } finally {
      _contactsInFlight = false;
      if (_contactsReloadRequested && mounted) {
        _contactsReloadRequested = false;
        unawaited(_loadContacts(silent: true));
      }
    }
  }

  Future<void> _loadAiReviews() async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null || !_isStaff) return;
    if (mounted) setState(() => _loadingAiReviews = true);
    try {
      final reviews = await repository.pendingAiReviews();
      if (!mounted) return;
      setState(() {
        _aiReviews = reviews;
        _loadingAiReviews = false;
      });
    } on MessagingFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingAiReviews = false;
        _error = error.message;
      });
    }
  }

  Future<void> _showAiReviewQueue() async {
    await _loadAiReviews();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (queueContext) => FractionallySizedBox(
        heightFactor: 0.86,
        child: _AiReviewQueue(
          reviews: _aiReviews,
          onAction: (draft, action) =>
              _reviewAiDraft(queueContext, draft, action),
          onKnowledge: () => _showKnowledgeBase(queueContext),
        ),
      ),
    );
    await _loadAiReviews();
  }

  Future<void> _showKnowledgeBase(BuildContext queueContext) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    if (queueContext.mounted) Navigator.of(queueContext).pop();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: _AiKnowledgeManager(repository: repository),
      ),
    );
  }

  Future<void> _reviewAiDraft(
    BuildContext queueContext,
    AiReviewDraft draft,
    String action,
  ) async {
    String? reviewedText;
    if (action == 'edit_and_send') {
      reviewedText = await showDialog<String>(
        context: context,
        builder: (_) => _EditMessageDialog(initialBody: draft.draftText),
      );
      if (reviewedText == null) return;
    }
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.reviewAiDraft(
        draftId: draft.id,
        action: action,
        reviewedText: reviewedText,
      );
      if (queueContext.mounted) Navigator.of(queueContext).pop();
      await _loadAiReviews();
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _startNewTopic() async {
    final contact = _contact;
    if (contact == null) return;
    final subject = await showDialog<String>(
      context: context,
      builder: (_) => _NewTopicDialog(),
    );
    if (subject == null || !mounted) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      final id = await repository.startNewConversation(
        contact.id,
        subject: subject,
      );
      if (!mounted) return;
      setState(() {
        _conversationId = id;
        _conversationSubject = subject.trim();
        _error = null;
      });
      await _openTypingChannel('direct:$id');
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _resolveConversation() async {
    final id = _conversationId;
    if (id == null) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      await repository.resolveConversation(id);
      _markVisibleNotifications();
      await _closeTypingChannel();
      if (!mounted) return;
      setState(() {
        _conversationId = null;
        _conversationSubject = null;
        _error = null;
      });
      await _loadContacts(silent: true);
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _openContact(ChatContact contact) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _contact = contact;
      _loadedMessageIds = {};
      _conversationId = null;
      _conversationSubject = null;
      _error = null;
    });
    try {
      final id = await repository.openConversation(contact.id);
      final subject = await repository.conversationSubject(id);
      if (!mounted || _contact?.id != contact.id) return;
      setState(() {
        _conversationId = id;
        _conversationSubject = subject?.trim().isNotEmpty == true
            ? subject!.trim()
            : 'Campus support';
      });
      await _openTypingChannel('direct:$id');
      _markVisibleNotifications();
      _markVisibleNotifications();
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _openTypingChannel(String topic) async {
    await _closeTypingChannel();
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    final session = repository.typingSession(topic);
    _typingSession = session;
    _typingSubscription = session.remoteTyping.listen((name) {
      if (mounted) setState(() => _remoteTypingName = name);
    });
  }

  Future<void> _closeTypingChannel() async {
    _typingStopTimer?.cancel();
    await _typingSubscription?.cancel();
    _typingSubscription = null;
    final session = _typingSession;
    _typingSession = null;
    _typingSent = false;
    if (session != null) await session.dispose();
  }

  void _onComposerChanged(String value) {
    _typingStopTimer?.cancel();
    if (value.trim().isEmpty) {
      _sendTyping(false);
      return;
    }
    if (!_typingSent) _sendTyping(true);
    _typingStopTimer = Timer(
      Duration(milliseconds: 1200),
      () => _sendTyping(false),
    );
  }

  Future<void> _sendTyping(bool typing) async {
    _typingSent = typing;
    try {
      await _typingSession?.send(name: widget.profile.fullName, typing: typing);
    } catch (_) {
      // Presence feedback is best-effort and never blocks messaging.
    }
  }

  Future<void> _sendCommunity(MessagingRepository repository) async =>
      _send(() => repository.sendCommunity(_composer.text));

  Future<void> _sendDirect(MessagingRepository repository) async {
    final id = _conversationId;
    if (id != null) {
      await _send(() => repository.sendDirect(id, _composer.text));
    }
  }

  Future<void> _attachmentActions(MessagingRepository repository) async {
    await showGlassActionSheet(
      context: context,
      title: 'Send an attachment',
      actions: [
        GlassAction(
          label: 'Photo',
          icon: Icons.photo_library_outlined,
          onSelected: () => _pickAndSendAttachment(repository, image: true),
        ),
        GlassAction(
          label: 'File or document',
          icon: Icons.attach_file_rounded,
          onSelected: () => _pickAndSendAttachment(repository, image: false),
        ),
      ],
    );
  }

  Future<void> _pickAndSendAttachment(
    MessagingRepository repository, {
    required bool image,
  }) async {
    try {
      final file = await FilePicker.pickFile(
        type: image ? FileType.image : FileType.any,
      );
      if (file == null || !mounted) return;
      setState(() {
        _sending = true;
        _error = null;
      });
      final bytes = await file.readAsBytes();
      final attachment = await repository.uploadAttachment(
        bytes: bytes,
        name: file.name,
        isImage: image,
      );
      if (_section == _MessageSection.community) {
        await repository.sendCommunityAttachment(attachment);
      } else {
        final conversationId = _conversationId;
        if (conversationId == null) {
          throw MessagingFailure('Choose a private chat first.');
        }
        await repository.sendDirectAttachment(conversationId, attachment);
      }
      if (mounted) setState(() => _sending = false);
    } on MessagingFailure catch (error) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = 'The selected attachment could not be opened.';
        });
      }
    }
  }

  Future<void> _send(Future<void> Function() action) async {
    if (_composer.text.trim().isEmpty) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    await _sendTyping(false);
    try {
      await action();
      _composer.clear();
      if (mounted) setState(() => _sending = false);
    } on MessagingFailure catch (error) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _messageActions(ChatMessage message, bool direct) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    final own = message.senderId == repository.currentUserId;
    final canManage = own || (!direct && _isAdmin);
    if (!canManage) return;
    await showGlassActionSheet(
      context: context,
      title: 'Message actions',
      actions: [
        GlassAction(
          label: _isAdmin && !own ? 'Edit as moderator' : 'Edit message',
          icon: Icons.edit_outlined,
          onSelected: () => _editMessage(message, direct: direct),
        ),
        GlassAction(
          label: _isAdmin && !own ? 'Remove as moderator' : 'Delete message',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onSelected: () => _deleteMessage(message, direct: direct),
        ),
      ],
    );
  }

  Future<void> _editMessage(ChatMessage message, {required bool direct}) async {
    final body = await showDialog<String>(
      context: context,
      builder: (_) => _EditMessageDialog(initialBody: message.body),
    );
    if (body == null || !mounted) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      direct
          ? await repository.updateDirect(message.id, body)
          : await repository.updateCommunity(message.id, body);
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _deleteMessage(
    ChatMessage message, {
    required bool direct,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete message?'),
        content: Text('This message will be removed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      direct
          ? await repository.deleteDirect(message.id)
          : await repository.deleteCommunity(message.id);
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }
}

class _AiReviewQueue extends StatelessWidget {
  const _AiReviewQueue({
    required this.reviews,
    required this.onAction,
    required this.onKnowledge,
  });

  final List<AiReviewDraft> reviews;
  final Future<void> Function(AiReviewDraft draft, String action) onAction;
  final VoidCallback onKnowledge;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'AI review queue',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton.icon(
                onPressed: onKnowledge,
                icon: Icon(Icons.menu_book_outlined),
                label: Text('Knowledge'),
              ),
            ],
          ),
          SizedBox(height: 4),
          Text(
            'Students cannot see a draft until you approve or edit it.',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          SizedBox(height: 16),
          if (reviews.isEmpty)
            Expanded(child: _ChatEmpty('No AI-assisted replies need review.'))
          else
            Expanded(
              child: ListView.separated(
                itemCount: reviews.length,
                separatorBuilder: (_, _) => SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final draft = reviews[index];
                  return Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.auto_awesome, color: colors.primary),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                draft.studentName,
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              '${draft.provider} · ${draft.modelKey}',
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 10),
                        Text(
                          draft.subject,
                          style: TextStyle(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Student message',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        Text(draft.studentMessage),
                        if (draft.confidence != null ||
                            draft.sourceDocumentIds.isNotEmpty ||
                            draft.riskFlags.isNotEmpty) ...[
                          SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (draft.confidence != null)
                                Chip(
                                  avatar: Icon(Icons.speed_rounded, size: 16),
                                  label: Text(
                                    '${(draft.confidence! * 100).round()}% confidence',
                                  ),
                                ),
                              if (draft.sourceDocumentIds.isNotEmpty)
                                Chip(
                                  avatar: Icon(
                                    Icons.fact_check_outlined,
                                    size: 16,
                                  ),
                                  label: Text(
                                    '${draft.sourceDocumentIds.length} approved source${draft.sourceDocumentIds.length == 1 ? '' : 's'}',
                                  ),
                                ),
                              for (final risk in draft.riskFlags)
                                Chip(
                                  avatar: Icon(
                                    Icons.warning_amber_rounded,
                                    size: 16,
                                    color: colors.error,
                                  ),
                                  label: Text(risk.replaceAll('_', ' ')),
                                ),
                            ],
                          ),
                        ],
                        Divider(height: 24),
                        Text(
                          'Suggested reply',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        SizedBox(height: 4),
                        Text(draft.draftText),
                        SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: () => onAction(draft, 'approve'),
                          icon: Icon(Icons.send_rounded),
                          label: Text('Approve & send'),
                        ),
                        SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    onAction(draft, 'edit_and_send'),
                                icon: Icon(Icons.edit_outlined),
                                label: Text('Edit'),
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: TextButton.icon(
                                onPressed: () => onAction(draft, 'reject'),
                                icon: Icon(Icons.close_rounded),
                                label: Text('Reject'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _AiKnowledgeManager extends StatefulWidget {
  const _AiKnowledgeManager({required this.repository});

  final MessagingRepository repository;

  @override
  State<_AiKnowledgeManager> createState() => _AiKnowledgeManagerState();
}

class _AiKnowledgeManagerState extends State<_AiKnowledgeManager> {
  List<AiKnowledgeArticle> _articles = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final articles = await widget.repository.aiKnowledgeArticles();
      if (!mounted) return;
      setState(() {
        _articles = articles;
        _loading = false;
        _error = null;
      });
    } on MessagingFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _edit([AiKnowledgeArticle? article]) async {
    final input = await showDialog<_KnowledgeArticleInput>(
      context: context,
      builder: (_) => _KnowledgeArticleDialog(article: article),
    );
    if (input == null) return;
    try {
      await widget.repository.saveAiKnowledgeArticle(
        id: article?.id,
        title: input.title,
        category: input.category,
        content: input.content,
        keywords: input.keywords,
      );
      await _load();
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _archive(AiKnowledgeArticle article) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Archive knowledge?'),
        content: Text(
          '“${article.title}” will no longer be supplied to Gemini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Archive'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.archiveAiKnowledgeArticle(article.id);
      await _load();
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Approved knowledge',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: Icon(Icons.add_rounded),
                label: Text('Add'),
              ),
            ],
          ),
          SizedBox(height: 4),
          Text(
            'Gemini may use published entries only. Archive outdated information instead of deleting its history.',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          if (_error != null) ...[
            SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: colors.error)),
          ],
          SizedBox(height: 12),
          if (_loading)
            Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_articles.isEmpty)
            Expanded(child: _ChatEmpty('No approved knowledge yet.'))
          else
            Expanded(
              child: ListView.separated(
                itemCount: _articles.length,
                separatorBuilder: (_, _) => SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final article = _articles[index];
                  return Opacity(
                    opacity: article.isPublished ? 1 : 0.58,
                    child: Container(
                      padding: EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  article.title,
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Chip(
                                label: Text(
                                  article.isPublished
                                      ? 'Published'
                                      : 'Archived',
                                ),
                              ),
                            ],
                          ),
                          Text(
                            article.category.replaceAll('_', ' '),
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            article.content,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (article.keywords.isNotEmpty) ...[
                            SizedBox(height: 8),
                            Text(
                              article.keywords.join(' · '),
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton.icon(
                                onPressed: () => _edit(article),
                                icon: Icon(Icons.edit_outlined),
                                label: Text(
                                  article.isPublished
                                      ? 'Edit'
                                      : 'Edit & publish',
                                ),
                              ),
                              if (article.isPublished)
                                TextButton.icon(
                                  onPressed: () => _archive(article),
                                  icon: Icon(Icons.archive_outlined),
                                  label: Text('Archive'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _KnowledgeArticleInput {
  const _KnowledgeArticleInput({
    required this.title,
    required this.category,
    required this.content,
    required this.keywords,
  });

  final String title;
  final String category;
  final String content;
  final List<String> keywords;
}

class _KnowledgeArticleDialog extends StatefulWidget {
  const _KnowledgeArticleDialog({this.article});

  final AiKnowledgeArticle? article;

  @override
  State<_KnowledgeArticleDialog> createState() =>
      _KnowledgeArticleDialogState();
}

class _KnowledgeArticleDialogState extends State<_KnowledgeArticleDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _category;
  late final TextEditingController _content;
  late final TextEditingController _keywords;

  @override
  void initState() {
    super.initState();
    final article = widget.article;
    _title = TextEditingController(text: article?.title);
    _category = TextEditingController(text: article?.category);
    _content = TextEditingController(text: article?.content);
    _keywords = TextEditingController(text: article?.keywords.join(', '));
  }

  @override
  void dispose() {
    _title.dispose();
    _category.dispose();
    _content.dispose();
    _keywords.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.article == null ? 'Add approved knowledge' : 'Edit knowledge',
    ),
    content: SizedBox(
      width: 520,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                decoration: InputDecoration(labelText: 'Title'),
                validator: (value) => (value?.trim().length ?? 0) < 3
                    ? 'Enter at least 3 characters.'
                    : null,
              ),
              SizedBox(height: 10),
              TextFormField(
                controller: _category,
                decoration: InputDecoration(
                  labelText: 'Category',
                  hintText: 'facility_booking',
                ),
                validator: (value) => (value?.trim().length ?? 0) < 2
                    ? 'Enter a category.'
                    : null,
              ),
              SizedBox(height: 10),
              TextFormField(
                controller: _content,
                minLines: 5,
                maxLines: 10,
                decoration: InputDecoration(labelText: 'Approved information'),
                validator: (value) => (value?.trim().length ?? 0) < 10
                    ? 'Enter at least 10 characters.'
                    : null,
              ),
              SizedBox(height: 10),
              TextFormField(
                controller: _keywords,
                decoration: InputDecoration(
                  labelText: 'Keywords',
                  hintText: 'booking, room, availability',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.of(context).pop(
            _KnowledgeArticleInput(
              title: _title.text.trim(),
              category: _category.text.trim(),
              content: _content.text.trim(),
              keywords: _keywords.text
                  .split(',')
                  .map((value) => value.trim().toLowerCase())
                  .where((value) => value.length >= 2)
                  .toSet()
                  .toList(growable: false),
            ),
          );
        },
        child: Text('Save & publish'),
      ),
    ],
  );
}

class _NewTopicDialog extends StatefulWidget {
  const _NewTopicDialog();

  @override
  State<_NewTopicDialog> createState() => _NewTopicDialogState();
}

class _NewTopicDialogState extends State<_NewTopicDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Start a new topic'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 120,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: 'Topic',
        hintText: 'For example: Booking conflict',
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: Text('Start')),
    ],
  );

  void _submit() {
    final value = _controller.text.trim();
    if (value.isNotEmpty) Navigator.of(context).pop(value);
  }
}

class _ChatHeading extends StatelessWidget {
  const _ChatHeading({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: Theme.of(context).colorScheme.primary),
      SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w800)),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ConversationTopicLabel extends StatelessWidget {
  const _ConversationTopicLabel({
    required this.subject,
    required this.onRefresh,
  });
  final String subject;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: EdgeInsets.only(top: 4, bottom: 4),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.topic_outlined, size: 17, color: colors.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            tooltip: 'Refresh conversation',
            onPressed: onRefresh,
            icon: Icon(Icons.refresh_rounded),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _MessageList extends StatefulWidget {
  const _MessageList({
    super.key,
    required this.stream,
    required this.repository,
    required this.currentUserId,
    required this.active,
    required this.canModerate,
    required this.onActions,
    required this.direct,
    required this.reactions,
    required this.onMessagesRendered,
  });
  final ValueChanged<List<ChatMessage>> onMessagesRendered;
  final Stream<List<ChatMessage>> stream;
  final MessagingRepository repository;
  final String? currentUserId;
  final bool active;
  final bool canModerate;
  final void Function(ChatMessage, bool) onActions;
  final bool direct;
  final Stream<List<ChatReaction>> reactions;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  late final _messageStream = widget.stream;
  late final _reactionStream = widget.reactions;
  final Map<String, ChatSenderProfile> _senderProfiles = {};
  final Set<String> _requestedSenderIds = {};
  List<ChatMessage> _latestMessages = [];
  Timer? _profileRefreshTimer;
  bool _loadingProfiles = false;
  final int _avatarCacheVersion = DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    _profileRefreshTimer = Timer.periodic(Duration(minutes: 1), (_) {
      if (widget.active && _latestMessages.isNotEmpty) {
        unawaited(_loadSenderProfiles(_latestMessages, refresh: true));
      }
    });
  }

  @override
  void didUpdateWidget(covariant _MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active && _latestMessages.isNotEmpty) {
      unawaited(_loadSenderProfiles(_latestMessages, refresh: true));
    }
  }

  @override
  void dispose() {
    _profileRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadSenderProfiles(
    List<ChatMessage> messages, {
    bool refresh = false,
  }) async {
    if (_loadingProfiles) return;
    final senderIds = messages.map((message) => message.senderId).toSet();
    final missing = refresh
        ? senderIds
        : senderIds.difference(_requestedSenderIds);
    if (missing.isEmpty) return;
    _loadingProfiles = true;
    _requestedSenderIds.addAll(missing);
    try {
      final profiles = await widget.repository.visibleChatSenders(
        missing.toList(),
      );
      if (mounted) setState(() => _senderProfiles.addAll(profiles));
    } on MessagingFailure {
      _requestedSenderIds.removeAll(missing);
      // Messages remain readable if the avatar RPC is temporarily unavailable.
    } finally {
      _loadingProfiles = false;
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<ChatMessage>>(
    stream: _messageStream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _ScrollableChatEmpty(
          'Could not load messages. Pull to refresh and try again.',
        );
      }
      if (!snapshot.hasData) {
        return Center(child: CircularProgressIndicator.adaptive());
      }
      final messages = snapshot.data!;
      _latestMessages = messages;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) widget.onMessagesRendered(messages);
      });
      if (messages.isEmpty) {
        return _ScrollableChatEmpty('No messages yet. Start the conversation.');
      }
      unawaited(_loadSenderProfiles(messages));
      return StreamBuilder<List<ChatReaction>>(
        stream: _reactionStream,
        builder: (context, reactionsSnapshot) {
          final reactionsByMessage = <String, List<ChatReaction>>{};
          for (final reaction in reactionsSnapshot.data ?? <ChatReaction>[]) {
            reactionsByMessage
                .putIfAbsent(reaction.messageId, () => <ChatReaction>[])
                .add(reaction);
          }
          return ListView.separated(
            reverse: true,
            physics: AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(vertical: 8),
            itemCount: messages.length,
            separatorBuilder: (_, _) => SizedBox(height: 8),
            itemBuilder: (context, reverseIndex) {
              final message = messages[messages.length - 1 - reverseIndex];
              final own = message.senderId == widget.currentUserId;
              final senderName = message.displaySenderName(_senderProfiles);
              final avatarUrl = widget.repository.avatarUrl(
                _senderProfiles[message.senderId]?.avatarPath,
              );
              return _MessageBubble(
                message: message,
                senderName: senderName,
                own: own,
                avatarUrl: avatarUrl == null
                    ? null
                    : '$avatarUrl?v=$_avatarCacheVersion',
                canManage: own || widget.canModerate,
                onActions: () => widget.onActions(message, widget.direct),
                repository: widget.repository,
                direct: widget.direct,
                reactions: reactionsByMessage[message.id] ?? [],
                currentUserId: widget.currentUserId,
                attachmentUrl: message.hasAttachment
                    ? widget.repository.attachmentUrl(message.attachmentPath)
                    : null,
              );
            },
          );
        },
      );
    },
  );
}

class _SenderAvatar extends StatelessWidget {
  const _SenderAvatar({required this.name, required this.imageUrl});

  final String name;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final trimmedName = name.trim();
    final initial = trimmedName.isEmpty
        ? '?'
        : String.fromCharCode(trimmedName.runes.first).toUpperCase();
    final fallback = CircleAvatar(
      radius: 11,
      backgroundColor: colors.primary.withValues(alpha: 0.16),
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: colors.primary,
        ),
      ),
    );
    if (imageUrl == null) return fallback;
    return ClipOval(
      child: Image.network(
        imageUrl!,
        width: 22,
        height: 22,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.senderName,
    required this.own,
    required this.avatarUrl,
    required this.canManage,
    required this.onActions,
    required this.repository,
    required this.direct,
    required this.reactions,
    required this.currentUserId,
    this.attachmentUrl,
  });

  final ChatMessage message;
  final String senderName;
  final bool own;
  final String? avatarUrl;
  final bool canManage;
  final VoidCallback onActions;
  final MessagingRepository repository;
  final bool direct;
  final List<ChatReaction> reactions;
  final String? currentUserId;
  final Future<String?>? attachmentUrl;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final paper = own && UniTokens.isActive(context);
    final bubbleTheme = paper
        ? Theme.of(context).copyWith(
            colorScheme: colors.copyWith(
              onSurface: context.uniTokens.onPrimary,
              onSurfaceVariant: context.uniTokens.onPrimaryMuted,
              primary: context.uniTokens.onPrimary,
              primaryContainer: context.uniTokens.primaryGradient.colors[1],
              surface: context.uniTokens.primaryGradient.colors.first,
              surfaceContainerHigh: context.uniTokens.primaryGradient.colors[1],
              outlineVariant: context.uniTokens.onPrimaryMuted,
            ),
            textTheme: textTheme.apply(
              bodyColor: context.uniTokens.onPrimary,
              displayColor: context.uniTokens.onPrimary,
            ),
            iconTheme: IconThemeData(color: context.uniTokens.onPrimary),
            iconButtonTheme: IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: context.uniTokens.onPrimary,
              ),
            ),
          )
        : Theme.of(context);
    return Theme(
      data: bubbleTheme,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: paper ? context.uniTokens.onPrimary : colors.onSurface,
        ),
        child: Align(
          alignment: own ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78,
            ),
            child: GestureDetector(
              onLongPress: canManage ? onActions : null,
              child: UniChatBubble(
                own: paper,
                child: Stack(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(14, 10, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(right: canManage ? 48 : 0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _SenderAvatar(
                                  name: senderName,
                                  imageUrl: avatarUrl,
                                ),
                                SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    senderName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: bubbleTheme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                if (message.senderRole == 'admin') ...[
                                  SizedBox(width: 4),
                                  Tooltip(
                                    message: 'Admin',
                                    child: Icon(
                                      Icons.verified_rounded,
                                      size: 16,
                                      color: bubbleTheme
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(height: canManage ? 22 : 4),
                          if (message.hasAttachment)
                            _ChatAttachmentView(
                              message: message,
                              repository: repository,
                              url: attachmentUrl,
                            )
                          else
                            Text(
                              message.body,
                              style: bubbleTheme.textTheme.bodyMedium?.copyWith(
                                fontWeight: paper
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          SizedBox(height: 6),
                          Text(
                            '${_messageTime(message.createdAt)}${message.wasEdited ? ' · edited' : ''}',
                            style: bubbleTheme.textTheme.labelSmall?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: paper
                                  ? context.uniTokens.onPrimaryMuted
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          SizedBox(height: 4),
                          ChatReactionTray(
                            reactions: reactions,
                            currentUserId: currentUserId,
                            onReactionSelected: (emoji) =>
                                repository.toggleReaction(
                                  message.id,
                                  emoji,
                                  direct: direct,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (canManage)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: IconButton(
                          tooltip: 'Message actions',
                          onPressed: onActions,
                          constraints: BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          icon: Icon(Icons.more_horiz_rounded, size: 20),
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

const _reactionEmoji = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

class ChatReactionTray extends StatefulWidget {
  const ChatReactionTray({
    super.key,
    required this.reactions,
    required this.currentUserId,
    required this.onReactionSelected,
  });

  final List<ChatReaction> reactions;
  final String? currentUserId;
  final Future<void> Function(String emoji) onReactionSelected;

  @override
  State<ChatReactionTray> createState() => _ChatReactionTrayState();
}

class _ChatReactionTrayState extends State<ChatReactionTray> {
  final GlobalKey _pickerKey = GlobalKey();
  bool _open = false;
  bool _submitting = false;
  bool _dragging = false;
  int _highlighted = -1;

  void _highlight(Offset globalPosition) {
    final box = _pickerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final position = box.globalToLocal(globalPosition);
    const cell = AppComponentTokens.minimumTouchTarget;
    final columns = box.size.width >= _reactionEmoji.length * cell + 6
        ? _reactionEmoji.length
        : 3;
    final x = position.dx - 3;
    final y = position.dy - 4;
    final column = x < 0 ? -1 : (x / cell).floor();
    final row = y < 0 ? -1 : (y / cell).floor();
    final index = column < 0 || column >= columns || row < 0
        ? -1
        : row * columns + column;
    final selected = index < _reactionEmoji.length ? index : -1;
    if (selected != _highlighted) setState(() => _highlighted = selected);
  }

  Future<void> _choose(String emoji) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _open = false;
      _highlighted = -1;
    });
    try {
      await widget.onReactionSelected(emoji);
    } on MessagingFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : Duration(milliseconds: 220);
    final counts = <String, int>{};
    for (final reaction in widget.reactions) {
      counts.update(reaction.emoji, (value) => value + 1, ifAbsent: () => 1);
    }
    final mine = widget.reactions
        .where((reaction) => reaction.userId == widget.currentUserId)
        .map((reaction) => reaction.emoji)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          child: _open
              ? Listener(
                  onPointerDown: (_) => _dragging = false,
                  onPointerMove: (event) {
                    _dragging = true;
                    _highlight(event.position);
                  },
                  onPointerUp: (_) {
                    if (!_dragging) return;
                    _dragging = false;
                    if (_highlighted >= 0) {
                      _choose(_reactionEmoji[_highlighted]);
                    } else {
                      setState(() => _open = false);
                    }
                  },
                  onPointerCancel: (_) => _dragging = false,
                  child: Container(
                    key: _pickerKey,
                    padding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        const cell = AppComponentTokens.minimumTouchTarget;
                        final columns =
                            constraints.maxWidth >=
                                _reactionEmoji.length * cell + 6
                            ? _reactionEmoji.length
                            : 3;
                        return SizedBox(
                          width: columns * cell,
                          child: Wrap(
                            children: [
                              for (var i = 0; i < _reactionEmoji.length; i++)
                                Tooltip(
                                  message: 'React with ${_reactionEmoji[i]}',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(22),
                                    onTap: () => _choose(_reactionEmoji[i]),
                                    child: AnimatedScale(
                                      scale: _highlighted == i ? 1.2 : 1,
                                      duration: duration,
                                      child: SizedBox(
                                        width: cell,
                                        height: cell,
                                        child: Center(
                                          child: Text(
                                            _reactionEmoji[i],
                                            style: TextStyle(fontSize: 24),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                )
              : Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final emoji in _reactionEmoji)
                      if (counts.containsKey(emoji))
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: AppComponentTokens.minimumTouchTarget,
                          ),
                          child: ActionChip(
                            tooltip: mine == emoji
                                ? 'Remove $emoji reaction'
                                : 'React with $emoji',
                            onPressed: _submitting
                                ? null
                                : () => _choose(emoji),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            backgroundColor: mine == emoji
                                ? colors.primaryContainer
                                : colors.surfaceContainer,
                            side: BorderSide(
                              color: mine == emoji
                                  ? colors.primary
                                  : colors.outlineVariant,
                            ),
                            visualDensity: VisualDensity.standard,
                            padding: EdgeInsets.symmetric(horizontal: 3),
                            label: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(emoji),
                                SizedBox(width: 4),
                                AnimatedSwitcher(
                                  duration: duration,
                                  child: Text(
                                    '${counts[emoji]}',
                                    key: ValueKey(counts[emoji]),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    IconButton(
                      tooltip: 'Add reaction',
                      onPressed: _submitting
                          ? null
                          : () => setState(() => _open = true),
                      icon: Icon(Icons.add_reaction_outlined, size: 19),
                      constraints: BoxConstraints(
                        minWidth: AppComponentTokens.minimumTouchTarget,
                        minHeight: AppComponentTokens.minimumTouchTarget,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ChatAttachmentView extends StatelessWidget {
  const _ChatAttachmentView({
    required this.message,
    required this.repository,
    required this.url,
  });
  final ChatMessage message;
  final MessagingRepository repository;
  final Future<String?>? url;

  Future<void> _download(BuildContext context) async {
    final path = message.attachmentPath;
    if (path == null || path.isEmpty) return;
    try {
      final bytes = await repository.downloadAttachment(path);
      final savedPath = await FilePicker.saveFile(
        fileName: message.attachmentName ?? 'attachment',
        bytes: bytes,
      );
      if (!context.mounted || savedPath == null) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Attachment saved.')));
    } on MessagingFailure catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  void _preview(BuildContext context, String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: InteractiveViewer(
          child: Image.network(
            imageUrl,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => SizedBox(
              width: 220,
              height: 180,
              child: Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _downloadButton(BuildContext context) => IconButton(
    tooltip: 'Download attachment',
    onPressed: () => _download(context),
    icon: Icon(Icons.download_outlined),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (message.isImage && url != null) {
      return FutureBuilder<String?>(
        future: url,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return SizedBox(
              width: 220,
              height: 160,
              child: Center(child: CircularProgressIndicator.adaptive()),
            );
          }
          final value = snapshot.data;
          if (value == null) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined),
                _downloadButton(context),
              ],
            );
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 220,
              height: 160,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Semantics(
                    label: 'Preview image attachment',
                    button: true,
                    child: GestureDetector(
                      onTap: () => _preview(context, value),
                      child: Image.network(
                        value,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Material(
                      color: colors.surface.withValues(alpha: 0.92),
                      shape: CircleBorder(),
                      child: _downloadButton(context),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.52),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.insert_drive_file_outlined, color: colors.primary),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              message.attachmentName ?? 'Attachment',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          _downloadButton(context),
        ],
      ),
    );
  }
}

class LiquidChatComposer extends StatelessWidget {
  const LiquidChatComposer({
    super.key,
    required this.controller,
    required this.sending,
    required this.hint,
    required this.onChanged,
    required this.onSend,
    required this.onAddAttachment,
  });

  final TextEditingController controller;
  final bool sending;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onAddAttachment;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(top: 8, bottom: 8),
      child: Material(
        color: colors.surfaceContainerLow,
        shape:
            (Theme.of(context)
                        .extension<AppSemanticTokens>()
                        ?.showcaseEffects ??
                    false) &&
                !MediaQuery.highContrastOf(context)
            ? DirectionalCardBorder(
                accent: Color.lerp(colors.primary, colors.secondary, .32)!,
                strength: .7,
                borderRadius: BorderRadius.circular(32),
                side: BorderSide(color: colors.outlineVariant),
              )
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(32),
                side: BorderSide(color: colors.outlineVariant),
              ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.all(4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Add attachment',
                onPressed: sending ? null : onAddAttachment,
                constraints: BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Icon(LucideIcons.plus),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onChanged,
                  textCapitalization: TextCapitalization.sentences,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    hintText: hint,
                    hintMaxLines: 1,
                    counterText: '',
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) {
                  final canSend = !sending && value.text.trim().isNotEmpty;
                  return IconButton.filled(
                    tooltip: 'Send message',
                    style: UniTokens.isActive(context)
                        ? IconButton.styleFrom(
                            foregroundColor: context.uniTokens.onSelected,
                            backgroundColor: context.uniTokens.selectedFill,
                          )
                        : null,
                    onPressed: canSend ? onSend : null,
                    constraints: BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: sending
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(LucideIcons.arrowUp),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key, required this.name});
  final String? name;

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(covariant TypingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.name != null && !_controller.isAnimating) {
      _controller.repeat();
    } else if (widget.name == null) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedSize(
      duration: reducedMotion ? Duration.zero : Duration(milliseconds: 240),
      child: AnimatedOpacity(
        opacity: widget.name == null ? 0 : 1,
        duration: reducedMotion ? Duration.zero : Duration(milliseconds: 220),
        child: widget.name == null
            ? SizedBox.shrink()
            : Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${widget.name} is typing',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(width: 8),
                          for (var index = 0; index < 3; index++) ...[
                            AnimatedBuilder(
                              animation: _controller,
                              builder: (context, child) {
                                if (reducedMotion) return child!;
                                final phase =
                                    (_controller.value - index * 0.16) % 1;
                                final lift = phase < 0.34
                                    ? -4 * (1 - ((phase - 0.17).abs() / 0.17))
                                    : 0.0;
                                return Transform.translate(
                                  offset: Offset(0, lift),
                                  child: child,
                                );
                              },
                              child: Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            if (index < 2) SizedBox(width: 4),
                          ],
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

class _EditMessageDialog extends StatefulWidget {
  const _EditMessageDialog({required this.initialBody});
  final String initialBody;

  @override
  State<_EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<_EditMessageDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialBody,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Edit message'),
    content: TextField(
      controller: _controller,
      onChanged: (_) => setState(() {}),
      minLines: 2,
      maxLines: 6,
      maxLength: 2000,
      autofocus: true,
      decoration: InputDecoration(labelText: 'Message'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text('Cancel'),
      ),
      FilledButton(
        onPressed: _controller.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(_controller.text),
        child: Text('Save'),
      ),
    ],
  );
}

class _ScrollableChatEmpty extends StatelessWidget {
  const _ScrollableChatEmpty(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ListView(
      physics: AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: constraints.maxHeight, child: _ChatEmpty(message)),
      ],
    ),
  );
}

class _ChatEmpty extends StatelessWidget {
  const _ChatEmpty(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.all(20),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}

String _messageTime(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')} '
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';
