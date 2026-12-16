# Design System

The current look (from December 2026) deliberately matches the visual style of **denotch.app**, which the owner said they love. It's a dark, glassy, premium Mac look: near-black violet, hairline glass panels, and a violet → magenta → rose gradient reserved for the most important things. Everything below is implemented in `Sources/SpatialWallpaper/Theme.swift`. Change the tokens there rather than hard-coding colours in views.

![Home](docs/images/new-look-home.png)

## Colour tokens (`Theme`)

| Token | Value | Use |
|---|---|---|
| `base` | `#07060b` | Window background |
| `raised` | `#0f0d18` | Raised surfaces (tour card) |
| `violet` | `#8b5cf6` | Gradient start, control tint (switches, sliders) |
| `magenta` | `#c62fdd` | Gradient middle, glows under primary buttons |
| `rose` | `#f43f76` | Gradient end, errors (`Theme.pink` = rose) |
| `cyan` | `#8fd8ff` | Eyebrow labels, small informational icons |
| `glow` | `rgb(0.70, 0.55, 1.0)` | Accent for rings and highlights |
| `text` | `#f6f4fb` | Primary text |
| `secondary` | `#aaa5bd` | Body and secondary text |
| `tertiary` | `#77728b` | Captions, sidebar section headers |
| `card` / `cardRaised` | white 3.5% / 6% | Glass panels / buttons and pills |
| `cardStroke` / `strongStroke` | white 8% / 14% | Hairline borders |
| `brand` | `linear-gradient(100°, violet, magenta 52%, rose)` | Headlines, primary buttons, selected rings, badges |

## Typography

- The system font (SF Pro). **Not** the rounded design; that was the old look.
- Hero: 40 pt bold. Page titles: 28 pt bold. Both use `displayTracking(size)`, which is −3.5% tracking, as on the site.
- Rows: 13.5 pt semibold title, 11.5 pt secondary detail.
- Eyebrows (`Eyebrow`): 10.5 pt semibold, uppercase, +1.4 tracking, cyan, with an optional SF Symbol.
- Sidebar section headers: 10 pt semibold, uppercase, +1.3 tracking, tertiary.

## Components

- **`GlowButtonStyle`**: the primary call to action. A gradient capsule (46 pt high, at least 150 pt wide) with a white inner highlight and a magenta glow shadow. With `active: true` (the wallpaper is running) it becomes a quiet glass capsule with a gradient outline. `large: false` gives the small version used for Done and Next.
- **`SoftButtonStyle`**: a secondary glass pill (white 6%, 14% border).
- **`PillPicker`**: replaces segmented controls. A dark capsule track with a white pill and black text on the chosen option, animated with matched geometry. Options size to their text, so nothing truncates.
- **`SoftCard` / `SoftRow`**: 18 pt continuous-corner glass panels, with a hairline border and a light-catching top edge. Rows use a title, an optional detail and a control on the right, divided by inset hairlines.
- **Sidebar**: black 35% over the base. The selected row is a glass row (white 7% fill plus a hairline) with a gradient-filled SF Symbol. The status dot is green when on.
- **Selection**: selected thumbnails and scenes get a 2 pt gradient ring and a soft magenta glow.
- **Background (`SoftBackground`)**: base colour, a violet haze from the top, a faint magenta haze at the bottom right, `SilkLines` (34 fine lines forming a slowly twisting ribbon in the brand gradient, 24 fps, never pinching to a point), and faint white/cyan/rose specks (`Sparkles`, with no glowing orbs any more).
- **Hero preview**: 18 pt rounded, 14% border, violet glow plus a deep black shadow.
- **Tour card**: a raised dark glass card, a gradient icon badge, and gradient Next/Done buttons.

## Principles and owner preferences

- Dark only. The app forces `.dark`.
- Keep the gradient for emphasis: the main button, the hero headline, selection, and badges. Everything else is quiet glass.
- The default scene for new users is **Galaxy · Midnight**: a *subtle starfield*. The owner explicitly disliked a visible spiral galaxy and Milky Way band. Keep it subtle.
- The scene choice lives behind one button that opens a picker sheet, rather than a grid always on show.
- Plain, friendly UK-English copy ("Colour", "Customise", "Recentre").
- Respect Reduce Motion and power saving. All decorative animation pauses.

## Brand assets

- `Resources/VantaLogo.svg` and `VantaLogoData.swift`: the "VANTA Spatial" wordmark. It is drawn white with a faint lavender fade at the bottom.
- `Resources/AppIcon-source.png`: the app icon source. `scripts/make-icon.swift` produces the icon, and `Xcode/Assets.xcassets/AppIcon.appiconset` holds the App Store icon sizes.
- `Resources/Splash.mp4`: the intro animation, played muted on first launch (and every launch if "Play intro every time" is on).
