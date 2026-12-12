# Loftpost Design System

Loftpost uses a **Sketch Hand-Drawn (Mobile)** visual language designed for warm, tactile, privacy-first "slow-cial" messaging, supporting both **Light** (warm sketchbook paper) and **Dark** (chalkboard sketchpad) modes via `ThemeMode.system`. Every color, text style, spacing, shadow, and wobbly border radius in the Flutter app is derived from the semantic tokens in `lib/core/theme/` and accessed via `AppColors.of(context)`, `Theme.of(context)`, `AppRadii`, `AppSpacing`, `AppShadows`, and `AppTypography`.

---

## 1. Color Palette (`lib/core/theme/app_colors.dart`)

Colors resolve dynamically per brightness through `LoftSemanticColors` (`ThemeExtension<LoftSemanticColors>`), accessed with `AppColors.of(context)`. All foreground/background pairs are verified to meet **WCAG AA (>= 4.5:1)** contrast.

### Light & Dark Semantic Tokens (`LoftSemanticColors`)
| Token | Light Mode | Dark Mode | Usage |
| :--- | :--- | :--- | :--- |
| `paperBg` | `#FDFBF7` | `#1A1917` | Primary scaffold background, composer bar, map marker border |
| `cardBg` | `#FFFFFF` | `#262421` | Card surfaces, input fills, landed incoming bubbles, date pills, sheets |
| `postItBg` | `#FFF9C4` | `#3B351E` | Outgoing chat bubbles, demo/install banners, callout boxes, selected nav/list highlight |
| `bubbleOutgoing` | `#FFF9C4` | `#3B351E` | Sent message bubble background |
| `bubbleIncomingSealed` | `#EBF3FF` | `#1E2B3D` | Sealed in-flight incoming pigeon bubble & landing notice |
| `inkPrimary` | `#2D2D2D` | `#F5F0E6` | Primary text, headings, high-contrast copy |
| `inkHigh` | `inkPrimary @ 90%` | `inkPrimary @ 90%` | Profile bio copy |
| `inkSecondary` | `#4A4A4A` | `#CEC7B8` | Secondary descriptions, date divider text, sealed flight subtitles |
| `inkTertiary` | `#595959` | `#A8A092` | `@username` handles, KPI labels, empty-state subtitles |
| `inkDisabled` | `#737373` | `#8C8579` | Muted icons, inactive timestamps, list chevrons |
| `inkEmptyIcon` | `inkPrimary @ 60%` | `inkPrimary @ 60%` | Empty-state chat icon |
| `inkPlaceholder` | `#6B6B6B` | `#9C9588` | Input hints & italic bio placeholder |
| `inkDesktopEmpty` | `inkPrimary @ 45%` | `inkPrimary @ 45%` | Desktop empty thread hero icon |
| `markerRed` (`primary`) | `#C92A2A` | `#FF6B6B` | Primary CTAs, outgoing flight accents, destructive/alert highlights |
| `pencilBlue` (`secondary`) | `#2D5DA1` | `#74A8F7` | Secondary CTAs, incoming pigeon flight states, wind telemetry |
| `focusRing` | `#2D5DA1` | `#74A8F7` | Keyboard focus indicator (`2.5px` border) |
| `borderSketch` | `#2D2D2D` | `#D6CFC2` | Crisp `2.0px` hand-drawn borders on cards, inputs, bars, and bubbles |
| `borderSubtle` | `inkPrimary @ 20%` | `borderSketch @ 25%` | Subtle tile outlines and progress track background |
| `borderDivider` | `inkPrimary @ 15%` | `borderSketch @ 18%` | Chat list separators and subtle dividers |
| `borderInput` | `#2D2D2D` | `#D6CFC2` | Standard `InputDecoration` outline |
| `shadowHard` | `#2D2D2D` | `#0A0908` | Zero-blur hard offset shadows |
| `mapHudOverlay` | `#FDFBF7 @ 95%` | `#1A1917 @ 95%` | Map location status bar & pigeon marker disc |
| `mapDeckOverlay` | `#FFFFFF @ 97%` | `#262421 @ 97%` | Active flights deck cards over map |
| `chatHeaderOverlay` | `#FDFBF7 @ 95%` | `#1A1917 @ 95%` | Chat thread header bar |

### Pigeon Avatar Palette
8 sketch-friendly `(accent, background)` pairs for `PigeonAvatarPreset`:
- **Amber Courier**: `#B45309` / `#FEF3C7`
- **Teal Swift**: `#0F766E` / `#CCFBF1`
- **Night Owl**: `#6D28D9` / `#EDE9FE`
- **Skyline Hawk**: `#2D5DA1` / `#DBEAFE`
- **Tropical Post**: `#047857` / `#D1FAE5`
- **Cloud Swan**: `#BE185D` / `#FCE7F3`
- **Sunburst**: `#C92A2A` / `#FFE4E6`
- **Harbor Gull**: `#0369A1` / `#E0F2FE`

