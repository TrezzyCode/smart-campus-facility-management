import 'dart:async';
import 'dart:io' as io;
import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/notifications/push_registration.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/edge_refresh.dart';
import '../../../core/widgets/showcase_page_backdrop.dart';
import '../../../core/widgets/spring_pressable.dart';
import '../../authentication/application/authentication_providers.dart';
import '../../authentication/data/authentication_repository.dart';
import '../../authentication/domain/campus_profile.dart';
import '../data/campus_service_repository.dart';
import '../data/messaging_repository.dart';
import 'account_workflow.dart';
import 'attendance_scanner_preview.dart';
import 'announcement_workflow.dart';
import 'booking_workflow.dart';
import 'maintenance_workflow.dart';
import 'messaging_workflow.dart';
import 'schedule_workflow.dart';
import 'showcase_home.dart';

enum CampusRole { student, staff }

class CampusShell extends ConsumerStatefulWidget {
  const CampusShell({
    super.key,
    required this.appearance,
    required this.onAppearanceChanged,
  });

  final AppAppearance appearance;
  final ValueChanged<AppAppearance> onAppearanceChanged;

  @override
  ConsumerState<CampusShell> createState() => _CampusShellState();
}

class _CampusShellState extends ConsumerState<CampusShell> {
  int _tab = 0;
  int _overviewRefreshEpoch = 0;
  bool _hasOpenedInbox = false;
  CampusProfile? _profile;
  bool _restoringSession = true;

  @override
  void initState() {
    super.initState();
    PushRegistration.instance.openedKind.addListener(_openPushDestination);
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreSession());
  }

  void _openPushDestination() {
    final pending = PushRegistration.instance.openedKind.value;
    if (!mounted || _profile == null || _restoringSession || pending == null) {
      return;
    }
    PushRegistration.instance.openedKind.value = null;
    setState(() {
      _tab = pending == 'announcement' || pending == 'booking_reminder' ? 1 : 2;
      if (_tab == 2) _hasOpenedInbox = true;
    });
  }

  Future<void> _refreshOverview() async {
    final repository = ref.read(messagingRepositoryProvider);
    if (repository != null) {
      await repository.notifications().first.timeout(
        const Duration(seconds: 12),
      );
    }
    if (mounted) setState(() => _overviewRefreshEpoch++);
  }

  Future<void> _refreshAccount() async {
    final profile = await ref
        .read(authenticationRepositoryProvider)
        ?.restoreProfile();
    if (mounted && profile != null) setState(() => _profile = profile);
  }

  @override
  void dispose() {
    PushRegistration.instance.openedKind.removeListener(_openPushDestination);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authenticationRepositoryProvider);
    final signedInProfile = _profile;
    if (signedInProfile != null && !_restoringSession) {
      final role = signedInProfile.canUse(CampusPortal.student)
          ? CampusRole.student
          : CampusRole.staff;
      void openMessages() {
        setState(() {
          _tab = 2;
          _hasOpenedInbox = true;
        });
      }

      void onProfileChanged(CampusProfile profile) {
        setState(() => _profile = profile);
      }

      return PopScope(
        canPop: _tab == 0,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _tab != 0) setState(() => _tab = 0);
        },
        child: Scaffold(
          extendBody: true,
          body: IndexedStack(
            index: _tab.clamp(0, 3),
            children: [
              _RoleHome(
                key: ValueKey(
                  'home-${signedInProfile.id}-$_overviewRefreshEpoch',
                ),
                role: role,
                profile: signedInProfile,
                appearance: widget.appearance,
                onAppearanceChanged: widget.onAppearanceChanged,
                onOpenMessages: openMessages,
                onOpenServices: () => setState(() => _tab = 1),
                onOpenAccount: () => setState(() => _tab = 3),
                onProfileChanged: onProfileChanged,
                onRefresh: _refreshOverview,
              ),
              _RoleServicesPage(
                key: ValueKey(
                  'services-${signedInProfile.id}-$_overviewRefreshEpoch',
                ),
                role: role,
                profile: signedInProfile,
                appearance: widget.appearance,
                onAppearanceChanged: widget.onAppearanceChanged,
                onOpenMessages: openMessages,
                onProfileChanged: onProfileChanged,
                onRefresh: _refreshOverview,
              ),
              Scaffold(
                appBar: AppBar(title: const Text('Messages')),
                body: ShowcasePageBackdrop(
                  child: SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _hasOpenedInbox
                              ? CampusMessagingWorkflow(
                                  key: ValueKey(signedInProfile.id),
                                  profile: signedInProfile,
                                  active: _tab == 2,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _PageFrame(
                title: 'My account',
                subtitle: 'Profile, password and appearance',
                appearance: widget.appearance,
                onAppearanceChanged: widget.onAppearanceChanged,
                onRefresh: _refreshAccount,
                children: [
                  AccountWorkflow(
                    profile: signedInProfile,
                    onChanged: onProfileChanged,
                  ),
                  OutlinedButton.icon(
                    onPressed: _signOut,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Sign out'),
                  ),
                ],
              ),
            ],
          ),
          bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
              ? null
              : CampusDockNavigationBar(
                  selectedIndex: _tab,
                  destinations: _signedInNavigationDestinations,
                  onSelected: (index) => setState(() {
                    _tab = index;
                    if (index == 2) _hasOpenedInbox = true;
                  }),
                ),
        ),
      );
    }
    final studentSignedIn = _profile?.canUse(CampusPortal.student) ?? false;
    final staffSignedIn = _profile?.canUse(CampusPortal.staff) ?? false;
    final pages = <Widget>[
      _HomePage(
        profile: _profile,
        appearance: widget.appearance,
        onAppearanceChanged: widget.onAppearanceChanged,
        onSelectRole: (role) {
          setState(() => _tab = role == CampusRole.student ? 1 : 2);
        },
      ),
      _restoringSession
          ? const _SessionLoadingPage()
          : studentSignedIn
          ? _RoleHome(
              role: CampusRole.student,
              profile: _profile!,
              appearance: widget.appearance,
              onAppearanceChanged: widget.onAppearanceChanged,
              onOpenMessages: () => setState(() => _tab = 2),
              onOpenServices: () => setState(() => _tab = 1),
              onOpenAccount: () => setState(() => _tab = 3),
              onProfileChanged: (profile) => setState(() => _profile = profile),
            )
          : _RoleLoginPage(
              role: CampusRole.student,
              backendConfigured: repository != null,
              appearance: widget.appearance,
              onAppearanceChanged: widget.onAppearanceChanged,
              onContinue: (email, password, rememberMe) => _signIn(
                email: email,
                password: password,
                rememberMe: rememberMe,
                portal: CampusPortal.student,
              ),
              onForgotPassword: _sendPasswordReset,
            ),
      _restoringSession
          ? const _SessionLoadingPage()
          : staffSignedIn
          ? _RoleHome(
              role: CampusRole.staff,
              profile: _profile!,
              appearance: widget.appearance,
              onAppearanceChanged: widget.onAppearanceChanged,
              onOpenMessages: () => setState(() => _tab = 2),
              onOpenServices: () => setState(() => _tab = 1),
              onOpenAccount: () => setState(() => _tab = 3),
              onProfileChanged: (profile) => setState(() => _profile = profile),
            )
          : _RoleLoginPage(
              role: CampusRole.staff,
              backendConfigured: repository != null,
              appearance: widget.appearance,
              onAppearanceChanged: widget.onAppearanceChanged,
              onContinue: (email, password, rememberMe) => _signIn(
                email: email,
                password: password,
                rememberMe: rememberMe,
                portal: CampusPortal.staff,
              ),
              onForgotPassword: _sendPasswordReset,
            ),
    ];

    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: CampusDockNavigationBar(
        selectedIndex: _tab,
        destinations: _guestNavigationDestinations,
        onSelected: (index) => setState(() => _tab = index),
      ),
    );
  }

  Future<void> _restoreSession() async {
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository == null) {
      if (mounted) setState(() => _restoringSession = false);
      return;
    }

    try {
      final profile = await repository.restoreProfile();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _restoringSession = false;
        if (profile != null) {
          _tab = 0;
          _hasOpenedInbox = false;
        }
      });
      _openPushDestination();
    } on Object {
      if (!mounted) return;
      setState(() => _restoringSession = false);
      _showMessage(
        'The previous session could not be restored. Sign in again.',
      );
    }
  }

  Future<String?> _signIn({
    required String email,
    required String password,
    required bool rememberMe,
    required CampusPortal portal,
  }) async {
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository == null) {
      return 'Supabase is not configured for this run. Add the local configuration to the Android Studio run arguments.';
    }

    try {
      final profile = await repository.signIn(
        email: email,
        password: password,
        portal: portal,
        rememberMe: rememberMe,
      );
      if (!mounted) return 'The sign-in screen is no longer active.';
      setState(() {
        _profile = profile;
        _tab = 0;
        _hasOpenedInbox = false;
      });
      return null;
    } on CampusAuthFailure catch (error) {
      if (!repository.hasSession && mounted) {
        setState(() => _profile = null);
      }
      return error.message;
    } on Object {
      return 'Could not connect to campus authentication. Try again.';
    }
  }

  Future<String?> _sendPasswordReset(String email) async {
    final repository = ref.read(authenticationRepositoryProvider);
    if (repository == null) return 'Supabase is not configured for this run.';
    try {
      await repository.sendPasswordReset(email);
      return null;
    } on CampusAuthFailure catch (error) {
      return error.message;
    } on Object {
      return 'Password recovery is unavailable. Try again.';
    }
  }

  Future<void> _signOut() async {
    final repository = ref.read(authenticationRepositoryProvider);
    try {
      await repository?.signOut();
    } on Object {
      if (mounted) _showMessage('The remote sign-out could not be confirmed.');
    }
    if (mounted) {
      setState(() {
        _profile = null;
        _tab = 0;
        _hasOpenedInbox = false;
      });
    }
  }

  void _showMessage(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}

class _SessionLoadingPage extends StatelessWidget {
  const _SessionLoadingPage();

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator.adaptive());
}

class CampusDockDestination {
  const CampusDockDestination(this.icon, this.label);

  final IconData icon;
  final String label;
}

