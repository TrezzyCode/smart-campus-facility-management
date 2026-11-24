# Booking UI and motion pilot

Reviewed: 24 November 2026 (Asia/Shanghai) against commit `e45300e`.
Scope: signed-in Student `Book a space` page and its visible booking cards.
Status: read-only audit; no Flutter implementation or backend change.

## Design language

- Audited surface: `lib/features/campus/presentation/booking_workflow.dart`, rendered on the Android 17 emulator with the UniServe theme.
- Design sources: `lib/core/theme/app_theme.dart`, `lib/core/theme/app_tokens.dart`, the shared `InteractiveSurface` and `PearlActionButton` widgets. Older design boards are proposals, not governing source.
- Documented decisions: compact opening-hours banner, prominent My bookings action, immediately visible campus blocks, one Browse rooms path, theme-aware colors and touch feedback.
- Governing owners and consumers: `CampusBookingWorkflow` composes the page; `AppTheme` supplies `ColorScheme`; `InteractiveSurface` handles block-card spotlight and depth.
- Explicit exceptions: None documented.

## Findings

| # | Problem | Evidence | Proposed change | Scope | Confidence |
| --- | --- | --- | --- | --- | --- |
| 1 | The My bookings title, subtitle and icons are hard to read on the UniServe gold card. | The emulator shows white text on the bright gold gradient. `booking_workflow.dart:961-1048` blends `colors.primary` and `colors.secondary` but hard-codes `Colors.white` and `Colors.white70`. UniServe sets those backgrounds to `#FFD45E` and `#FFE9A3`, while its intended foreground `onPrimary` is dark charcoal. Solid white contrast at the gradient endpoints is approximately 1.42:1 and 1.20:1; translucent white is lower. | Use the theme's `colors.onPrimary` for the card's foreground content, with a separately checked lower-emphasis treatment for the subtitle. Preserve the gold gradient and interaction. | My bookings card across all six appearances; verify each theme's foreground against both gradient endpoints. | High |

## Improve first

Fix the My bookings foreground contrast. It is visible in the primary booking path, has a direct theme token, and does not require changing layout or motion. Implementation details are in `booking-my-bookings-contrast.md`.

## Motion and performance review

| Surface | Confirmed source behavior | Decision | Verification still needed |
| --- | --- | --- | --- |
| My bookings tilt and spotlight | `_MyBookingsTiltCardState._track` calls `setState` on each touch or hover move; an `AnimatedContainer` updates transform, gradient-border/shadow decoration and a radial spotlight. Touch and mouse are both wired; reduced-motion mode suppresses tilt. | Keep the effect for now. It is a distinctive, task-level cue. The changing decoration is a paint-cost candidate, not proven jank. | Profile a physical Android device in profile mode while dragging repeatedly; inspect Flutter UI/raster frame times and compare a temporary isolated spotlight-off variant before optimizing. Check whether the 150ms transform interpolation lags the finger. |
| Campus block cards | `InteractiveSurface._setPointer` rebuilds a card on every move and moves its radial gradient. The Booking `_BlockCard` enables the spotlight in dark appearances. | Keep the effect pending measurement. If raster cost is high, isolate the light layer from static text rather than removing the whole interaction. | Profile dragging across all three visible cards and scrolling through them on a physical device; verify that scrolling remains responsive. |
| Glass bottom navigation | `CampusDockNavigationBar` uses a clipped `BackdropFilter` and spring-driven selection; it is shared outside Booking. | Out of this pilot's change scope. | Profile separately if Booking traces show raster spikes from the shared dock. |

The Android 17 emulator displayed the signed-in Booking page with the opening-hours banner, My bookings action and all three campus blocks visible. No physical phone was connected. Android `dumpsys gfxinfo` counted the native ViewRoot rather than Flutter's SurfaceView frames, so it cannot support a Flutter frame-rate conclusion. No motion value was changed on that basis.

## Skill fit

`improve-ui` supplied the evidence gate that kept the audit to one supported visual finding. `fixing-motion-performance` identified where to measure paint and blur cost before changing Flutter rendering. Its CSS and DOM examples do not map directly to this app; the corresponding Flutter work would use the existing widgets and Flutter profiling tools.
