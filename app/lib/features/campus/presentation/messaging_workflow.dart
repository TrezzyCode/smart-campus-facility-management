import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../authentication/domain/campus_profile.dart';
import '../data/messaging_repository.dart';

enum _MessageSection { community, privateChat }

class CampusMessagingWorkflow extends ConsumerStatefulWidget {
  const CampusMessagingWorkflow({super.key, required this.profile});

  final CampusProfile profile;

  @override
  ConsumerState<CampusMessagingWorkflow> createState() =>
      _CampusMessagingWorkflowState();
}

class _CampusMessagingWorkflowState
    extends ConsumerState<CampusMessagingWorkflow> {
  final _composer = TextEditingController();
  _MessageSection _section = _MessageSection.community;
  List<ChatContact> _contacts = const [];
  ChatContact? _contact;
  String? _conversationId;
  bool _loadingContacts = false;
  bool _sending = false;
  String? _error;

  bool get _isStudent => widget.profile.role == CampusAccountRole.student;
  bool get _isStaff => widget.profile.role == CampusAccountRole.staff;
  bool get _isAdmin => widget.profile.role == CampusAccountRole.admin;

  @override
  void initState() {
    super.initState();
    if (_isStaff) _section = _MessageSection.privateChat;
    if (!_isAdmin) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadContacts());
    }
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(messagingRepositoryProvider);
    if (repository == null) {
      return const _ChatEmpty('Supabase is not configured for this run.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isStudent)
          SegmentedButton<_MessageSection>(
            segments: const [
              ButtonSegment(
                value: _MessageSection.community,
                icon: Icon(Icons.groups_outlined),
                label: Text('Student community'),
              ),
              ButtonSegment(
                value: _MessageSection.privateChat,
                icon: Icon(Icons.support_agent_outlined),
                label: Text('Chat with staff'),
              ),
            ],
            selected: {_section},
            onSelectionChanged: (value) => setState(() {
              _section = value.first;
              _composer.clear();
              _error = null;
            }),
          ),
        if (_isAdmin) ...[
          Text(
            'Student community moderation',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Administrators can review and remove community messages. Private student chats are not available to admin accounts.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (_isStaff) ...[
          Text(
            'Chat with student',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose a student account for a private conversation.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (_section == _MessageSection.community)
          _community(repository)
        else
          _privateChat(repository),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }

  Widget _community(MessagingRepository repository) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _MessageList(
        stream: repository.communityMessages(),
        currentUserId: repository.currentUserId,
        canModerate: _isAdmin,
        onEdit: _isAdmin
            ? null
            : (message) => _editMessage(message, direct: false),
        onDelete: (message) => _deleteMessage(message, direct: false),
      ),
      if (_isStudent) ...[
        const SizedBox(height: 12),
        _composerRow(
          hint: 'Message the student community',
          onSend: () => _sendCommunity(repository),
        ),
      ],
    ],
  );

  Widget _privateChat(MessagingRepository repository) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_loadingContacts)
        const Center(child: CircularProgressIndicator.adaptive())
      else if (_contacts.isEmpty)
        const _ChatEmpty('No available accounts for private chat.')
      else
        DropdownButtonFormField<ChatContact>(
          isExpanded: true,
          initialValue: _contact,
          decoration: InputDecoration(
            labelText: _isStudent ? 'Select staff account' : 'Select student',
            prefixIcon: const Icon(Icons.person_search_outlined),
          ),
          items: _contacts
              .map(
                (contact) => DropdownMenuItem(
                  value: contact,
                  child: Text('${contact.fullName} · ${contact.email}'),
                ),
              )
              .toList(),
          onChanged: (contact) {
            if (contact != null) _openContact(contact);
          },
        ),
      const SizedBox(height: 12),
      if (_conversationId == null)
        const _ChatEmpty('Choose an account to open the private chat.')
      else ...[
        _MessageList(
          stream: repository.directMessages(_conversationId!),
          currentUserId: repository.currentUserId,
          canModerate: false,
          onEdit: (message) => _editMessage(message, direct: true),
          onDelete: (message) => _deleteMessage(message, direct: true),
        ),
        const SizedBox(height: 12),
        _composerRow(
          hint: 'Write a private message',
          onSend: () => _sendDirect(repository),
        ),
      ],
    ],
  );

  Widget _composerRow({required String hint, required VoidCallback onSend}) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _composer,
              minLines: 1,
              maxLines: 4,
              maxLength: 2000,
              decoration: InputDecoration(labelText: hint, counterText: ''),
            ),
          ),
          const SizedBox(width: 10),
          IconButton.filled(
            tooltip: 'Send message',
            onPressed: _sending ? null : onSend,
            icon: _sending
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_rounded),
          ),
        ],
      );

  Future<void> _loadContacts() async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _loadingContacts = true;
      _error = null;
    });
    try {
      final contacts = await repository.contacts();
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _loadingContacts = false;
      });
    } on MessagingFailure catch (error) {
      if (mounted) {
        setState(() {
          _loadingContacts = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _openContact(ChatContact contact) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    setState(() {
      _contact = contact;
      _conversationId = null;
      _error = null;
    });
    try {
      final id = await repository.openConversation(contact.id);
      if (mounted && _contact?.id == contact.id) {
        setState(() => _conversationId = id);
      }
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _sendCommunity(MessagingRepository repository) async {
    await _send(() => repository.sendCommunity(_composer.text));
  }

  Future<void> _sendDirect(MessagingRepository repository) async {
    final id = _conversationId;
    if (id == null) return;
    await _send(() => repository.sendDirect(id, _composer.text));
  }

  Future<void> _send(Future<void> Function() action) async {
    if (_composer.text.trim().isEmpty) return;
    setState(() {
      _sending = true;
      _error = null;
    });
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

  Future<void> _editMessage(ChatMessage message, {required bool direct}) async {
    final body = await showDialog<String>(
      context: context,
      builder: (_) => _EditMessageDialog(initialBody: message.body),
    );
    if (body == null || !mounted) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      if (direct) {
        await repository.updateDirect(message.id, body);
      } else {
        await repository.updateCommunity(message.id, body);
      }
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
      builder: (context) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('This message will be removed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final repository = ref.read(messagingRepositoryProvider);
    if (repository == null) return;
    try {
      if (direct) {
        await repository.deleteDirect(message.id);
      } else {
        await repository.deleteCommunity(message.id);
      }
    } on MessagingFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.stream,
    required this.currentUserId,
    required this.canModerate,
    required this.onEdit,
    required this.onDelete,
  });

  final Stream<List<ChatMessage>> stream;
  final String? currentUserId;
  final bool canModerate;
  final ValueChanged<ChatMessage>? onEdit;
  final ValueChanged<ChatMessage> onDelete;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 420,
    child: StreamBuilder<List<ChatMessage>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _ChatEmpty(
            'Messages are unavailable. Confirm Migration 9 is installed.',
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator.adaptive());
        }
        final messages = snapshot.data!;
        if (messages.isEmpty) {
          return const _ChatEmpty('No messages yet. Start the conversation.');
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: messages.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final message = messages[index];
            final own = message.senderId == currentUserId;
            return _MessageBubble(
              message: message,
              own: own,
              canEdit: own && onEdit != null,
              canDelete: own || canModerate,
              onEdit: () => onEdit?.call(message),
              onDelete: () => onDelete(message),
            );
          },
        );
      },
    ),
  );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.own,
    required this.canEdit,
    required this.canDelete,
    required this.onEdit,
    required this.onDelete,
  });

  final ChatMessage message;
  final bool own;
  final bool canEdit;
  final bool canDelete;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: own ? colors.primaryContainer : colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.senderName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(message.body),
                      const SizedBox(height: 4),
                      Text(
                        '${_messageTime(message.createdAt)}${message.wasEdited ? ' · edited' : ''}',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canEdit || canDelete)
                  PopupMenuButton<String>(
                    tooltip: 'Message actions',
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => [
                      if (canEdit)
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                      if (canDelete)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete'),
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
    title: const Text('Edit message'),
    content: TextField(
      controller: _controller,
      onChanged: (_) => setState(() {}),
      minLines: 2,
      maxLines: 6,
      maxLength: 2000,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Message'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _controller.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(_controller.text),
        child: const Text('Save'),
      ),
    ],
  );
}

class _ChatEmpty extends StatelessWidget {
  const _ChatEmpty(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}

String _messageTime(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:'
    '${value.minute.toString().padLeft(2, '0')}';
