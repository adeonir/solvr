---
version: alpha
name: Solvr
description: Two flat tones, a monospaced page of text, and a blue result for each line.

colors:
  primary: "#0091FF"
  caret: "#007AFF"
  background: "#1E1E1E"
  sidebar: "#2C2C2E"
  highlight: "rgba(255, 255, 255, 0.06)"
  selection: "rgba(255, 255, 255, 0.07)"
  border: "rgba(255, 255, 255, 0.12)"
  text: "rgba(255, 255, 255, 0.85)"
  text-muted: "#98989D"
  text-subtle: "#8E8E93"
  text-faint: "#48484A"
  error: "#FF4245"
  orange: "#FF9230"
  green: "#30D158"
  brown: "#B78A66"
  cyan: "#00D2E0"
  indigo: "#6D7CFF"
  coral: "#E35A3C"

typography:
  title:
    fontFamily: "SF Pro"
    fontSize: 22px
    fontWeight: 700
  row-title:
    fontFamily: "SF Pro"
    fontSize: 13px
    fontWeight: 600
  caption:
    fontFamily: "SF Pro"
    fontSize: 11px
    fontWeight: 400
  caption-numeric:
    fontFamily: "SF Pro"
    fontSize: 11px
    fontWeight: 400
    fontFeature: '"tnum"'
  summary:
    fontFamily: "SF Pro"
    fontSize: 12px
    fontWeight: 400
    fontFeature: '"tnum"'
  summary-emphasis:
    fontFamily: "SF Pro"
    fontSize: 12px
    fontWeight: 600
    fontFeature: '"tnum"'
  body:
    fontFamily: "SF Mono"
    fontSize: 13px
    fontWeight: 400
    lineHeight: 2
  heading:
    fontFamily: "SF Mono"
    fontSize: 13px
    fontWeight: 700
    lineHeight: 2
  line-number:
    fontFamily: "SF Mono"
    fontSize: 11px
    fontWeight: 400

rounded:
  sm: 6px
  md: 8px

spacing:
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 24px

components:
  page:
    backgroundColor: "{colors.background}"
    textColor: "{colors.text}"
    typography: "{typography.body}"
  page-title:
    backgroundColor: "{colors.background}"
    textColor: "{colors.text}"
    typography: "{typography.title}"
  active-line:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.text}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
  line-number:
    backgroundColor: "{colors.background}"
    textColor: "{colors.text-faint}"
    typography: "{typography.line-number}"
  line-number-active:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.text-subtle}"
    typography: "{typography.line-number}"
  result:
    backgroundColor: "{colors.background}"
    textColor: "{colors.primary}"
    typography: "{typography.body}"
  result-error:
    backgroundColor: "{colors.background}"
    textColor: "{colors.error}"
    typography: "{typography.body}"
  caret:
    backgroundColor: "{colors.caret}"
    width: 2px
    height: 16px
  list-pane:
    backgroundColor: "{colors.sidebar}"
  list-row:
    backgroundColor: "{colors.sidebar}"
    textColor: "{colors.text}"
    typography: "{typography.row-title}"
    rounded: "{rounded.md}"
  list-row-selected:
    backgroundColor: "{colors.selection}"
    textColor: "{colors.text}"
    typography: "{typography.row-title}"
    rounded: "{rounded.md}"
  list-row-preview:
    backgroundColor: "{colors.sidebar}"
    textColor: "{colors.text-muted}"
    typography: "{typography.caption}"
  list-row-stamp:
    backgroundColor: "{colors.sidebar}"
    textColor: "{colors.text-subtle}"
    typography: "{typography.caption-numeric}"
  summary-bar:
    backgroundColor: "{colors.background}"
    textColor: "{colors.text-muted}"
    typography: "{typography.summary}"
  summary-bar-hover:
    backgroundColor: "{colors.background}"
    textColor: "{colors.text}"
    typography: "{typography.summary-emphasis}"
  icon-button:
    backgroundColor: "{colors.background}"
    textColor: "{colors.text-muted}"
