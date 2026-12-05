import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/backend_providers.dart';
import '../../../core/backend/reconciled_feed.dart';

class MessagingFailure implements Exception {
  const MessagingFailure(this.message);
  final String message;
}

class ChatContact {
  const ChatContact({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    this.avatarPath,
    this.unreadCount = 0,
  });

  factory ChatContact.fromJson(Map<String, dynamic> json) => ChatContact(
    id: json['id'] as String,
    fullName: json['full_name'] as String,
    email: json['email'] as String,
    role: json['role'] as String,
    avatarPath: json['avatar_path'] as String?,
    unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String fullName;
  final String email;
  final String role;
  final String? avatarPath;
  final int unreadCount;

  ChatContact copyWith({int? unreadCount}) => ChatContact(
    id: id,
    fullName: fullName,
    email: email,
    role: role,
    avatarPath: avatarPath,
    unreadCount: unreadCount ?? this.unreadCount,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ChatContact && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    this.senderRole,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.attachmentPath,
    this.attachmentName,
    this.attachmentType,
    this.attachmentSize,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    senderId: json['sender_id'] as String,
    senderName: json['sender_name'] as String,
    senderRole: json['sender_role'] as String?,
    body: json['body'] as String,
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
    attachmentPath: json['attachment_path'] as String?,
    attachmentName: json['attachment_name'] as String?,
    attachmentType: json['attachment_type'] as String?,
    attachmentSize: (json['attachment_size'] as num?)?.toInt(),
  );

  final String id;
  final String senderId;
  final String senderName;
  final String? senderRole;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? attachmentPath;
  final String? attachmentName;
  final String? attachmentType;
  final int? attachmentSize;

  String displaySenderName(Map<String, ChatSenderProfile> profiles) {
    final currentName = profiles[senderId]?.fullName.trim();
    return currentName == null || currentName.isEmpty
        ? senderName
        : currentName;
  }

  bool get wasEdited => updatedAt.difference(createdAt).inSeconds.abs() > 1;
  bool get hasAttachment => attachmentPath != null;
  bool get isImage => attachmentType == 'image';
}

List<ChatMessage> chatMessagesOldestFirst(Iterable<ChatMessage> messages) {
  final sorted = messages.toList(growable: false);
  sorted.sort((a, b) {
    final byTime = a.createdAt.compareTo(b.createdAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return sorted;
}

class ChatReaction {
  const ChatReaction({
    required this.messageId,
    required this.userId,
    required this.emoji,
  });

  factory ChatReaction.fromJson(
    Map<String, dynamic> json, {
    required bool direct,
  }) => ChatReaction(
    messageId:
        json[direct ? 'direct_message_id' : 'community_message_id'] as String,
    userId: json['user_id'] as String,
    emoji: json['emoji'] as String,
  );

  final String messageId;
  final String userId;
  final String emoji;
}

class ChatSenderProfile {
  const ChatSenderProfile({required this.fullName, this.avatarPath});

  factory ChatSenderProfile.fromJson(Map<String, dynamic> json) =>
      ChatSenderProfile(
        fullName: json['full_name'] as String,
        avatarPath: json['avatar_path'] as String?,
      );

  final String fullName;
  final String? avatarPath;
}

class ChatAttachment {
  const ChatAttachment({
    required this.path,
    required this.name,
    required this.type,
    required this.size,
  });
  final String path;
  final String name;
  final String type;
  final int size;
}

class AiReviewDraft {
  const AiReviewDraft({
    required this.id,
    required this.conversationId,
    required this.sourceMessageId,
    required this.studentName,
    required this.subject,
    required this.studentMessage,
    required this.draftText,
    required this.provider,
    required this.modelKey,
    required this.createdAt,
    required this.riskFlags,
    required this.sourceDocumentIds,
    this.confidence,
  });

  factory AiReviewDraft.fromJson(Map<String, dynamic> json) => AiReviewDraft(
    id: json['id'] as String,
    conversationId: json['conversation_id'] as String,
    sourceMessageId: json['source_message_id'] as String,
    studentName: json['student_name'] as String,
    subject: json['subject'] as String,
    studentMessage: json['student_message'] as String,
    draftText: json['draft_text'] as String,
    provider: json['provider'] as String,
    modelKey: json['model_key'] as String,
    confidence: (json['confidence'] as num?)?.toDouble(),
    riskFlags: (json['risk_flags'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList(growable: false),
    sourceDocumentIds:
        (json['source_document_ids'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(growable: false),
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
  );

  final String id;
  final String conversationId;
  final String sourceMessageId;
  final String studentName;
  final String subject;
  final String studentMessage;
  final String draftText;
  final String provider;
  final String modelKey;
  final double? confidence;
  final List<String> riskFlags;
  final List<String> sourceDocumentIds;
  final DateTime createdAt;
}

class AiKnowledgeArticle {
  const AiKnowledgeArticle({
    required this.id,
    required this.title,
    required this.category,
    required this.content,
    required this.keywords,
    required this.status,
    required this.updatedAt,
  });

  factory AiKnowledgeArticle.fromJson(Map<String, dynamic> json) =>
      AiKnowledgeArticle(
        id: json['id'] as String,
        title: json['title'] as String,
        category: json['category'] as String,
        content: json['content'] as String,
        keywords: (json['keywords'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(growable: false),
        status: json['status'] as String,
        updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
      );

  final String id;
  final String title;
  final String category;
  final String content;
  final List<String> keywords;
  final String status;
  final DateTime updatedAt;

  bool get isPublished => status == 'published';
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.entityId,
    required this.isRead,
    required this.createdAt,
    this.conversationId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        kind: json['kind'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        entityId: json['entity_id'] as String,
        conversationId: json['conversation_id'] as String?,
        isRead: json['is_read'] as bool,
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      );

  final String id;
  final String kind;
  final String title;
  final String body;
  final String entityId;
  final String? conversationId;
  final bool isRead;
  final DateTime createdAt;
}

class TypingSession {
  TypingSession({
    required SupabaseClient client,
    required String topic,
    required this.userId,
  }) : _client = client,
       _channel = client.channel(
         'typing:$topic',
         opts: const RealtimeChannelConfig(ack: false, self: false),
       ) {
    _channel
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            final nested = payload['payload'];
            final data = nested is Map
                ? Map<String, dynamic>.from(nested)
                : payload;
            if (data['user_id'] == userId) return;
            _remoteTimer?.cancel();
            if (data['typing'] == true) {
              _typing.add(data['name'] as String? ?? 'Someone');
              _remoteTimer = Timer(
                const Duration(milliseconds: 2200),
                () => _typing.add(null),
              );
            } else {
              _typing.add(null);
            }
          },
        )
        .subscribe();
  }

  final SupabaseClient _client;
  final RealtimeChannel _channel;
  final String userId;
  final StreamController<String?> _typing =
      StreamController<String?>.broadcast();
  Timer? _remoteTimer;

  Stream<String?> get remoteTyping => _typing.stream;

  Future<void> send({required String name, required bool typing}) async {
    await _channel.sendBroadcastMessage(
      event: 'typing',
      payload: {'user_id': userId, 'name': name, 'typing': typing},
    );
  }

  Future<void> dispose() async {
    _remoteTimer?.cancel();
    await _client.removeChannel(_channel);
    await _typing.close();
  }
}

class MessagingRepository {
  MessagingRepository(this._client) : _accountId = _client.auth.currentUser?.id;
  final SupabaseClient _client;
  final String? _accountId;
  ReconciledFeed<List<AppNotification>>? _notificationFeed;

  void dispose() => _notificationFeed?.dispose();

  String? get currentUserId => _client.auth.currentUser?.id;

  String? avatarUrl(String? path) => path == null || path.isEmpty
      ? null
      : _client.storage.from('avatars').getPublicUrl(path);

  Future<Map<String, String?>> visibleChatAvatars(
    List<String> senderIds,
  ) async {
    if (senderIds.isEmpty) return const {};
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'list_visible_chat_avatars',
        params: {'target_sender_ids': senderIds},
      );
      return {
        for (final row in rows)
          (row as Map<String, dynamic>)['sender_id'] as String:
              row['avatar_path'] as String?,
      };
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<Map<String, ChatSenderProfile>> visibleChatSenders(
    List<String> senderIds,
  ) async {
    if (senderIds.isEmpty) return const {};
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'list_visible_chat_sender_profiles',
        params: {'target_sender_ids': senderIds},
      );
      return {
        for (final row in rows)
          (row as Map<String, dynamic>)['sender_id'] as String:
              ChatSenderProfile.fromJson(row),
      };
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' || error.code == '42883') {
        final avatars = await visibleChatAvatars(senderIds);
        return {
          for (final entry in avatars.entries)
            entry.key: ChatSenderProfile(fullName: '', avatarPath: entry.value),
        };
      }
      throw MessagingFailure(_friendly(error));
    }
  }

  Stream<List<ChatMessage>> communityMessages() => _client
      .from('community_messages')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: true)
      .map(
        (rows) => chatMessagesOldestFirst(
          rows.map((row) => ChatMessage.fromJson(row)),
        ),
      );

  Stream<List<ChatMessage>> directMessages(String conversationId) => _client
      .from('direct_messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', conversationId)
      .order('created_at', ascending: true)
      .map(
        (rows) => chatMessagesOldestFirst(
          rows.map((row) => ChatMessage.fromJson(row)),
        ),
      );

  Stream<List<ChatReaction>> reactions({String? conversationId}) {
    final direct = conversationId != null;
    final query = _client.from('chat_reactions').stream(primaryKey: ['id']);
    final filtered = direct
        ? query.eq('conversation_id', conversationId)
        : query.eq('scope', 'community');
    return filtered.map(
      (rows) => rows
          .map((row) => ChatReaction.fromJson(row, direct: direct))
          .toList(growable: false),
    );
  }

  Future<void> toggleReaction(
    String messageId,
    String emoji, {
    required bool direct,
  }) => _rpc('toggle_chat_reaction', {
    'target_message_id': messageId,
    'target_direct': direct,
    'reaction_emoji': emoji,
  });

  Stream<List<AppNotification>> notifications() {
    final userId = _accountId;
    if (userId == null) return const Stream.empty();
    _notificationFeed ??= ReconciledFeed<List<AppNotification>>(
      isCurrentAccount: () => currentUserId == userId,
      fetch: () async {
        final result = <AppNotification>[];
        String? beforeTime;
        String? beforeId;
        while (true) {
          if (currentUserId != userId) return <AppNotification>[];
          final rows = await _client
              .rpc<List<dynamic>>(
                'get_my_notifications',
                params: {
                  'before_created_at': beforeTime,
                  'before_id': beforeId,
                },
              )
              .limit(1000);
          result.addAll(
            rows.map(
              (row) => AppNotification.fromJson(row as Map<String, dynamic>),
            ),
          );
          if (rows.length < 1000) return result;
          final last = rows.last as Map<String, dynamic>;
          beforeTime = last['created_at'] as String;
          beforeId = last['id'] as String;
        }
      },
      changes: () => _client
          .from('in_app_notifications')
          .stream(primaryKey: ['id'])
          .eq('recipient_id', userId)
          .order('created_at', ascending: false),
    );
    return _notificationFeed!.stream;
  }

  Future<void> refreshNotifications() async {
    notifications();
    try {
      await _notificationFeed?.refresh();
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    } catch (_) {
      throw const MessagingFailure('Could not sync read status. Try again.');
    }
  }

  Future<void> markVisibleNotificationsRead(Set<String> ids) async {
    if (ids.isEmpty) return;
    final values = ids.toList(growable: false);
    for (var offset = 0; offset < values.length; offset += 500) {
      await _rpc('mark_visible_chat_notifications_read', {
        'target_notification_ids': values.skip(offset).take(500).toList(),
      });
    }
    await refreshNotifications();
  }

  TypingSession typingSession(String topic) {
    final userId = currentUserId;
    if (userId == null) {
      throw const MessagingFailure('Sign in to use live typing status.');
    }
    return TypingSession(client: _client, topic: topic, userId: userId);
  }

  Future<void> markNotificationsRead(
    String kind, {
    String? conversationId,
  }) async {
    await _rpc('mark_chat_notifications_read', {
      'notification_kind': kind,
      'target_conversation_id': conversationId,
    });
    await refreshNotifications();
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _rpc('mark_notification_read', {
      'target_notification_id': notificationId,
    });
    await refreshNotifications();
  }

  Future<void> markContactNotificationsRead(String contactId) => _rpc(
    'mark_contact_chat_notifications_read',
    {'target_user_id': contactId},
  );

  Future<List<ChatContact>> contacts() async {
    try {
      final rows = await _client.rpc<List<dynamic>>('list_chat_contacts');
      return rows
          .map((row) => ChatContact.fromJson(row as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<String> openConversation(String contactId) async {
    try {
      return await _client.rpc<String>(
        'get_or_create_direct_conversation',
        params: {'target_user_id': contactId},
      );
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<String> startNewConversation(
    String contactId, {
    required String subject,
  }) async {
    try {
      return await _client.rpc<String>(
        'start_new_direct_conversation',
        params: {
          'target_user_id': contactId,
          'conversation_subject': subject.trim(),
        },
      );
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<void> resolveConversation(String conversationId) async {
    await _rpc('resolve_direct_conversation', {
      'target_conversation_id': conversationId,
    });
    await refreshNotifications();
  }

  Future<List<AiReviewDraft>> pendingAiReviews() async {
    try {
      final rows = await _client.rpc<List<dynamic>>('list_pending_ai_reviews');
      return rows
          .map((row) => AiReviewDraft.fromJson(row as Map<String, dynamic>))
          .toList(growable: false);
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<List<AiKnowledgeArticle>> aiKnowledgeArticles() async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'list_ai_knowledge_articles',
      );
      return rows
          .map(
            (row) => AiKnowledgeArticle.fromJson(row as Map<String, dynamic>),
          )
          .toList(growable: false);
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<void> saveAiKnowledgeArticle({
    String? id,
    required String title,
    required String category,
    required String content,
    required List<String> keywords,
  }) => _rpc('save_ai_knowledge_article', {
    'target_article_id': id,
    'article_title': title.trim(),
    'article_category': category.trim(),
    'article_content': content.trim(),
    'article_keywords': keywords,
  });

  Future<void> archiveAiKnowledgeArticle(String id) =>
      _rpc('archive_ai_knowledge_article', {'target_article_id': id});

  Future<void> reviewAiDraft({
    required String draftId,
    required String action,
    String? reviewedText,
    String? note,
  }) => _rpc('review_ai_draft', {
    'target_draft_id': draftId,
    'review_action': action,
    'reviewed_text': reviewedText,
    'review_note': note,
  });

  Future<void> sendCommunity(String body) =>
      _rpc('send_community_message', {'message_body': body.trim()});

  Future<void> updateCommunity(String id, String body) => _rpc(
    'update_community_message',
    {'target_message_id': id, 'message_body': body.trim()},
  );

  Future<void> deleteCommunity(String id) =>
      _rpc('delete_community_message', {'target_message_id': id});

  Future<void> sendDirect(String conversationId, String body) async {
    final messageBody = body.trim();
    if (messageBody.isEmpty) {
      throw const MessagingFailure('Enter a message first.');
    }
    try {
      final result = await _client.rpc<Object?>(
        'send_direct_message',
        params: {
          'target_conversation_id': conversationId,
          'message_body': messageBody,
        },
      );
      if (result case {'id': final String messageId}) {
        unawaited(_requestAiDraft(messageId));
      }
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<void> _requestAiDraft(String sourceMessageId) async {
    try {
      await _client.functions.invoke(
        'generate-ai-draft',
        body: {'source_message_id': sourceMessageId},
      );
    } catch (_) {
      // The database-created Mock draft remains available for Staff review.
      // AI generation must never prevent the Student message from being sent.
    }
  }

  Future<ChatAttachment> uploadAttachment({
    required Uint8List bytes,
    required String name,
    required bool isImage,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const MessagingFailure('Sign in to send an attachment.');
    }
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      throw const MessagingFailure('Choose a file between 1 byte and 10 MB.');
    }
    final safeName = name
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final path = '$userId/${DateTime.now().microsecondsSinceEpoch}_$safeName';
    try {
      await _client.storage
          .from('chat-attachments')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              upsert: false,
              contentType: isImage
                  ? _imageMime(name)
                  : 'application/octet-stream',
            ),
          );
      return ChatAttachment(
        path: path,
        name: name,
        type: isImage ? 'image' : 'file',
        size: bytes.length,
      );
    } on StorageException catch (error) {
      throw MessagingFailure(error.message);
    }
  }

  Future<void> sendCommunityAttachment(ChatAttachment attachment) =>
      _rpc('send_community_attachment', {
        'attachment_path': attachment.path,
        'attachment_name': attachment.name,
        'attachment_type': attachment.type,
        'attachment_size': attachment.size,
      });

  Future<void> sendDirectAttachment(
    String conversationId,
    ChatAttachment attachment,
  ) => _rpc('send_direct_attachment', {
    'target_conversation_id': conversationId,
    'attachment_path': attachment.path,
    'attachment_name': attachment.name,
    'attachment_type': attachment.type,
    'attachment_size': attachment.size,
  });

  Future<String?> conversationSubject(String conversationId) async {
    try {
      final row = await _client
          .from('direct_conversations')
          .select('subject')
          .eq('id', conversationId)
          .maybeSingle();
      return row?['subject'] as String?;
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<bool> isConversationOpen(String conversationId) async {
    try {
      final row = await _client
          .from('direct_conversations')
          .select('status')
          .eq('id', conversationId)
          .maybeSingle();
      return row?['status'] == 'open';
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    }
  }

  Future<Uint8List> downloadAttachment(String path) async {
    try {
      return await _client.storage.from('chat-attachments').download(path);
    } on StorageException catch (error) {
      throw MessagingFailure(error.message);
    }
  }

  Future<String?> attachmentUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      return await _client.storage
          .from('chat-attachments')
          .createSignedUrl(path, 3600);
    } on StorageException {
      return null;
    }
  }

  Future<void> updateDirect(String id, String body) => _rpc(
    'update_direct_message',
    {'target_message_id': id, 'message_body': body.trim()},
  );

  Future<void> deleteDirect(String id) =>
      _rpc('delete_direct_message', {'target_message_id': id});

  Future<void> _rpc(String function, Map<String, dynamic> params) async {
    if (_accountId == null || currentUserId != _accountId) {
      throw const MessagingFailure('Your account changed. Reopen this page.');
    }
    if ((params['message_body'] as String?)?.isEmpty == true) {
      throw const MessagingFailure('Enter a message first.');
    }
    try {
      await _client
          .rpc<Object?>(function, params: params)
          .timeout(const Duration(seconds: 12));
    } on PostgrestException catch (error) {
      throw MessagingFailure(_friendly(error));
    } catch (_) {
      throw const MessagingFailure('Could not save changes. Try again.');
    }
  }

  String _friendly(PostgrestException error) {
    final message = error.message.toLowerCase();
    if (message.contains('not authorized')) {
      return 'This message is no longer available to your account.';
    }
    if (message.contains('only available between')) {
      return 'Private chat is available only between students and staff.';
    }
    if (message.contains('function') || message.contains('relation')) {
      return 'The latest messaging database migration has not been installed.';
    }
    return error.message;
  }
}

String _imageMime(String name) {
  final extension = name.split('.').last.toLowerCase();
  return switch (extension) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    _ => 'image/jpeg',
  };
}

final messagingRepositoryProvider = Provider<MessagingRepository?>((ref) {
  ref.watch(backendAccountIdProvider);
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  final repository = MessagingRepository(client);
  ref.onDispose(repository.dispose);
  return repository;
});