---

## 2. Typography (`lib/core/theme/app_typography.dart`)

Loftpost pairs **Kalam** (`headingFontFamily`, bold `w700`) for headings/titles with **Patrick Hand** (`bodyFontFamily`, regular `w400`) for body copy, inputs, and labels (loaded via Google Fonts in `web/index.html` with `['Chalkboard SE', 'Comic Sans MS', 'sans-serif']` fallbacks):
- **Material 3 `TextTheme`**: `displaySmall` (`34`), `headlineMedium` (`28`), `headlineSmall` (`24`), `titleLarge` (`22`), `titleMedium` (`18`), `titleSmall` (`16`) use `Kalam`; `bodyLarge` (`17`), `bodyMedium` (`15`), `bodySmall` (`13.5`), `labelLarge` (`16`), `labelMedium` (`13.5`), `labelSmall` (`12`) use `Patrick Hand`.
- **Context-Aware Helpers**: `boldHeadlineSmall`, `boldTitleLarge`, `boldTitleMedium`, `semiBoldTitleLarge`, `semiBoldTitleMedium`, `semiBoldTitleSmall`, `boldLabelSmall`, `highBodyMedium`, `secondaryBodyMedium`, `secondaryBodySmall`, `secondaryLabelSmall`, `mutedBodyMedium`, `mutedBodySmall`, `mutedLabelSmall`, `placeholderBodySmall`, `microLabel`, `helperBody(context)`, `mutedText(context)`, `captionSmall(context)`.
- **Chat & Telemetry**: `demoBanner` (`13.5px`), `demoNotice` (`14px`, `w600`), `chatBubbleBody` (`height: 1.35`), `chatBubbleTimestamp` (`11.5px`, `inkDisabled`).
- **Status & Form Feedback**: `errorBody(scheme)`, `errorCaption(scheme)`, `errorSmall(scheme)`, `secondaryBody(scheme)`, `secondaryCaption(scheme)`, `secondarySmall(scheme)`.
- **Dynamic Avatar Styles**: `avatarInitial(radius, color)` and `avatarEmoji(radius)`.

---

## 3. Spacing, Wobbly Radii & Hard Shadows (`lib/core/theme/app_theme.dart`)

### Spacing (`AppSpacing`)
`xs = 4`, `sm = 8`, `md = 12`, `lg = 16`, `xl = 20`, `xxl = 24`, `xxxl = 32`.

### Wobbly Asymmetric Border Radii (`AppRadii`)
Corners use intentionally asymmetric radii for a hand-drawn paper feel:
| Token | Corner Radii (`TL / TR / BR / BL`) | Usage |
| :--- | :--- | :--- |
| `AppRadii.progress` | `6 / 10 / 8 / 5` | Linear progress bars |
| `AppRadii.iconBadge` | `10 / 14 / 11 / 8` | Icon badge containers & nav indicators |
| `AppRadii.input` | `12 / 18 / 14 / 10` | Standard inputs, buttons, snackbars, alert banners |
| `AppRadii.callout` | `14 / 22 / 16 / 11` | Callout cards, stat boxes, avatar picker tiles |
| `AppRadii.card` | `15 / 25 / 20 / 10` | Cards & dialogs |
| `AppRadii.composer` | `18 / 26 / 20 / 16` | Chat composer & search inputs |
| `AppRadii.sheetTop` | `20 / 28 / 0 / 0` | Modal bottom sheet top corners |
| `AppRadii.pillRadius` | `999` | Date dividers & pill badges |
| `AppRadii.chatBubble(isMine:)` | `18/14/20/4` (mine) · `14/22/4/18` (peer) | Asymmetric chat bubbles with `4px` tail |

### Borders, Hard Offset Shadows & Interaction States (`AppTheme` & `AppShadows`)
- **Borders**: `AppTheme.borderWidth = 2.0` solid `borderSketch`; `AppTheme.focusBorderWidth = 2.5` using `focusRing` when focused.
- **Hard Offset Shadows**: `AppShadows.hardOffset(context)` (`Offset(4, 4)`, `blurRadius: 0`) and `AppShadows.hardOffsetSmall(context)` (`Offset(2, 2)`, `blurRadius: 0`) — zero blur, solid `shadowHard`.
- **Shared Helper**: `AppTheme.sketchBox(context, ...)` builds the standard wobbly-radius container with `2px` sketch border and hard offset shadow.
- **Touch Targets & Focus**: All `FilledButton`, `ElevatedButton`, `OutlinedButton` (`64x48` minimum) and `TextButton` / `IconButton` (`48x48` minimum) themes enforce >= 48x48 touch targets and render a `2.5px` `focusRing` border on `WidgetState.focused`.