---

# Solvr

## Overview

The interface is a page of text with a result for each line. The result takes a color of its own, but it keeps the size and the weight of the text.

The register is product: the design serves a task that repeats many times a day. The look is discreet and precise, with standard macOS controls and no decoration. The text page has generous line spacing, and the list beside it is compact.

The signature is the blue results. The trade-off is personality: the interface uses platform colors and platform typefaces, and the brand color appears only in the app icon.

## Colors

The referent is the Apple system palette for macOS, so the app looks native beside other Mac apps. The tokens hold the dark palette. The light palette has the same roles, with the values in the table below.

- **Signal Blue** (`primary`): the result of a line. The interface uses it for no other text.
- **Cursor Blue** (`caret`): the insertion point, with the same value in light and dark.
- **Deep Graphite** (`background`): the text page and the window background.
- **Raised Graphite** (`sidebar`): the list pane, one tone apart from the page.
- **White Veil** (`highlight`): the active line.
- **Text Veil** (`selection`): the selected sheet. In every theme, it is the color of `text` at 7% opacity.
- **Hairline Veil** (`border`): the separators between rows and the edges of fields.
- **Soft White** (`text`): the body text, headings, and row titles.
- **Silver Grey** (`text-muted`): operators, connecting words, row previews, the summary, and icons.
- **Steel Grey** (`text-subtle`): comments, time stamps, and the number of the active line.
- **Iron Grey** (`text-faint`): the numbers of the inactive lines.
- **Alert Red** (`error`): the message or the icon that replaces a result.
- **Signal Orange** (`orange`): numbers and monetary values in the text.
- **Leaf Green** (`green`): dates in the text.
- **Leather Brown** (`brown`): times of day in the text.
- **Ice Cyan** (`cyan`): quantities and units in the text.
- **Iris Indigo** (`indigo`): names in the text.
- **Ember Coral** (`coral`): the brand mark on the app icon, over a near-black ground (`display-p3 0.11373 0.11373 0.12157`). The menu bar version of the mark is monochrome and takes its color from the system.

| Token | Light value |
|---|---|
| `primary` | `#0088FF` |
| `caret` | `#007AFF` |
| `background` | `#FFFFFF` |
| `sidebar` | `#F2F2F7` |
| `highlight` | `rgba(0, 0, 0, 0.05)` |
| `selection` | `rgba(0, 0, 0, 0.07)` |
| `border` | `rgba(0, 0, 0, 0.1)` |
| `text` | `rgba(0, 0, 0, 0.85)` |
| `text-muted` | `#8E8E93` |
| `text-subtle` | `#8E8E93` |
| `text-faint` | `#C7C7CC` |
| `error` | `#FF383C` |
| `orange` | `#FF8D28` |
| `green` | `#34C759` |
| `brown` | `#AC7F5E` |
| `cyan` | `#00C3D0` |
| `indigo` | `#6155F5` |

In light, `text-muted` and `text-subtle` are the same grey. In dark, `text-muted` is one step lighter. In the default theme, the sidebar is the lighter surface in dark and the darker surface in light.

The user can choose another light or dark theme for the whole main window. The roles stay the same, but another theme can give headings an accent color.

Some pairs stay below a contrast of 4.5:1 because the palette keeps the platform values:

| Token on `background` | Dark | Light |
|---|---|---|
| `primary` | 5.16 | 3.52 |
| `error` | 4.86 | 3.57 |
| `text-muted` | 5.81 | 3.26 |
| `text-subtle` | 5.11 | 3.26 |
| `text-faint` | 1.83 | 1.68 |
| `orange` | 7.47 | 2.31 |
| `green` | 8.25 | 2.22 |
| `brown` | 5.43 | 3.53 |
| `cyan` | 8.97 | 2.16 |
| `indigo` | 4.75 | 5.09 |

