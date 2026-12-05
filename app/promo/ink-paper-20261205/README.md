# UniServe — Ink & Paper product film

56 seconds · 1920×1080 · 30 fps · H.264 · completely silent.

## Repository delivery
- [Full-quality silent MP4](../media/uniserve-product-silent.mp4)
- [Complete looping GIF](../media/uniserve-product.gif): 800×450, 56 seconds, about 5.8 MB.
- [Independent review](verification/independent-review.md) and encoded-frame evidence are committed under `verification/`.
- Regenerate the preview with `python promo/ink-paper-20261205/export_readme_gif.py` from `app/` (Pillow and local FFmpeg required).

## Files
- `out/uniserve-product-silent.mp4`: finished film.
- `out/cover.png`: cover frame.
- `out/qa/final-contact-sheet.jpg`: frames extracted from the encoded MP4.
- `out/media-info.json`: actual stream metadata; one video stream, no audio.
- `out/independent-review.md`: independent review and any limitations.
- `production-spec.md`: approved autonomous-mode brief, brand tokens, storyboard and reference decisions.
- `assets-manifest.json`: source hashes and fictional-data declaration.
- `src/Film.tsx`: scenes and the single source of timing, `SHOTS`.
- `src/workbench.ts`: editable shot/copy manifest, imported directly from `SHOTS`.

## Verification
Independent review passed on the final 10,534,994-byte encode; all material findings are closed.
Full decode passed, with 1680 frames and no audio stream. The review samples every shot
and targeted transition/hold frames; it does not claim exhaustive continuous playback
or live backend verification. Exact SHA-256 is in `out/sha256.txt`.

## Capture and render
Run from the app root:
```powershell
flutter test --no-pub promo/ink-paper-20261205/capture_ui_test.dart
```
Capture uses actual app widgets with offline repositories. No account is logged in,
no backend credentials are loaded, and no message, booking or attendance update is
sent. Names, classroom code, messages, attendance and documentation-only IPs are
fictional. The film presents composed native UI states, rather than claiming a live
screen recording of production interactions.

On this workstation, dependencies resolve from `../node_modules`, which is the
existing shared local dependency junction. Do not install into the junction.
```powershell
node ../node_modules/typescript/bin/tsc --noEmit
node render-qa.mjs --render
```
On a clean checkout, install the packages in this project's `package.json` normally
and invoke the local Remotion CLI. Chrome path in the scripts is workstation-specific.
Fonts and saved screenshots are local, fixed render inputs. The native capture harness still uses the app's wall-clock date for some navigation/home copy; recreating identical PNGs on another date is not guaranteed. No external assets load at render.

## Editing
Open http://localhost:5198/?import=project . Each scene has an individual clip;
headlines/captions, timing, crop and placement can be adjusted in the workbench.
The original render and imported timeline passed nine frame-level parity checks across the two final validation rounds (channel tolerance 2, no pixels outside tolerance).
`parity-local.mjs` adapts only the installed Python/Chrome locations; it doesn't
modify the skill's source. Editing copy can change line lengths: review composition
before exporting. Silent source composition contains no audio; keep audio disabled
when exporting edits.

The previous 16-second film at `promo/out/` is preserved. This project does not
change application business code or database schema.

Built with the explicitly requested video-shotcraft skill. Gallery reference clips
under `out/reference/` are review references, not included in the product film.