const _guestNavigationDestinations = [
  CampusDockDestination(Icons.grid_view_rounded, 'Home'),
  CampusDockDestination(Icons.school_outlined, 'Student'),
  CampusDockDestination(Icons.badge_outlined, 'Staff'),
];

const _signedInNavigationDestinations = [
  CampusDockDestination(Icons.home_rounded, 'Home'),
  CampusDockDestination(Icons.grid_view_rounded, 'Services'),
  CampusDockDestination(Icons.forum_outlined, 'Inbox'),
  CampusDockDestination(Icons.person_outline_rounded, 'Account'),
];

class CampusDockNavigationBar extends StatefulWidget {
  const CampusDockNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  final int selectedIndex;
  final List<CampusDockDestination> destinations;
  final ValueChanged<int> onSelected;

  @override
  State<CampusDockNavigationBar> createState() =>
      _CampusDockNavigationBarState();
}

class _CampusDockNavigationBarState extends State<CampusDockNavigationBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _indicatorController;
  double _fromIndex = 0;
  double _toIndex = 0;
  double _dragIndex = 0;
  bool _isDragging = false;
  double _dragVelocity = 0;
  double? _magnifyX;
  int? _touchPointer;

  @override
  void initState() {
    super.initState();
    _fromIndex = widget.selectedIndex.toDouble();
    _toIndex = _fromIndex;
    _dragIndex = _fromIndex;
    _indicatorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didUpdateWidget(covariant CampusDockNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex &&
        !_isDragging &&
        _toIndex != widget.selectedIndex) {
      _animateTo(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _indicatorController.dispose();
    super.dispose();
  }

  double get _animatedIndex {
    if (_isDragging) return _dragIndex;
    return _fromIndex + (_toIndex - _fromIndex) * _indicatorController.value;
  }

  void _animateTo(int index) {
    final target = index.clamp(0, widget.destinations.length - 1).toDouble();
    final current = _animatedIndex;
    _fromIndex = current;
    _toIndex = target;
    _indicatorController
      ..stop()
      ..value = 0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _fromIndex = target;
      _indicatorController.value = 1;
      return;
    }
    _indicatorController.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 380, damping: 39),
        0,
        1,
        0,
      ),
    );
  }

  void _handleDragStart(DragStartDetails details, double width) {
    _indicatorController.stop();
    _dragIndex = width > 0
        ? (details.localPosition.dx / (width / widget.destinations.length) -
                  0.5)
              .clamp(0.0, (widget.destinations.length - 1).toDouble())
        : _animatedIndex;
    _dragVelocity = 0;
    setState(() => _isDragging = true);
  }

  void _handleDragUpdate(DragUpdateDetails details, double width) {
    if (width <= 0) return;
    final segmentWidth = width / widget.destinations.length;
    setState(() {
      _dragIndex = (details.localPosition.dx / segmentWidth - 0.5).clamp(
        0.0,
        (widget.destinations.length - 1).toDouble(),
      );
      _dragVelocity = details.delta.dx / segmentWidth;
    });
  }

  void _handleDragEnd(DragEndDetails details, double width) {
    if (width <= 0) return;
    final releaseVelocity =
        details.velocity.pixelsPerSecond.dx /
        (width / widget.destinations.length);
    final projected = _dragIndex + (releaseVelocity * 0.08).clamp(-0.35, 0.35);
    final target = projected.round().clamp(0, widget.destinations.length - 1);
    setState(() => _isDragging = false);
    _fromIndex = _dragIndex;
    _toIndex = target.toDouble();
    _indicatorController
      ..stop()
      ..value = 0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _fromIndex = _toIndex;
      _indicatorController.value = 1;
    } else {
      final remaining = _toIndex - _fromIndex;
      final springVelocity = remaining.abs() < 0.01
          ? 0.0
          : (releaseVelocity / remaining).clamp(-2.5, 2.5);
      _indicatorController.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 420, damping: 42),
          0,
          1,
          springVelocity,
        ),
      );
    }
    if (target != widget.selectedIndex) widget.onSelected(target);
  }

  void _handleDragCancel() {
    setState(() => _isDragging = false);
    _animateTo(widget.selectedIndex);
  }

  void _setMagnifyX(double? value) {
    if (_magnifyX == value) return;
    setState(() => _magnifyX = value);
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse) return;
    _touchPointer = event.pointer;
    _setMagnifyX(event.localPosition.dx);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer == _touchPointer) {
      _setMagnifyX(event.localPosition.dx);
    }
  }

  void _handlePointerEnd(int pointer) {
    if (pointer != _touchPointer) return;
    _touchPointer = null;
    _setMagnifyX(null);
  }

  double _magnification(int index, double segmentWidth) {
    final x = _magnifyX;
    if (x == null ||
        segmentWidth <= 0 ||
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.highContrastOf(context)) {
      return 0;
    }
    final centre = (index + 0.5) * segmentWidth;
    final distance = ((x - centre).abs() / (segmentWidth * 1.6)).clamp(
      0.0,
      1.0,
    );
    return (1 + cos(pi * distance)) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final clean = AppTheme.isClean(context);
    final highContrast = MediaQuery.highContrastOf(context);
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(18, 0, 18, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: clean && !highContrast ? CleanDepth.raised() : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: highContrast
                  ? 0
                  : clean
                  ? 18
                  : 22,
              sigmaY: highContrast
                  ? 0
                  : clean
                  ? 18
                  : 22,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: highContrast ? scheme.surface : null,
                gradient: highContrast
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          scheme.surface.withValues(
                            alpha: clean
                                ? 0.83
                                : dark
                                ? 0.68
                                : 0.72,
                          ),
                          Color.lerp(
                            scheme.surface,
                            Colors.white,
                            clean ? 0.22 : 0.10,
                          )!.withValues(alpha: clean ? 0.68 : 0.55),
                          scheme.surface.withValues(
                            alpha: clean
                                ? 0.75
                                : dark
                                ? 0.70
                                : 0.76,
                          ),
                        ],
                      ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(
                    alpha: highContrast ? 0.90 : 0.42,
                  ),
                ),
                boxShadow: clean
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark ? 0.35 : 0.10,
                          ),
                          blurRadius: 24,
                          offset: Offset(0, 8),
                        ),
                      ],
              ),
              child: SizedBox(
                height: 64,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth <= 12) {
                      return const SizedBox(height: 64);
                    }
                    return MouseRegion(
                      onHover: (event) => _setMagnifyX(event.localPosition.dx),
                      onExit: (_) {
                        if (_touchPointer == null) _setMagnifyX(null);
                      },
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: _handlePointerDown,
                        onPointerMove: _handlePointerMove,
                        onPointerUp: (event) =>
                            _handlePointerEnd(event.pointer),
                        onPointerCancel: (event) =>
                            _handlePointerEnd(event.pointer),
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragStart: (details) =>
                              _handleDragStart(details, constraints.maxWidth),
                          onHorizontalDragUpdate: (details) =>
                              _handleDragUpdate(details, constraints.maxWidth),
                          onHorizontalDragEnd: (details) =>
                              _handleDragEnd(details, constraints.maxWidth),
                          onHorizontalDragCancel: _handleDragCancel,
                          child: AnimatedBuilder(
                            animation: _indicatorController,
                            builder: (context, child) {
                              final index = _animatedIndex;
                              final segmentWidth =
                                  constraints.maxWidth /
                                  widget.destinations.length;
                              final baseWidth = segmentWidth - 12;
                              final distance = (_toIndex - _fromIndex).abs();
                              final progress = _isDragging
                                  ? 0.0
                                  : sin(pi * _indicatorController.value);
                              final stretch = _isDragging
                                  ? 1 +
                                        (_dragVelocity.abs() * 0.8).clamp(
                                          0.0,
                                          0.24,
                                        )
                                  : 1 + (0.14 + distance * 0.035) * progress;
                              final verticalSqueeze = 1 - (stretch - 1) * 0.28;
                              final selectedMagnification = _magnification(
                                widget.selectedIndex,
                                segmentWidth,
                              );

                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (!highContrast)
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: CustomPaint(
                                          painter: _DockLiquidRimPainter(
                                            light: clean,
                                            accent: Color.lerp(
                                              scheme.primary,
                                              scheme.secondary,
                                              .32,
                                            )!,
                                            highlightX:
                                                _magnifyX ??
                                                (index + 0.5) * segmentWidth,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Align(
                                    alignment: Alignment.center,
                                    child: IgnorePointer(
                                      child: Transform.translate(
                                        offset: Offset(
                                          (index -
                                                  (widget.destinations.length -
                                                          1) /
                                                      2) *
                                              segmentWidth,
                                          -1.5 * selectedMagnification,
                                        ),
                                        child: Transform.scale(
                                          key: const Key('dock-selected-pill'),
                                          alignment: Alignment.center,
                                          scaleX:
                                              stretch *
                                              (1 + .12 * selectedMagnification),
                                          scaleY:
                                              verticalSqueeze *
                                              (1 + .10 * selectedMagnification),
                                          child: SizedBox(
                                            width: baseWidth,
                                            height: 58,
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: clean
                                                    ? null
                                                    : LinearGradient(
                                                        begin:
                                                            Alignment.topLeft,
                                                        end: Alignment
                                                            .bottomRight,
                                                        colors: [
                                                          scheme.primary,
                                                          Color.lerp(
                                                            scheme.primary,
                                                            scheme
                                                                .primaryContainer,
                                                            0.25,
                                                          )!,
                                                        ],
                                                      ),
                                                color: clean
                                                    ? scheme.primary
                                                    : null,
                                                borderRadius:
                                                    BorderRadius.circular(24),
                                                boxShadow: clean
                                                    ? CleanDepth.raised()
                                                    : [
                                                        BoxShadow(
                                                          color: scheme.primary
                                                              .withValues(
                                                                alpha: dark
                                                                    ? 0.28
                                                                    : 0.22,
                                                              ),
                                                          blurRadius: 14,
                                                          offset: const Offset(
                                                            0,
                                                            5,
                                                          ),
                                                        ),
                                                      ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      for (
                                        var item = 0;
                                        item < widget.destinations.length;
                                        item++
                                      )
                                        _NavItem(
                                          icon: widget.destinations[item].icon,
                                          label:
                                              widget.destinations[item].label,
                                          selected:
                                              widget.selectedIndex == item,
                                          magnification: _magnification(
                                            item,
                                            segmentWidth,
                                          ),
                                          onTap: () => widget.onSelected(item),
                                        ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockLiquidRimPainter extends CustomPainter {
  const _DockLiquidRimPainter({
    required this.light,
    required this.accent,
    required this.highlightX,
  });

  final bool light;
  final Color accent;
  final double highlightX;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final radius = min(28.0, size.height / 2);
    final rim = RRect.fromRectAndRadius(
      bounds.deflate(1),
      Radius.circular(radius),
    );
    final focus = (highlightX / size.width).clamp(0.0, 1.0);
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          accent.withValues(alpha: light ? 0.70 : 0.52),
          accent.withValues(alpha: 0.08),
          accent.withValues(alpha: light ? 0.38 : 0.28),
        ],
        stops: [0, focus.clamp(0.15, 0.85), 1],
      ).createShader(bounds);
    canvas.drawRRect(rim, rimPaint);

    final sheen = Rect.fromLTWH(
      (highlightX - 52).clamp(0.0, size.width - 104),
      2,
      104,
      17,
    );
    canvas.drawOval(
      sheen,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: light ? 0.21 : 0.12),
            Colors.transparent,
          ],
        ).createShader(sheen),
    );
  }

  @override
  bool shouldRepaint(covariant _DockLiquidRimPainter oldDelegate) =>
      oldDelegate.light != light ||
      oldDelegate.accent != accent ||
      oldDelegate.highlightX != highlightX;
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.magnification,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final double magnification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: SpringPressable(
        child: Semantics(
          button: true,
          selected: selected,
          label: '$label tab',
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              if (!selected && magnification > 0)
                Positioned.fill(
                  left: 5,
                  right: 5,
                  top: 5,
                  bottom: 5,
                  child: IgnorePointer(
                    child: Transform.scale(
                      key: Key('dock-hover-pill-$label'),
                      scaleX: 1 + .16 * magnification,
                      scaleY: 1 + .10 * magnification,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              scheme.primary.withValues(
                                alpha: .22 * magnification,
                              ),
                              scheme.primary.withValues(
                                alpha: .09 * magnification,
                              ),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(23),
                          border: Border.all(
                            color: scheme.primary.withValues(
                              alpha: .30 * magnification,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.translate(
                        offset: Offset(0, -4 * magnification),
                        child: Transform.scale(
                          alignment: Alignment.bottomCenter,
                          scale: 1 + 0.16 * magnification,
                          child: Icon(
                            icon,
                            key: Key('dock-icon-$label'),
                            size: 20,
                            color: selected
                                ? scheme.onPrimary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        label,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: selected
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage({
    required this.profile,
    required this.onSelectRole,
    required this.appearance,
    required this.onAppearanceChanged,
  });
  final CampusProfile? profile;
  final ValueChanged<CampusRole> onSelectRole;
  final AppAppearance appearance;
  final ValueChanged<AppAppearance> onAppearanceChanged;

  @override
  Widget build(BuildContext context) {
    return _PageFrame(
      title: 'UniServe',
      subtitle: 'Your campus, one clear place.',
      appearance: appearance,
      onAppearanceChanged: onAppearanceChanged,
      children: [
        if (profile?.canUse(CampusPortal.student) ?? false)
          StudentCampusHero(profileName: profile!.fullName)
        else
          _GradientPanel(
            eyebrow: 'UNISERVE',
            title: profile == null
                ? 'Welcome to campus.'
                : 'Hi ${profile!.fullName},\nhave a nice day at campus!',
            body: profile == null
                ? 'Sign in to see your bookings, schedule, and campus updates.'
                : 'Your campus services are ready when you are.',
            icon: Icons.apartment_rounded,
          ),
        const _SectionHeading(
          'Choose your space',
          trailing: 'PERSONALIZED ACCESS',
        ),
        _RoleCard(
          icon: Icons.school_outlined,
          title: 'Student',
          subtitle: 'Bookings, attendance, requests & messages',
          onTap: () => onSelectRole(CampusRole.student),
        ),
        _RoleCard(
          icon: Icons.badge_outlined,
          title: 'Staff',
          subtitle: 'Manage facilities, schedules & student support',
          onTap: () => onSelectRole(CampusRole.staff),
        ),
        const _SectionHeading('Campus at a glance', trailing: 'TODAY'),
        const _InfoCard(
          icon: Icons.event_available_outlined,
          title: 'Your day, simplified',
          body:
              'Schedules and updates appear in the right place for your role.',
        ),
      ],
    );
  }
}

class _RoleHome extends ConsumerWidget {
  const _RoleHome({
    super.key,
    required this.role,
    required this.profile,
    required this.appearance,
    required this.onAppearanceChanged,
    required this.onOpenMessages,
    required this.onOpenServices,
    required this.onOpenAccount,
    required this.onProfileChanged,
    this.onRefresh,
  });
  final CampusRole role;
  final CampusProfile profile;
  final AppAppearance appearance;
  final ValueChanged<AppAppearance> onAppearanceChanged;
  final VoidCallback onOpenMessages;
  final VoidCallback onOpenServices;
  final VoidCallback onOpenAccount;
  final ValueChanged<CampusProfile> onProfileChanged;
  final Future<void> Function()? onRefresh;

  bool get isStudent => role == CampusRole.student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = isStudent ? _studentActions : _staffActions;
    final authentication = ref.watch(authenticationRepositoryProvider);
    final messaging = ref.watch(messagingRepositoryProvider);
    final avatarUrl = authentication?.avatarUrl(profile.avatarPath);
    return _NotificationHost(
      repository: messaging,
      onOpen: (notification) {
        unawaited(messaging?.markNotificationRead(notification.id));
        if (notification.kind == 'announcement' ||
            notification.kind == 'booking_reminder') {
          final action = actions.firstWhere(
            (item) =>
                item.kind ==
                (notification.kind == 'announcement'
                    ? 'announcements'
                    : 'booking'),
          );
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _ServicePage(
                action: action,
                role: role,
                profile: profile,
                onProfileChanged: onProfileChanged,
              ),
            ),
          );
        } else {
          onOpenMessages();
        }
      },
      builder: (counts) => ValueListenableBuilder<bool>(
        valueListenable: AppTheme.showcaseLayoutEnabled,
        builder: (context, showcase, _) {
          if (showcase) {
            return ShowcaseHome(
              name: profile.fullName.split(' ').first,
              isStudent: isStudent,
              messageCount: counts.messages,
              announcementCount: counts.announcements,
              avatar: _AvatarBadge(
                label: profile.role == CampusAccountRole.admin
                    ? 'AD'
                    : isStudent
                    ? 'ST'
                    : 'SF',
                imageUrl: avatarUrl,
              ),
              logo: const _CampusLogo(size: 44),
              onOpenAccount: onOpenAccount,
              onOpenServices: onOpenServices,
              onOpenMessages: onOpenMessages,
              onRefresh: onRefresh,
              onAction: (kind) {
                if (kind == 'messages') {
                  onOpenMessages();
                  return;
                }
                final action = actions.firstWhere((item) => item.kind == kind);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _ServicePage(
                      action: action,
                      role: role,
                      profile: profile,
                      onProfileChanged: onProfileChanged,
                    ),
                  ),
                );
              },
            );
          }
          return _PageFrame(
            title: 'Hi, ${profile.fullName.split(' ').first}',
            subtitle: profile.role == CampusAccountRole.admin
                ? 'Campus administration'
                : isStudent
                ? 'Your campus day'
                : 'Your campus workday',
            trailing: IconButton(
              tooltip: 'Open account',
              onPressed: onOpenAccount,
              icon: _AvatarBadge(
                label: profile.role == CampusAccountRole.admin
                    ? 'AD'
                    : isStudent
                    ? 'ST'
                    : 'SF',
                imageUrl: avatarUrl,
              ),
            ),
            appearance: appearance,
            onAppearanceChanged: onAppearanceChanged,
            onRefresh: onRefresh,
            children: [
              _TodaySummaryCard(
                messageCount: counts.messages,
                announcementCount: counts.announcements,
                onOpen: () {
                  if (counts.messages > 0) {
                    onOpenMessages();
                    return;
                  }
                  final action = actions.firstWhere(
                    (item) =>
                        item.kind ==
                        (counts.announcements > 0
                            ? 'announcements'
                            : 'schedule'),
                  );
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _ServicePage(
                        action: action,
                        role: role,
                        profile: profile,
                        onProfileChanged: onProfileChanged,
                      ),
                    ),
                  );
                },
              ),
              const _SectionHeading('Quick actions', trailing: ''),
              LayoutBuilder(
                builder: (context, constraints) {
                  final quickKinds = isStudent
                      ? const [
                          'booking',
                          'attendance',
                          'maintenance',
                          'messages',
                        ]
                      : const [
                          'maintenance',
                          'schedule',
                          'announcements',
                          'messages',
                        ];
                  final width = (constraints.maxWidth - 12) / 2;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: quickKinds.map((kind) {
                      final action = actions.firstWhere(
                        (item) => item.kind == kind,
                      );
                      return SizedBox(
                        width: width,
                        child: _QuickActionCard(
                          action: action,
                          unreadCount: kind == 'messages' ? counts.messages : 0,
                          onTap: () {
                            if (kind == 'messages') {
                              onOpenMessages();
                              return;
                            }
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => _ServicePage(
                                  action: action,
                                  role: role,
                                  profile: profile,
                                  onProfileChanged: onProfileChanged,
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const _SectionHeading('More services', trailing: ''),
              ...actions
                  .where(
                    (action) =>
                        !(isStudent
                                ? const [
                                    'booking',
                                    'attendance',
                                    'maintenance',
                                    'messages',
                                  ]
                                : const [
                                    'maintenance',
                                    'schedule',
                                    'announcements',
                                    'messages',
                                  ])
                            .contains(action.kind),
                  )
                  .map(
                    (action) => _ServiceCard(
                      action: action,
                      role: role,
                      profile: profile,
                      onProfileChanged: onProfileChanged,
                      onOpenMessages: onOpenMessages,
                      onOpenAccount: onOpenAccount,
                      unreadCount: action.kind == 'announcements'
                          ? counts.announcements
                          : 0,
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _TodaySummaryCard extends StatelessWidget {
  const _TodaySummaryCard({
    required this.messageCount,
    required this.announcementCount,
    required this.onOpen,
  });

  final int messageCount;
  final int announcementCount;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clean = AppTheme.isClean(context);
    final hasMessages = messageCount > 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: clean ? const Color(0xFF3A332D) : colors.primaryContainer,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Today',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: clean ? Colors.white : colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                hasMessages
                    ? '$messageCount unread ${messageCount == 1 ? 'message' : 'messages'}'
                    : 'No unread messages',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: clean ? Colors.white : colors.onPrimaryContainer,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                announcementCount > 0
                    ? '$announcementCount new ${announcementCount == 1 ? 'announcement' : 'announcements'}'
                    : 'Check your schedule and campus updates.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: clean ? Colors.white : colors.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                hasMessages
                    ? 'Open inbox  →'
                    : announcementCount > 0
                    ? 'View announcements  →'
                    : 'View schedule  →',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: clean ? Colors.white : colors.onPrimaryContainer,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.action,
    required this.onTap,
    this.unreadCount = 0,
  });

  final _ServiceAction action;
  final VoidCallback onTap;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clean = AppTheme.isClean(context);
    final content = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 96),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text(unreadCount > 99 ? '99+' : '$unreadCount'),
                  child: Icon(
                    action.icon,
                    color: clean
                        ? AppTheme.cleanIconColor(action.kind)
                        : colors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  action.title,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return clean
        ? SpringPressable(
            child: GlassSurface(radius: 20, interactive: true, child: content),
          )
        : Card(clipBehavior: Clip.antiAlias, child: content);
  }
}

class _RoleServicesPage extends ConsumerWidget {
  const _RoleServicesPage({
    super.key,
    required this.role,
    required this.profile,
    required this.appearance,
    required this.onAppearanceChanged,
    required this.onOpenMessages,
    required this.onProfileChanged,
    this.onRefresh,
  });

  final CampusRole role;
  final CampusProfile profile;
  final AppAppearance appearance;
  final ValueChanged<AppAppearance> onAppearanceChanged;
  final VoidCallback onOpenMessages;
  final ValueChanged<CampusProfile> onProfileChanged;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = role == CampusRole.student
        ? _studentActions
        : _staffActions;
    final repository = ref.watch(messagingRepositoryProvider);
    return StreamBuilder<List<AppNotification>>(
      stream: repository?.notifications(),
      builder: (context, snapshot) {
        final unread =
            snapshot.data?.where((item) => !item.isRead) ??
            const Iterable<AppNotification>.empty();
        return _PageFrame(
          title: 'Services',
          subtitle: profile.role == CampusAccountRole.admin
              ? 'Campus administration'
              : role == CampusRole.student
              ? 'Find the campus service you need.'
              : 'Manage campus requests and schedules.',
          appearance: appearance,
          onAppearanceChanged: onAppearanceChanged,
          onRefresh: onRefresh,
          children: actions
              .where((action) => action.kind != 'account')
              .map(
                (action) => _ServiceCard(
                  action: action,
                  role: role,
                  profile: profile,
                  onProfileChanged: onProfileChanged,
                  onOpenMessages: onOpenMessages,
                  unreadCount: unread.where((item) {
                    if (action.kind == 'messages') {
                      return item.kind == 'community_message' ||
                          item.kind == 'direct_message';
                    }
                    return action.kind == 'announcements' &&
                        item.kind == 'announcement';
                  }).length,
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _UnreadCounts {
  const _UnreadCounts({this.messages = 0, this.announcements = 0});
  final int messages;
  final int announcements;
}

class _NotificationHost extends StatefulWidget {
  const _NotificationHost({
    required this.repository,
    required this.builder,
    required this.onOpen,
  });

  final MessagingRepository? repository;
  final Widget Function(_UnreadCounts counts) builder;
  final ValueChanged<AppNotification> onOpen;

  @override
  State<_NotificationHost> createState() => _NotificationHostState();
}

class _NotificationHostState extends State<_NotificationHost> {
  StreamSubscription<List<AppNotification>>? _subscription;
  OverlayEntry? _banner;
  Timer? _bannerTimer;
  Set<String> _known = const {};
  _UnreadCounts _counts = const _UnreadCounts();
  bool _initialSnapshot = true;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(covariant _NotificationHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) _listen();
  }

  void _listen() {
    _subscription?.cancel();
    _dismissBanner();
    _known = const {};
    _initialSnapshot = true;
    final repository = widget.repository;
    if (repository == null) return;
    _subscription = repository.notifications().listen(
      _handleNotifications,
      onError: (_) {
        // Migration 10 is additive; the rest of the dashboard stays available.
      },
    );
  }

  void _handleNotifications(List<AppNotification> notifications) {
    final unread = notifications.where((item) => !item.isRead).toList();
    final counts = _UnreadCounts(
      messages: unread
          .where(
            (item) =>
                item.kind == 'community_message' ||
                item.kind == 'direct_message',
          )
          .length,
      announcements: unread.where((item) => item.kind == 'announcement').length,
    );
    final currentIds = notifications.map((item) => item.id).toSet();
    final fresh = unread.where((item) => !_known.contains(item.id)).toList();
    if (mounted) setState(() => _counts = counts);
    if (!_initialSnapshot && fresh.isNotEmpty && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showBanner(fresh.first);
      });
    }
    _initialSnapshot = false;
    _known = currentIds;
  }

  void _showBanner(AppNotification notification) {
    _dismissBanner();
    final entry = OverlayEntry(
      builder: (overlayContext) => Positioned(
        top: MediaQuery.paddingOf(overlayContext).top + 12,
        left: 16,
        right: 16,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: NotificationToast(
              notification: notification,
              onOpen: () {
                _dismissBanner();
                unawaited(
                  widget.repository?.markNotificationRead(notification.id),
                );
                widget.onOpen(notification);
              },
              onDismiss: _dismissBanner,
            ),
          ),
        ),
      ),
    );
    _banner = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
    _bannerTimer = Timer(const Duration(seconds: 6), _dismissBanner);
  }

  void _dismissBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    _banner?.remove();
    _banner?.dispose();
    _banner = null;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _dismissBanner();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_counts);
}

@visibleForTesting
class NotificationToast extends StatefulWidget {
  const NotificationToast({
    super.key,
    required this.notification,
    required this.onOpen,
    required this.onDismiss,
  });

  final AppNotification notification;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  State<NotificationToast> createState() => _NotificationToastState();
}

class _NotificationToastState extends State<NotificationToast> {
  double _dragOffset = 0;
  bool _dragging = false;

  void _resetDrag() {
    if (!mounted) return;
    setState(() {
      _dragging = false;
      _dragOffset = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final glass = !MediaQuery.highContrastOf(context);
    final kind = widget.notification.kind;
    final label = kind == 'announcement'
        ? 'Announcement'
        : kind == 'booking_reminder'
        ? 'Booking reminder'
        : kind == 'community_message'
        ? 'Community'
        : 'Message';
    final icon = kind == 'announcement'
        ? Icons.campaign_outlined
        : kind == 'booking_reminder'
        ? Icons.event_available_outlined
        : Icons.chat_bubble_outline_rounded;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, (1 - progress) * -12),
          child: child,
        ),
      ),
      child: GestureDetector(
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (details) => setState(() {
          _dragOffset = (_dragOffset + details.delta.dx).clamp(-120.0, 120.0);
        }),
        onHorizontalDragEnd: (details) {
          if (_dragOffset.abs() >= 64 ||
              (details.primaryVelocity ?? 0).abs() >= 600) {
            widget.onDismiss();
          } else {
            _resetDrag();
          }
        },
        onHorizontalDragCancel: _resetDrag,
        child: AnimatedContainer(
          duration: _dragging || reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(_dragOffset, 0, 0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: dark ? 0.34 : 0.17),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: glass ? 14 : 0,
                  sigmaY: glass ? 14 : 0,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: glass ? null : colors.surfaceContainerHigh,
                    gradient: glass
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              colors.surfaceContainerHigh.withValues(
                                alpha: dark ? 0.88 : 0.94,
                              ),
                              colors.surfaceContainerHigh.withValues(
                                alpha: dark ? 0.78 : 0.87,
                              ),
                              colors.primaryContainer.withValues(
                                alpha: dark ? 0.76 : 0.82,
                              ),
                            ],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: glass
                          ? Colors.white.withValues(alpha: dark ? 0.25 : 0.82)
                          : colors.outlineVariant,
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: widget.onOpen,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                icon,
                                color: colors.onPrimaryContainer,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    label,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.notification.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: colors.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    widget.notification.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Dismiss notification',
                              onPressed: widget.onDismiss,
                              icon: const Icon(Icons.close_rounded, size: 20),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                            ),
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
      ),
    );
  }
}

class _RoleLoginPage extends StatefulWidget {
  const _RoleLoginPage({
    required this.role,
    required this.backendConfigured,
    required this.onContinue,
    required this.onForgotPassword,
    required this.appearance,
    required this.onAppearanceChanged,
  });

  final CampusRole role;
  final bool backendConfigured;
  final Future<String?> Function(String email, String password, bool rememberMe)
  onContinue;
  final Future<String?> Function(String email) onForgotPassword;
  final AppAppearance appearance;
  final ValueChanged<AppAppearance> onAppearanceChanged;

  @override
  State<_RoleLoginPage> createState() => _RoleLoginPageState();
}

class _RoleLoginPageState extends State<_RoleLoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _submitting = false;
  bool _resettingPassword = false;

  bool get isStudent => widget.role == CampusRole.student;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _PageFrame(
      title: isStudent ? 'Student sign in' : 'Staff sign in',
      subtitle: isStudent
          ? 'Use your campus account to continue.'
          : 'Sign in with your staff account.',
      trailing: _AvatarBadge(label: isStudent ? 'ST' : 'SF'),
      appearance: widget.appearance,
      onAppearanceChanged: widget.onAppearanceChanged,
      children: [
        _GradientPanel(
          eyebrow: isStudent ? 'STUDENT ACCESS' : 'STAFF ACCESS',
          title: isStudent ? 'Welcome back.' : 'Welcome to your workspace.',
          body: isStudent
              ? 'Your bookings, attendance, and campus conversations are waiting.'
              : 'Manage campus services and respond to student requests.',
          icon: isStudent ? Icons.school_outlined : Icons.badge_outlined,
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _email,
                  enabled: !_submitting && !_resettingPassword,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Campus email',
                    hintText: 'name@campus.edu',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _password,
                  enabled: !_submitting && !_resettingPassword,
                  obscureText: _obscurePassword,
                  onSubmitted: (_) {
                    if (!_submitting && widget.backendConfigured) _continue();
                  },
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Show password'
                          : 'Hide password',
                      onPressed: _submitting || _resettingPassword
                          ? null
                          : () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 300;
                    final forgotPassword = TextButton(
                      onPressed:
                          widget.backendConfigured &&
                              !_submitting &&
                              !_resettingPassword
                          ? _forgotPassword
                          : null,
                      child: Text(
                        _resettingPassword ? 'Sending…' : 'Forgot password?',
                      ),
                    );

                    final rememberMe = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SpringPressable(
                          enabled: !_submitting && !_resettingPassword,
                          child: Checkbox(
                            value: _rememberMe,
                            visualDensity: VisualDensity.compact,
                            onChanged: _submitting || _resettingPassword
                                ? null
                                : (value) => setState(
                                    () => _rememberMe = value ?? false,
                                  ),
                          ),
                        ),
                        const Text('Remember me'),
                      ],
                    );

                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          rememberMe,
                          Align(
                            alignment: Alignment.centerRight,
                            child: forgotPassword,
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [rememberMe, const Spacer(), forgotPassword],
                    );
                  },
                ),
                const SizedBox(height: 8),
                _PrimaryAction(
                  label: _submitting
                      ? 'Signing in…'
                      : isStudent
                      ? 'Continue as student'
                      : 'Continue as staff',
                  onPressed: widget.backendConfigured && !_submitting
                      ? _continue
                      : null,
                ),
                const SizedBox(height: 12),
                Text(
                  widget.backendConfigured
                      ? 'Secure sign-in is connected to the campus database.'
                      : 'Supabase is not configured for this run.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _continue() async {
    if (!_email.text.trim().contains('@') || _password.text.isEmpty) {
      _showMessage('Enter your campus email and password to continue.');
      return;
    }
    setState(() => _submitting = true);
    final error = await widget.onContinue(
      _email.text,
      _password.text,
      _rememberMe,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) _showMessage(error);
  }

  Future<void> _forgotPassword() async {
    if (!_email.text.trim().contains('@')) {
      _showMessage('Enter your campus email first.');
      return;
    }
    setState(() => _resettingPassword = true);
    final error = await widget.onForgotPassword(_email.text);
    if (!mounted) return;
    setState(() => _resettingPassword = false);
    _showMessage(
      error ?? 'Password recovery instructions were sent to your email.',
    );
  }

  void _showMessage(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}

class _ServiceAction {
  const _ServiceAction(this.title, this.description, this.icon, this.kind);
  final String title;
  final String description;
  final IconData icon;
  final String kind;
}

const _studentActions = [
  _ServiceAction(
    'Book a space',
    'Find a room that fits',
    Icons.meeting_room_outlined,
    'booking',
  ),
  _ServiceAction(
    'Check in',
    'Scan or enter a code',
    Icons.qr_code_scanner_rounded,
    'attendance',
  ),
  _ServiceAction(
    'Report an issue',
    'Tell facilities what needs fixing',
    Icons.handyman_outlined,
    'maintenance',
  ),
  _ServiceAction(
    'Schedule',
    'See events and updates',
    Icons.calendar_month_outlined,
    'schedule',
  ),
  _ServiceAction(
    'Announcements',
    'Important campus messages',
    Icons.campaign_outlined,
    'announcements',
  ),
  _ServiceAction(
    'Messages',
    'Chat with staff or students',
    Icons.chat_bubble_outline_rounded,
    'messages',
  ),
  _ServiceAction(
    'My account',
    'Profile and role access',
    Icons.person_outline_rounded,
    'account',
  ),
];

const _staffActions = [
  _ServiceAction(
    'Bookings',
    'Review and manage spaces',
    Icons.meeting_room_outlined,
    'booking',
  ),
  _ServiceAction(
    'Attendance',
    'Host a check-in session',
    Icons.qr_code_2_rounded,
    'attendance',
  ),
  _ServiceAction(
    'Maintenance',
    'Assign and update requests',
    Icons.handyman_outlined,
    'maintenance',
  ),
  _ServiceAction(
    'Schedule',
    'Create the weekly routine',
    Icons.calendar_month_outlined,
    'schedule',
  ),
  _ServiceAction(
    'Announcements',
    'Publish important updates',
    Icons.campaign_outlined,
    'announcements',
  ),
  _ServiceAction(
    'Messages',
    'Support students and teams',
    Icons.forum_outlined,
    'messages',
  ),
  _ServiceAction(
    'My account',
    'Profile and account settings',
    Icons.person_outline_rounded,
    'account',
  ),
];

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.action,
    required this.role,
    required this.profile,
    required this.onProfileChanged,
    required this.onOpenMessages,
    this.onOpenAccount,
    this.unreadCount = 0,
  });
  final _ServiceAction action;
  final CampusRole role;
  final CampusProfile profile;
  final ValueChanged<CampusProfile> onProfileChanged;
  final VoidCallback onOpenMessages;
  final VoidCallback? onOpenAccount;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clean = AppTheme.isClean(context);
    final iconColor = clean
        ? AppTheme.cleanIconColor(action.kind)
        : colors.onPrimaryContainer;
    return SpringPressable(
      child: GlassSurface(
        radius: 20,
        interactive: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _open(context),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: clean
                              ? iconColor.withValues(alpha: 0.10)
                              : colors.primaryContainer,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Icon(action.icon, color: iconColor),
                      ),
                      if (unreadCount > 0)
                        Positioned(
                          right: -7,
                          top: -7,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            height: 22,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: colors.error,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: colors.surface,
                                width: 2,
                              ),
                            ),
                            child: Text(
                              unreadCount > 99 ? '99+' : '$unreadCount',
                              style: TextStyle(
                                color: colors.onError,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          action.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          action.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: clean ? colors.onSurfaceVariant : colors.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    if (action.kind == 'messages') {
      onOpenMessages();
      return;
    }
    if (action.kind == 'account' && onOpenAccount != null) {
      onOpenAccount!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ServicePage(
          action: action,
          role: role,
          profile: profile,
          onProfileChanged: onProfileChanged,
        ),
      ),
    );
  }
}

class _ServicePage extends ConsumerStatefulWidget {
  const _ServicePage({
    required this.action,
    required this.role,
    required this.profile,
    required this.onProfileChanged,
  });
  final _ServiceAction action;
  final CampusRole role;
  final CampusProfile profile;
  final ValueChanged<CampusProfile> onProfileChanged;

  @override
  ConsumerState<_ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends ConsumerState<_ServicePage> {
  final Map<String, TextEditingController> _controllers = {};
  bool _submitted = false;
  bool _scannerActive = false;
  bool _attendanceSubmitting = false;
  String? _attendanceCode;
  String? _attendanceSessionId;
  DateTime? _attendanceExpiresAt;
  String? _attendanceLocation;
  String? _attendanceSchedule;
  String? _attendanceScheduleId;
  bool _attendanceOptionsLoading = false;
  String? _attendanceOptionsError;
  List<CampusSchedule> _attendanceSchedules = const [];
  String _deviceName = 'This device';
  String _deviceIp = 'Unavailable';
  String? _studentSessionLocation;
  String? _studentSessionSchedule;
  int _secondsRemaining = 900;
  Timer? _attendanceTimer;
  bool get isStudent => widget.role == CampusRole.student;

  @override
  void initState() {
    super.initState();
    if (widget.action.kind == 'attendance' && !isStudent) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadAttendanceOptions(),
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _attendanceTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.action.title)),
      body: ShowcasePageBackdrop(
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: EdgeInsets.all(constraints.maxWidth > 700 ? 28 : 18),
                children: [
                  if (widget.action.kind != 'booking' &&
                      widget.action.kind != 'schedule') ...[
                    _GradientPanel(
                      eyebrow: isStudent
                          ? 'STUDENT SERVICE'
                          : 'STAFF WORKSPACE',
                      title: _pageTitle,
                      body: _pageDescription,
                      icon: widget.action.icon,
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (_submitted)
                    _SuccessPanel(title: _successTitle, body: _successBody),
                  if (!_submitted) ..._buildWorkflow(context, colors),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String get _pageTitle => switch (widget.action.kind) {
    'booking' => isStudent ? 'Find your next space.' : 'Booking requests',
    'attendance' =>
      isStudent ? 'Check in to campus.' : 'Start an attendance session.',
    'maintenance' =>
      isStudent ? 'Something needs attention?' : 'Maintenance requests',
    'schedule' =>
      isStudent ? 'Your campus schedule.' : 'Plan and publish updates.',
    'announcements' =>
      isStudent ? 'Important campus updates.' : 'Publish an announcement.',
    'messages' =>
      isStudent
          ? 'Stay connected.'
          : widget.profile.role == CampusAccountRole.admin
          ? 'Moderate the student community.'
          : 'Private student support.',
    _ => isStudent ? 'Your campus profile.' : 'People & access.',
  };

  String get _pageDescription => switch (widget.action.kind) {
    'booking' =>
      isStudent
          ? 'Choose a room and time.'
          : 'Review requests and facility availability.',
    'attendance' =>
      isStudent
          ? 'Scan the session QR code or enter the six-digit code shared by staff.'
          : 'Choose a location and time, then generate a code for the session.',
    'maintenance' =>
      isStudent
          ? 'Send the location and a short description to the campus team.'
          : 'Assign issues to the right team and keep students informed.',
    'schedule' =>
      isStudent
          ? 'Your weekly classes and their campus locations.'
          : 'Create and manage weekly classes.',
    'announcements' =>
      isStudent
          ? 'Read important messages published by campus staff.'
          : 'Publish important information directly to every student homepage.',
    'messages' =>
      isStudent
          ? 'Join the student community or privately message a staff account.'
          : widget.profile.role == CampusAccountRole.admin
          ? 'Review the student-only community and remove inappropriate messages.'
          : 'Select a student account and continue a private conversation.',
    _ =>
      isStudent
          ? 'Manage your profile and see your campus access.'
          : 'Manage student and staff access to campus services.',
  };

  String get _successTitle => switch (widget.action.kind) {
    'attendance' => isStudent ? 'Check-in recorded' : 'Session is ready',
    'booking' => isStudent ? 'Request sent' : 'Booking updated',
    'maintenance' => isStudent ? 'Report received' : 'Request updated',
    'schedule' => 'Schedule saved',
    'messages' => 'Message sent',
    _ => 'Changes saved',
  };

  String get _successBody => switch (widget.action.kind) {
    'attendance' =>
      isStudent
          ? 'Your attendance has been added.\n${_studentSessionLocation ?? 'Session location unavailable'}\n${_studentSessionSchedule ?? 'Session time unavailable'}\nDevice: $_deviceName\nLocal IP: $_deviceIp'
          : 'Share the QR code with students. The selected location and schedule are linked to this session.',
    'booking' =>
      isStudent
          ? 'You can follow its status in your bookings.'
          : 'The booking status has been updated for the student.',
    'maintenance' =>
      isStudent
          ? 'Facilities can now review and assign your report.'
          : 'The student will see this update in their request status.',
    'schedule' => 'This update is now visible in the campus schedule.',
    'messages' => 'Your conversation has been updated.',
    _ => 'Your update has been saved.',
  };

  List<Widget> _buildWorkflow(BuildContext context, ColorScheme colors) {
    switch (widget.action.kind) {
      case 'booking':
        return const [CampusBookingWorkflow()];
      case 'attendance':
        if (isStudent) {
          return [
            OutlinedButton.icon(
              onPressed: _showAttendanceToday,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Attendance today'),
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                boxShadow: AppTheme.isClean(context)
                    ? CleanDepth.raised()
                    : [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: 0.12),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: SizedBox(
                  height: 230,
                  child: _scannerActive
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            MobileScanner(onDetect: _handleScannedCode),
                            IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.45),
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.55),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 16,
                              left: 16,
                              child: Text(
                                'SCAN SESSION QR',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Colors.white,
                                      letterSpacing: 1.4,
                                    ),
                              ),
                            ),
                            Center(
                              child: Container(
                                width: 172,
                                height: 142,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: colors.primary,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 14,
                              left: 12,
                              right: 12,
                              child: Text(
                                'Align the session QR inside the frame',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: Colors.white),
                              ),
                            ),
                          ],
                        )
                      : const AttendanceScannerPreview(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => _scannerActive = !_scannerActive),
              icon: Icon(
                _scannerActive
                    ? Icons.close_rounded
                    : Icons.camera_alt_outlined,
              ),
              label: Text(
                _scannerActive ? 'Close camera scanner' : 'Open camera scanner',
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Enter your attendance code',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Enter the 6-digit code shared by your staff member.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            _AttendanceCodePad(
              code: _valueFor('Session code'),
              onDigit: _appendAttendanceDigit,
              onBackspace: _removeAttendanceDigit,
            ),
            const SizedBox(height: 14),
            _PrimaryAction(
              label: _attendanceSubmitting ? 'Checking in…' : 'Check in',
              onPressed:
                  !_attendanceSubmitting &&
                      RegExp(r'^\d{6}$')
                          .hasMatch(_valueFor('Session code').trim())
                  ? _submit
                  : null,
            ),
          ];
        }
        return [
          const _SectionHeading('Session setup', trailing: 'STAFF ONLY'),
          if (_attendanceOptionsLoading)
            const Center(child: CircularProgressIndicator.adaptive()),
          if (_attendanceOptionsError != null) ...[
            _InfoCard(
              icon: Icons.cloud_off_outlined,
              title: 'Attendance setup unavailable',
              body: _attendanceOptionsError!,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _loadAttendanceOptions,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
          if (!_attendanceOptionsLoading && _attendanceOptionsError == null)
            DropdownButtonFormField<String>(
              initialValue: _attendanceScheduleId,
              decoration: const InputDecoration(
                labelText: 'Select your scheduled class',
                prefixIcon: Icon(Icons.schedule_outlined),
              ),
              items: _attendanceSchedules
                  .map(
                    (item) => DropdownMenuItem<String>(
                      value: item.id,
                      child: Text(
                        '${item.title} · ${item.timeLabel} · ${item.roomCode}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() {
                _attendanceScheduleId = value;
                _attendanceLocation = null;
                _attendanceSchedule = null;
              }),
            ),
          if (!_attendanceOptionsLoading &&
              _attendanceOptionsError == null &&
              _attendanceScheduleId != null) ...[
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final selected = _attendanceSchedules.firstWhere(
                  (item) => item.id == _attendanceScheduleId,
                );
                return _InfoCard(
                  icon: Icons.auto_awesome_outlined,
                  title: selected.locationLabel,
                  body:
                      '${selected.timeLabel}\nTeacher · ${selected.teacherName}\nLocation and time are taken from the schedule automatically.',
                );
              },
            ),
          ],
          const SizedBox(height: 16),
          _PrimaryAction(
            label: _attendanceCode == null
                ? 'Generate code'
                : 'Generate new code',
            onPressed:
                _attendanceScheduleId == null || _attendanceOptionsLoading
                ? null
                : _generateAttendanceCode,
          ),
          if (_attendanceCode == null) ...[
            const SizedBox(height: 14),
            const _InfoCard(
              icon: Icons.qr_code_2_rounded,
              title: 'No active attendance session',
              body: 'Select a scheduled class before sharing a code with its enrolled students.',
            ),
          ] else ...[
            const SizedBox(height: 16),
            _InfoCard(
              icon: Icons.link_rounded,
              title: _attendanceLocation!,
              body:
                  '${_attendanceSchedule!}\nThis code is linked to this session.',
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                children: [
                  QrImageView(
                    data: _attendanceCode!,
                    version: QrVersions.auto,
                    size: 148,
                    backgroundColor: Colors.white,
                    semanticsLabel: 'Attendance code $_attendanceCode',
                  ),
                  Text(
                    '${_attendanceCode!.substring(0, 3)} ${_attendanceCode!.substring(3)}',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      letterSpacing: 8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Expires in ${_formatCountdown(_secondsRemaining)}'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copyAttendanceCode,
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy code'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _refreshAttendanceCode,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('New code'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _PrimaryAction(
              label: 'End session',
              onPressed: _endAttendanceSession,
            ),
          ],
        ];
      case 'maintenance':
        return [CampusMaintenanceWorkflow(isStaff: !isStudent)];
      case 'schedule':
        return [CampusScheduleWorkflow(isStaff: !isStudent)];
      case 'announcements':
        return [CampusAnnouncementsWorkflow(isStaff: !isStudent)];
      case 'messages':
        return [CampusMessagingWorkflow(profile: widget.profile)];
      default:
        return [
          AccountWorkflow(
            profile: widget.profile,
            onChanged: widget.onProfileChanged,
          ),
        ];
    }
  }

  TextEditingController _controllerFor(String label) =>
      _controllers.putIfAbsent(label, TextEditingController.new);

  String _valueFor(String label) => _controllers[label]?.text ?? '';

  Future<void> _submit() async {
    if (widget.action.kind == 'attendance' &&
        isStudent &&
        _attendanceSubmitting) {
      return;
    }
    if (widget.action.kind == 'attendance' &&
        isStudent &&
        !RegExp(r'^\d{6}$').hasMatch(_valueFor('Session code').trim())) {
      _showMessage('Enter the six-digit code shared by staff.');
      return;
    }
    if (widget.action.kind == 'attendance' && isStudent) {
      setState(() => _attendanceSubmitting = true);
      await _loadDeviceIdentity();
    }
    if (!mounted) return;
    if (widget.action.kind == 'attendance' && isStudent) {
      final enteredCode = _valueFor('Session code').trim();
      final repository = ref.read(campusServiceRepositoryProvider);
      if (repository == null) {
        setState(() => _attendanceSubmitting = false);
        _showMessage('Supabase is not configured for this run.');
        return;
      }
      try {
        final result = await repository.checkInAttendance(
          code: enteredCode,
          deviceName: _deviceName,
          localIp: _deviceIp,
        );
        _studentSessionLocation = result.location;
        _studentSessionSchedule = result.schedule;
      } on CampusServiceFailure catch (error) {
        if (mounted) {
          setState(() => _attendanceSubmitting = false);
          _showMessage(error.message);
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _attendanceSubmitting = false;
      _submitted = true;
    });
  }

  void _appendAttendanceDigit(String digit) {
    final controller = _controllerFor('Session code');
    if (controller.text.length >= 6) return;
    controller.text = '${controller.text}$digit';
    setState(() {});
  }

  void _removeAttendanceDigit() {
    final controller = _controllerFor('Session code');
    if (controller.text.isEmpty) return;
    controller.text = controller.text.substring(0, controller.text.length - 1);
    setState(() {});
  }

  String _formatCountdown(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  Future<void> _loadAttendanceOptions() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) {
      setState(() {
        _attendanceOptionsLoading = false;
        _attendanceOptionsError = 'Supabase is not configured for this run.';
      });
      return;
    }
    setState(() {
      _attendanceOptionsLoading = true;
      _attendanceOptionsError = null;
    });
    try {
      final schedules = await repository.schedules();
      if (!mounted) return;
      setState(() {
        _attendanceSchedules = schedules
            .where((schedule) => schedule.canManage)
            .toList();
        _attendanceOptionsLoading = false;
      });
    } on CampusServiceFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _attendanceOptionsLoading = false;
        _attendanceOptionsError = error.message;
      });
    }
  }

  Future<void> _generateAttendanceCode() async {
    if (_attendanceScheduleId == null) return;
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) {
      _showMessage('Supabase is not configured for this run.');
      return;
    }
    try {
      final session = await repository.createAttendanceSession(
        scheduleId: _attendanceScheduleId!,
      );
      if (!mounted) return;
      setState(() {
        _attendanceSessionId = session.id;
        _attendanceCode = session.code;
        _attendanceExpiresAt = session.expiresAt;
        _attendanceLocation = session.location;
        _attendanceSchedule = session.schedule;
        _secondsRemaining = max(
          0,
          session.expiresAt.difference(DateTime.now().toUtc()).inSeconds,
        );
      });
    } on CampusServiceFailure catch (error) {
      if (mounted) _showMessage(error.message);
      return;
    }
    _attendanceTimer?.cancel();
    _attendanceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _attendanceCode == null) return;
      final remaining = _attendanceExpiresAt
          ?.difference(DateTime.now().toUtc())
          .inSeconds;
      if (remaining == null || remaining <= 0) {
        unawaited(_endAttendanceSession(showMessage: true));
      } else {
        setState(() => _secondsRemaining = remaining);
      }
    });
    _showMessage('Attendance code generated for $_attendanceLocation.');
  }

  Future<void> _showAttendanceToday() async {
    final repository = ref.read(campusServiceRepositoryProvider);
    if (repository == null) return;
    try {
      final items = await repository.attendanceToday();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Attendance today',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              if (items.isEmpty)
                const _InfoCard(
                  icon: Icons.event_available_outlined,
                  title: 'No classes today',
                  body: 'There are no enrolled classes scheduled for today.',
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) =>
                        _AttendanceTodayTile(item: items[index]),
                  ),
                ),
            ],
          ),
        ),
      );
    } on CampusServiceFailure catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _refreshAttendanceCode() => _generateAttendanceCode();

  Future<void> _endAttendanceSession({bool showMessage = true}) async {
    _attendanceTimer?.cancel();
    _attendanceTimer = null;
    final sessionId = _attendanceSessionId;
    final repository = ref.read(campusServiceRepositoryProvider);
    if (sessionId != null && repository != null) {
      try {
        await repository.endAttendanceSession(sessionId);
      } on CampusServiceFailure catch (error) {
        if (showMessage && mounted) _showMessage(error.message);
      }
    }
    if (!mounted) return;
    setState(() {
      _attendanceCode = null;
      _attendanceSessionId = null;
      _attendanceExpiresAt = null;
      _secondsRemaining = 900;
    });
    if (showMessage) _showMessage('Attendance session ended.');
  }

  Future<void> _loadDeviceIdentity() async {
    var deviceName = 'This device';
    var ipAddress = 'Unavailable';
    try {
      final hostname = io.Platform.localHostname.trim();
      if (hostname.isNotEmpty && hostname != 'localhost') {
        deviceName = hostname;
      }
      final interfaces = await io.NetworkInterface.list(
        includeLoopback: false,
        type: io.InternetAddressType.IPv4,
      );
      for (final networkInterface in interfaces) {
        for (final address in networkInterface.addresses) {
          if (!address.isLoopback &&
              address.type == io.InternetAddressType.IPv4) {
            ipAddress = address.address;
            break;
          }
        }
        if (ipAddress != 'Unavailable') break;
      }
    } catch (_) {
      // Some Android profiles hide local network details without permission.
    }
    if (!mounted) return;
    setState(() {
      _deviceName = deviceName;
      _deviceIp = ipAddress;
    });
  }

  void _handleScannedCode(BarcodeCapture capture) {
    if (_submitted || _attendanceSubmitting) return;
    for (final barcode in capture.barcodes) {
      final rawValue = barcode.rawValue;
      if (rawValue == null) continue;
      final code = rawValue.replaceAll(RegExp(r'\D'), '');
      if (RegExp(r'^\d{6}$').hasMatch(code)) {
        _controllerFor('Session code').text = code;
        setState(() => _scannerActive = false);
        _submit();
        return;
      }
    }
  }

  void _copyAttendanceCode() {
    if (_attendanceCode == null) return;
    Clipboard.setData(ClipboardData(text: _attendanceCode!));
    _showMessage('Session code copied.');
  }

  void _showMessage(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}

class _AttendanceCodePad extends StatelessWidget {
  const _AttendanceCodePad({
    required this.code,
    required this.onDigit,
    required this.onBackspace,
  });

  final String code;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: '${code.length} of 6 attendance code digits entered',
      child: Column(
        children: [
          Row(
            children: List.generate(6, (index) {
              final entered = index < code.length;
              final active = index == code.length;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 54,
                  margin: EdgeInsets.only(right: index == 5 ? 0 : 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: entered
                        ? colors.primaryContainer
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: entered || active
                          ? colors.primary
                          : colors.outlineVariant,
                      width: active ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    entered ? '•' : '',
                    style: TextStyle(
                      color: colors.onPrimaryContainer,
                      fontSize: 27,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisExtent: 58,
                crossAxisSpacing: 14,
                mainAxisSpacing: 8,
              ),
              itemCount: 12,
              itemBuilder: (context, index) {
                if (index == 9) return const SizedBox.shrink();
                if (index == 11) {
                  return IconButton(
                    tooltip: 'Delete last digit',
                    onPressed: code.isEmpty ? null : onBackspace,
                    icon: const Icon(Icons.backspace_outlined),
                  );
                }
                final digit = index == 10 ? '0' : '${index + 1}';
                return _AttendanceNumberKey(
                  digit: digit,
                  enabled: code.length < 6,
                  onPressed: () => onDigit(digit),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendanceNumberKey extends StatelessWidget {
  const _AttendanceNumberKey({
    required this.digit,
    required this.enabled,
    required this.onPressed,
  });

  final String digit;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Enter $digit',
    child: TextButton(
      onPressed: enabled ? onPressed : null,
      style: TextButton.styleFrom(
        minimumSize: const Size(58, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Text(
        digit,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _AttendanceTodayTile extends StatelessWidget {
  const _AttendanceTodayTile({required this.item});

  final AttendanceTodayItem item;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = item.attended ? context.appTokens.positive : colors.error;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(
            item.attended ? Icons.check_rounded : Icons.close_rounded,
            color: color,
          ),
        ),
        title: Text(item.title),
        subtitle: Text('${item.timeLabel}\n${item.locationLabel}'),
        isThreeLine: true,
        trailing: Text(
          item.attended ? 'ATTENDED' : 'NOT TAKEN',
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _TiltScheduleCard extends StatefulWidget {
  const _TiltScheduleCard({
    required this.accent,
    required this.icon,
    required this.time,
    required this.title,
    required this.location,
  });

  final Color accent;
  final IconData icon;
  final String time;
  final String title;
  final String location;

  @override
  State<_TiltScheduleCard> createState() => _TiltScheduleCardState();
}

class _TiltScheduleCardState extends State<_TiltScheduleCard> {
  double _rotateX = 0;
  double _rotateY = 0;
  double _mouseX = 0.5;
  double _mouseY = 0.5;
  bool _engaged = false;
  Timer? _touchResetTimer;

  bool get _reducedMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  void _track(Offset localPosition, Size size) {
    if (_reducedMotion || size.width <= 0 || size.height <= 0) return;
    final x = (localPosition.dx / size.width).clamp(0.0, 1.0);
    final y = (localPosition.dy / size.height).clamp(0.0, 1.0);
    setState(() {
      _mouseX = x;
      _mouseY = y;
      _rotateY = (x - 0.5) * 0.16;
      _rotateX = (0.5 - y) * 0.12;
      _engaged = true;
    });
  }

  void _reset() {
    if (!mounted || _reducedMotion) return;
    setState(() {
      _rotateX = 0;
      _rotateY = 0;
      _mouseX = 0.5;
      _mouseY = 0.5;
      _engaged = false;
    });
  }

  void _scheduleTouchReset() {
    _touchResetTimer?.cancel();
    _touchResetTimer = Timer(const Duration(milliseconds: 450), _reset);
  }

  @override
  void dispose() {
    _touchResetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, 112);
        return MouseRegion(
          onHover: (event) => _track(event.localPosition, size),
          onExit: (_) => _reset(),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) => _track(event.localPosition, size),
            onPointerMove: (event) => _track(event.localPosition, size),
            onPointerUp: (_) => _scheduleTouchReset(),
            onPointerCancel: (_) => _scheduleTouchReset(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _track(details.localPosition, size),
              onTapUp: (_) => _scheduleTouchReset(),
              onTapCancel: _scheduleTouchReset,
              onPanStart: (details) => _track(details.localPosition, size),
              onPanUpdate: (details) => _track(details.localPosition, size),
              onPanEnd: (_) => _scheduleTouchReset(),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: _reducedMotion ? 0 : 1),
                duration: _reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                builder: (context, _, child) {
                  final transform = Matrix4.identity()
                    ..setEntry(3, 2, 0.001)
                    ..rotateX(_rotateX)
                    ..rotateY(_rotateY);
                  return Transform(
                    alignment: Alignment.center,
                    transform: transform,
                    child: child,
                  );
                },
                child: Container(
                  height: 112,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colors.surfaceContainerHighest,
                        Color.lerp(
                          colors.surfaceContainerHighest,
                          widget.accent,
                          0.12,
                        )!,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.outlineVariant),
                    boxShadow: [
                      BoxShadow(
                        color: widget.accent.withValues(alpha: 0.12),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: _engaged && !_reducedMotion ? 1 : 0,
                            duration: const Duration(milliseconds: 150),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: Alignment(
                                    _mouseX * 2 - 1,
                                    _mouseY * 2 - 1,
                                  ),
                                  radius: 0.8,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.20),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: widget.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(widget.icon, color: widget.accent),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    widget.time,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: widget.accent,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.5,
                                        ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    widget.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    widget.location,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: colors.outline,
                            ),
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
      },
    );
  }
}

class _PageFrame extends StatelessWidget {
  const _PageFrame({
    required this.title,
    required this.subtitle,
    required this.children,
    required this.appearance,
    required this.onAppearanceChanged,
    this.trailing,
    this.onRefresh,
  });
  final String title;
  final String subtitle;
  final List<Widget> children;
  final AppAppearance appearance;
  final ValueChanged<AppAppearance> onAppearanceChanged;
  final Widget? trailing;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final pagePadding = constraints.maxWidth >= 900
            ? 32.0
            : constraints.maxWidth >= 600
            ? 24.0
            : 18.0;
        final page = SafeArea(
          bottom: false,
          minimum: const EdgeInsets.only(top: 4),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: CampusEdgeRefresh(
                onRefresh: onRefresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        pagePadding,
                        12,
                        pagePadding,
                        8,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                _CampusLogo(size: 34),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'UniServe',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: AppTheme.isClean(context)
                                              ? FontWeight.w600
                                              : FontWeight.w800,
                                          letterSpacing: -0.3,
                                        ),
                                  ),
                                ),
                                if (trailing != null) ...[
                                  trailing!,
                                  const SizedBox(width: 4),
                                ],
                                _ThemeModeButton(
                                  appearance: appearance,
                                  onChanged: onAppearanceChanged,
                                ),
                              ],
                            ),
                            SizedBox(
                              height: AppTheme.isClean(context) ? 24 : 18,
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style:
                                            (AppTheme.isClean(context)
                                                    ? Theme.of(context)
                                                          .textTheme
                                                          .headlineMedium
                                                    : Theme.of(context)
                                                          .textTheme
                                                          .headlineSmall)
                                                ?.copyWith(
                                                  fontWeight:
                                                      AppTheme.isClean(context)
                                                      ? FontWeight.w600
                                                      : FontWeight.w800,
                                                  letterSpacing:
                                                      AppTheme.isClean(context)
                                                      ? -0.7
                                                      : -0.5,
                                                ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        pagePadding,
                        12,
                        pagePadding,
                        118,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate(
                          children
                              .expand(
                                (child) => [child, const SizedBox(height: 14)],
                              )
                              .toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        if (context.appTokens.showcaseEffects) {
          return ShowcasePageBackdrop(child: page);
        }
        if (appearance != AppAppearance.uniserve &&
            appearance != AppAppearance.roseGold) {
          return page;
        }
        final roseGold = appearance == AppAppearance.roseGold;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: roseGold
                  ? const [
                      Color(0xFF0B0B0E),
                      Color(0xFF2A1D1F),
                      Color(0xFF0B0B0E),
                    ]
                  : const [
                      AppPrimitives.brandBlack,
                      Color(0xFF1A1407),
                      Color(0xFF08080A),
                    ],
              stops: const [0, 0.5, 1],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const IgnorePointer(child: _UniServeBackdropGlow()),
              page,
            ],
          ),
        );
      },
    );
  }
}

class _UniServeBackdropGlow extends StatelessWidget {
  const _UniServeBackdropGlow();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned(
          top: -120,
          right: -100,
          child: Container(
            width: 310,
            height: 310,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.24),
                  blurRadius: 150,
                  spreadRadius: 34,
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 360,
          left: -140,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: colors.secondary.withValues(alpha: 0.12),
                  blurRadius: 130,
                  spreadRadius: 20,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CampusLogo extends StatefulWidget {
  const _CampusLogo({this.size = 48});

  final double size;

  @override
  State<_CampusLogo> createState() => _CampusLogoState();
}

class _CampusLogoState extends State<_CampusLogo> {
  int _tapCount = 0;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  void _handleTap() {
    _resetTimer?.cancel();
    _tapCount++;
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _tapCount = 0);
    });
    if (_tapCount >= 10) {
      _tapCount = 0;
      unawaited(_showBetaThemeUnlockDialog());
    }
  }

  Future<void> _showBetaThemeUnlockDialog() async {
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _BetaThemeUnlockDialog(
        onCancel: () => Navigator.of(dialogContext).pop(),
      ),
    );
    final normalizedCode = code?.trim().toLowerCase();
    if (!mounted ||
        (normalizedCode != 'rose' &&
            normalizedCode != 'clean' &&
            normalizedCode != 'vista')) {
      return;
    }
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in before unlocking the beta theme.'),
        ),
      );
      return;
    }
    final preferences = await SharedPreferences.getInstance();
    if (normalizedCode == 'vista') {
      if (!mounted || Supabase.instance.client.auth.currentUser?.id != userId) {
        return;
      }
      final enabled = !AppTheme.showcaseLayoutEnabled.value;
      await preferences.setBool(
        AppTheme.accountKey(AppTheme.showcaseLayoutKey, userId),
        enabled,
      );
      if (!mounted || Supabase.instance.client.auth.currentUser?.id != userId) {
        return;
      }
      AppTheme.showcaseLayoutEnabled.value = enabled;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Showcase Beta ${enabled ? 'enabled' : 'disabled'}.'),
        ),
      );
      return;
    }
    final clean = normalizedCode == 'clean';
    if (!mounted || Supabase.instance.client.auth.currentUser?.id != userId) {
      return;
    }
    await preferences.setBool(
      AppTheme.accountKey(
        clean ? AppTheme.cleanUnlockKey : AppTheme.roseGoldUnlockKey,
        userId,
      ),
      true,
    );
    if (!mounted || Supabase.instance.client.auth.currentUser?.id != userId) {
      return;
    }
    if (clean) {
      AppTheme.cleanUnlocked.value = true;
    } else {
      AppTheme.roseGoldUnlocked.value = true;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${clean ? 'Clean' : 'Rose Gold'} Beta theme unlocked.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'UniServe logo. Tap ten times for beta options.',
    child: GestureDetector(
      onTap: _handleTap,
      child: Container(
        width: widget.size,
        height: widget.size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.size * 0.26),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const AppBrandLogo(),
      ),
    ),
  );
}

class _BetaThemeUnlockDialog extends StatefulWidget {
  const _BetaThemeUnlockDialog({required this.onCancel});
  final VoidCallback onCancel;

  @override
  State<_BetaThemeUnlockDialog> createState() => _BetaThemeUnlockDialogState();
}

class _BetaThemeUnlockDialogState extends State<_BetaThemeUnlockDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Beta access'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      autocorrect: false,
      textCapitalization: TextCapitalization.none,
      decoration: const InputDecoration(
        labelText: 'Unlock code',
        hintText: 'Enter code',
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(onPressed: widget.onCancel, child: const Text('Cancel')),
      FilledButton(onPressed: _submit, child: const Text('Unlock')),
    ],
  );
}

class _ThemeModeButton extends StatelessWidget {
  const _ThemeModeButton({required this.appearance, required this.onChanged});

  final AppAppearance appearance;
  final ValueChanged<AppAppearance> onChanged;

  IconData get _icon => switch (appearance) {
    AppAppearance.light => Icons.light_mode_outlined,
    AppAppearance.dark => Icons.dark_mode_outlined,
    AppAppearance.system => Icons.brightness_auto_outlined,
    AppAppearance.uniserve => Icons.auto_awesome_outlined,
    AppAppearance.roseGold => Icons.palette_outlined,
    AppAppearance.clean => Icons.blur_on_outlined,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      AppTheme.roseGoldUnlocked,
      AppTheme.cleanUnlocked,
    ]),
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      return PopupMenuButton<AppAppearance>(
        tooltip: 'Change appearance',
        initialValue: appearance,
        onSelected: onChanged,
        icon: Icon(_icon, color: colors.onSurfaceVariant),
        itemBuilder: (context) => [
          _appearanceItem(
            context,
            AppAppearance.system,
            Icons.brightness_auto_outlined,
            'Follow system',
          ),
          _appearanceItem(
            context,
            AppAppearance.light,
            Icons.light_mode_outlined,
            'Light',
          ),
          _appearanceItem(
            context,
            AppAppearance.dark,
            Icons.dark_mode_outlined,
            'Dark',
          ),
          _appearanceItem(
            context,
            AppAppearance.uniserve,
            Icons.auto_awesome_outlined,
            'UniServe',
          ),
          if (AppTheme.roseGoldUnlocked.value)
            _appearanceItem(
              context,
              AppAppearance.roseGold,
              Icons.palette_outlined,
              'Rose Gold · Beta',
            ),
          if (AppTheme.cleanUnlocked.value)
            _appearanceItem(
              context,
              AppAppearance.clean,
              Icons.blur_on_outlined,
              'Clean · Beta',
            ),
        ],
      );
    },
  );

  PopupMenuItem<AppAppearance> _appearanceItem(
    BuildContext context,
    AppAppearance value,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<AppAppearance>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          if (value == appearance) const Icon(Icons.check_rounded, size: 18),
        ],
      ),
    );
  }
}

