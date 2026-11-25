import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/directional_rim.dart';
import '../data/messaging_repository.dart';

/// Single-contact chat selector inspired by Bencho's Assignees picker.
class ChatContactPicker extends StatefulWidget {
  const ChatContactPicker({
    super.key,
    required this.contacts,
    required this.selected,
    required this.label,
    required this.avatarUrl,
    required this.onSelected,
    this.compact = false,
  });

  final List<ChatContact> contacts;
  final ChatContact? selected;
  final String label;
  final String? Function(String?) avatarUrl;
  final ValueChanged<ChatContact> onSelected;
  final bool compact;

  @override
  State<ChatContactPicker> createState() => _ChatContactPickerState();
}

class _ChatContactPickerState extends State<ChatContactPicker> {
  final MenuController _menu = MenuController();
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final height = MediaQuery.sizeOf(context).height;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return MenuAnchor(
          controller: _menu,
          useRootOverlay: true,
          crossAxisUnconstrained: false,
          onOpen: () => setState(() => _open = true),
          onClose: () => setState(() => _open = false),
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(
              colors.surfaceContainerHigh,
            ),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            side: WidgetStatePropertyAll(
              BorderSide(color: colors.outlineVariant),
            ),
            shape: WidgetStatePropertyAll(
              (Theme.of(context)
                              .extension<AppSemanticTokens>()
                              ?.showcaseEffects ??
                          false) &&
                      !MediaQuery.highContrastOf(context)
                  ? DirectionalCardBorder(
                      accent: Color.lerp(
                        colors.primary,
                        colors.secondary,
                        .32,
                      )!,
                      strength: .75,
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: colors.outlineVariant),
                    )
                  : RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
            ),
            elevation: const WidgetStatePropertyAll(10),
            padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
            minimumSize: WidgetStatePropertyAll(Size(width, 0)),
            maximumSize: WidgetStatePropertyAll(
              Size(width, math.min(360, height * 0.48)),
            ),
          ),
          menuChildren: [
            for (final contact in widget.contacts)
              MenuItemButton(
                key: ValueKey('chat-contact-${contact.id}'),
                onPressed: () {
                  _menu.close();
                  widget.onSelected(contact);
                },
                style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll(Size(0, 56)),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                child: _contactRow(context, contact),
              ),
          ],
          builder: (context, controller, child) => OutlinedButton(
            onPressed: () => _open ? controller.close() : controller.open(),
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              backgroundColor: WidgetStatePropertyAll(
                colors.surfaceContainerHigh,
              ),
              side: WidgetStatePropertyAll(
                BorderSide(
                  color:
                      (Theme.of(context)
                              .extension<AppSemanticTokens>()
                              ?.showcaseEffects ??
                          false)
                      ? colors.primary.withValues(alpha: .55)
                      : colors.outlineVariant,
                ),
              ),
              shape: const WidgetStatePropertyAll(StadiumBorder()),
            ),
            child: Row(
              children: [
                if (widget.selected == null)
                  CircleAvatar(
                    radius: widget.compact ? 14 : 16,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      Icons.person_outline_rounded,
                      color: colors.onPrimaryContainer,
                      size: 18,
                    ),
                  )
                else
                  _ContactAvatar(
                    contact: widget.selected!,
                    imageUrl: widget.avatarUrl(widget.selected!.avatarPath),
                    size: widget.compact ? 28 : 32,
                  ),
                SizedBox(width: widget.compact ? 6 : 9),
                Expanded(
                  child: Text(
                    widget.selected?.fullName ?? widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                if (widget.selected != null && widget.selected!.unreadCount > 0)
                  _UnreadCount(count: widget.selected!.unreadCount),
                const SizedBox(width: 4),
                Icon(
                  _open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _contactRow(BuildContext context, ChatContact contact) {
    final colors = Theme.of(context).colorScheme;
    final selected = contact.id == widget.selected?.id;
    return Semantics(
      selected: selected,
      label:
          '${contact.fullName}, ${contact.email}'
          '${contact.unreadCount > 0 ? ', ${contact.unreadCount} unread messages' : ''}',
      child: ExcludeSemantics(
        child: Row(
          children: [
            _ContactAvatar(
              contact: contact,
              imageUrl: widget.avatarUrl(contact.avatarPath),
              size: 32,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    contact.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    contact.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (contact.unreadCount > 0) ...[
              const SizedBox(width: 8),
              _UnreadCount(count: contact.unreadCount),
            ],
            const SizedBox(width: 10),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: selected ? colors.onSurface : Colors.transparent,
                border: Border.all(
                  color: selected ? colors.onSurface : colors.outline,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: selected
                  ? Icon(Icons.check, size: 15, color: colors.surface)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactAvatar extends StatelessWidget {
  const _ContactAvatar({
    required this.contact,
    required this.imageUrl,
    required this.size,
  });

  final ChatContact contact;
  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = contact.fullName.trim();
    final initial = name.isEmpty
        ? '?'
        : String.fromCharCode(name.runes.first).toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primaryContainer, colors.secondaryContainer],
        ),
      ),
      child: Text(
        initial,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: colors.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    if (imageUrl == null) return fallback;
    return ClipOval(
      child: Image.network(
        imageUrl!,
        width: size,
        height: size,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}

class _UnreadCount extends StatelessWidget {
  const _UnreadCount({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.error,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: colors.onError, fontWeight: FontWeight.w800),
      ),
    );
  }
}
