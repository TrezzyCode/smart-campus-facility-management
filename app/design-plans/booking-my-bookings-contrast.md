# Make My bookings text readable in every theme

Written against: `e45300e`

## Evidence chain

- Surface: signed-in Student `Book a space`, `My bookings` card.
- Problem: white text and icons sit on a bright gold gradient in the UniServe appearance; the secondary copy is especially faint.
- Design evidence: `lib/core/theme/app_theme.dart` defines UniServe primary `#FFD45E`, secondary `#FFE9A3` and dark `colorScheme.onPrimary`; `lib/core/theme/app_tokens.dart` defines brand charcoal. White has only about 1.20–1.42:1 contrast against the two gradient endpoints. The emulator shows the affected card.
- Owner: `_MyBookingsTiltCard` in `lib/features/campus/presentation/booking_workflow.dart`.
- Scope and affected surfaces: this card under system/light/dark, UniServe, Rose Gold and Clean appearances.
- Uncertainty: the six theme combinations and high-contrast mode need rendered verification; the measured contrast values use the solid gradient endpoints and do not include the transient spotlight.

## Design decision

Use the resolved theme foreground for content drawn over the card's primary/secondary gradient. Preserve the gradient, gold identity, tilt, spotlight and card dimensions. Give supporting text lower emphasis only where its contrast stays readable.

## Reuse

- `Theme.of(context).colorScheme.onPrimary` for the primary card foreground.
- `Theme.of(context).colorScheme` already resolves the current appearance in `_MyBookingsTiltCard`.
- Exemplar: the UniServe `onPrimary` setting in `lib/core/theme/app_theme.dart`.

## Changes

1. `lib/features/campus/presentation/booking_workflow.dart`, `_MyBookingsTiltCard`.
   - Change: replace the hard-coded white foreground of the leading icon, title, subtitle and trailing arrow with a contrast-checked foreground derived from the card's resolved theme colors. For the UniServe gradient, use `colors.onPrimary` rather than white; keep supporting text readable at both gradient endpoints.
   - Preserve: label, navigation callback, gradient, finger tracking, tilt, spotlight and reduced-motion handling.
   - Verify: the title, supporting line and arrows remain legible at both ends of the gradient and while touched.

## Scope

- Inherit: only the My bookings card in Booking.
- Verify: all six appearances, high contrast, 320dp width, large text and touched/untouched states.
- Exclude: campus block cards, PearlActionButton, booking sheets and backend booking logic.

## Validation

- Product: open Book a space and confirm My bookings remains obvious and opens the existing list.
- Interface: capture the card in every appearance, on both sides of the gradient, with normal and enlarged text and while touch feedback is active.
- System: verify the foreground follows the existing `ColorScheme` instead of introducing another theme-specific color constant.
- Repository: `dart format lib/features/campus/presentation/booking_workflow.dart`, then `dart analyze lib/features/campus/presentation/booking_workflow.dart` and `flutter test` should pass.

## Stop conditions

- Stop if another theme's primary-to-secondary gradient cannot support a single foreground color; resolve that theme's card treatment before applying one global foreground.

## Design documentation

- After implementation and validation: record the theme-aware foreground decision and device verification in `docs/PROJECT_HANDOFF.md`.