class _GradientPanel extends StatelessWidget {
  const _GradientPanel({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.icon,
  });
  final String eyebrow;
  final String title;
  final String body;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final signature = context.appTokens.signature;
    final showcase = context.appTokens.showcaseEffects;
    return GlassSurface(
      padding: const EdgeInsets.all(24),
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
                      const Color(0xD908080A),
                      colors.primary.withValues(alpha: 0.28),
                      const Color(0xA6111114),
                    ]
                  : dark
                  ? [
                      const Color(0xFF07111F),
                      colors.primary,
                      const Color(0xFF2B435E),
                    ]
                  : [
                      const Color(0xFF111F34),
                      const Color(0xFF415C80),
                      const Color(0xFF7D91AA),
                    ],
            ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth > 600;
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                eyebrow,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white70,
                  letterSpacing: 1.7,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 13),
              Text(
                title,
                style:
                    (wide
                            ? Theme.of(context).textTheme.headlineMedium
                            : Theme.of(context).textTheme.headlineSmall)
                        ?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          height: 1.12,
                          letterSpacing: -0.6,
                        ),
              ),
              const SizedBox(height: 9),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Text(
                  body,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.86),
                    height: 1.45,
                  ),
                ),
              ),
            ],
          );
          if (!wide) {
            return Stack(
              children: [
                Padding(padding: const EdgeInsets.only(right: 24), child: copy),
                Positioned(
                  right: 0,
                  top: 0,
                  child: Icon(
                    icon,
                    color: Colors.white.withValues(alpha: 0.24),
                    size: 28,
                  ),
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: copy),
              const SizedBox(width: 24),
              Icon(icon, color: Colors.white.withValues(alpha: 0.2), size: 76),
            ],
          );
        },
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.title, {required this.trailing});
  final String title;
  final String trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          trailing,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            letterSpacing: 1.0,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SpringPressable(
      child: GlassSurface(
        radius: 20,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(17),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(icon, color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded, color: colors.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GlassSurface(
      radius: 20,
      padding: const EdgeInsets.all(17),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.primary),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                Text(
                  body,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => SpringPressable(
    enabled: onPressed != null,
    child: SizedBox(
      height: 52,
      child: FilledButton(onPressed: onPressed, child: Text(label)),
    ),
  );
}

class _SuccessPanel extends StatelessWidget {
  const _SuccessPanel({required this.title, required this.body});
  final String title;
  final String body;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            color: colors.primary,
            size: 30,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(body, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AvatarBadge extends StatelessWidget {
  const _AvatarBadge({required this.label, this.imageUrl});
  final String label;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
      ),
    );
    return ClipOval(
      child: imageUrl == null
          ? fallback
          : Image.network(
              imageUrl!,
              width: 42,
              height: 42,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}