The `highlight` fill lowers each of these ratios on the active line. For example, `primary` falls to 4.35 in dark and to 3.15 in light.

## Typography

The pairing has two jobs. SF Pro, the sans serif of the system, sets the interface. SF Mono, its monospaced companion, sets the page, the line numbers, and the results. macOS supplies both typefaces, so the app ships no font files.

- **Main window sizes:** 11, 12, 13, and 22 px. The first three sizes are one pixel apart, so weight and color carry the hierarchy between them. Only `title` breaks away in size.
- **Page size:** `body` and `heading` share one size, and a heading differs by its bold weight. Line numbers are 11/13 of the page size.
- **Weights:** 400 for text, 600 for row titles and the hovered summary, and 700 for the title and headings.
- **Numerals:** time stamps and the summary use tabular figures. The monospaced face aligns the figures on the page.
- **Tracking and line height:** the interface text keeps the system values. The page has a line height of 2, which gives a line of 26 px at the default size.

The page values are defaults. The user can choose any installed monospaced family, a size from 9 to 32 px, and a line height from 1.0 to 3.0. If the chosen family has no bold face, a stroke of 3% of the font size thickens the headings. If the named family is not available to the app, the monospaced system font replaces it.

## Elevation & Depth

The interface is flat. The two panes differ only by tone, with no divider and no shadow between them. The active line and the selected row add a translucent fill over their pane.

Depth above the window belongs to the system: menus and alerts use the platform material. The app icon has a neutral shadow (opacity 0.5) and translucency (0.3), which macOS renders.

**The Two Tones Rule.** Tone alone separates the list from the page.

## Shapes

The corner hierarchy has two steps. The active line uses `sm`, and the list rows use `md`. The panes have square corners inside the rounded window that macOS draws. The page has no visible title bar.

The brand mark is an S made of three separate bands, with curved outer corners and cut ends.

## Components

- **`page`:** a flat surface with no border.
- **`page-title`:** an editable field with no fill, no border, and no focus ring. It takes the system label color, which matches `text` in the default theme. It does not follow another theme.
- **`active-line`:** a fill behind the line that holds the insertion point. The fill disappears while text is selected.
- **`line-number`:** the number of the active line changes to `text-subtle`.
- **`result`:** no fill, no hover state, and no label.
- **`result-error`:** takes the place and the type of the result, and only the color changes. A line that depends on an error shows the `exclamationmark.circle` symbol at the size of the page text, with its message in a tooltip.
- **`caret`:** 2 by 16 px. It keeps this size when the page size changes.
- **`list-pane`:** the scroll knob has an opacity of 0.35, with no visible track. The page uses the same scroller.
- **`list-row`:** each line truncates instead of wrapping. The row has no hover fill.
- **`list-row-selected`:** adds the `selection` fill. On this fill, `text-muted` has a contrast of 3.91 in dark and 2.50 in light, and `text-subtle` has 3.44 in dark and 2.50 in light.
- **`list-row-preview`:** on the list pane, the preview has a contrast of 4.85 in dark and the stamp has 4.27. In light, both have 2.92.
- **`list-row-stamp`:** shows `HH:mm` for the current day and `dd/MM/yy` for an earlier day. In Recently Deleted, it shows the days left until the permanent deletion, as in `12 days left`.
- **`summary-bar`:** on hover, the text changes to `text` and to the 600 weight.
- **`icon-button`:** a system symbol at 15 px, with no fill and no hover state. Icons come from SF Symbols.

The settings window uses grouped rows. It keeps the native macOS colors, fields, and accent color with every theme, and follows the appearance. Help and error text use the system caption size (10 px). Error text uses the system red in every theme.

## Do's and Don'ts

- **Do** set the result in the same family, size, and weight as its line, and let color separate it.
- **Don't** use `coral` as an interface accent. It belongs to the brand mark, and near `error` it reads as a second red.
