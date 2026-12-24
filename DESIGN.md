---
version: alpha
name: Solvr
description: Two flat tones, a monospaced page of text, and a blue result at the right margin of each line.

colors:
  primary: "#0091FF"
  caret: "#007AFF"
  surface: "#2C2C2E"
  surface-list: "#1E1E1E"
  highlight: "rgba(255, 255, 255, 0.06)"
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
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text}"
    typography: "{typography.body}"
  page-title:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text}"
    typography: "{typography.title}"
  active-line:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.text}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
    height: 26px
  line-number:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-faint}"
    typography: "{typography.line-number}"
  line-number-active:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.text-subtle}"
    typography: "{typography.line-number}"
  result:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.primary}"
    typography: "{typography.body}"
  result-error:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.error}"
    typography: "{typography.body}"
  caret:
    backgroundColor: "{colors.caret}"
    width: 2px
    height: 16px
  list-pane:
    backgroundColor: "{colors.surface-list}"
    width: 212px
  list-row:
    backgroundColor: "{colors.surface-list}"
    textColor: "{colors.text}"
    typography: "{typography.row-title}"
    rounded: "{rounded.md}"
  list-row-selected:
    backgroundColor: "{colors.highlight}"
    textColor: "{colors.text}"
    typography: "{typography.row-title}"
    rounded: "{rounded.md}"
  list-row-preview:
    backgroundColor: "{colors.surface-list}"
    textColor: "{colors.text-muted}"
    typography: "{typography.caption}"
  list-row-stamp:
    backgroundColor: "{colors.surface-list}"
    textColor: "{colors.text-subtle}"
    typography: "{typography.caption-numeric}"
  summary-bar:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-muted}"
    typography: "{typography.summary}"
    height: 48px
  summary-bar-hover:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text}"
    typography: "{typography.summary-emphasis}"
  icon-button:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-muted}"
    width: 32px
    height: 28px
---

# Solvr

## Overview

**"The Answer in the Margin."** The interface is a page of text with a margin for answers. Text starts at the left, and each result sits at the right edge of the line that produced it. The result takes a color of its own, but it keeps the size and the weight of the text.

The register is product: the design serves a task that repeats many times a day. The look is discreet and precise, with standard macOS controls and no decoration. The text page has generous line spacing, and the list beside it is compact.

The signature is the column of blue results at the right margin. The trade-off is personality: the interface uses platform colors and platform typefaces, and the brand color appears only in the app icon.

**The Margin Rule.** A result shares the baseline of its line and aligns to the right margin.

## Colors

The referent is the Apple system palette for macOS, so the app looks native beside other Mac apps. The tokens hold the dark palette. The light palette has the same roles, with the values in the table below.

- **Signal Blue** (`primary`): the result of a line. The interface uses it for no other text.
- **Cursor Blue** (`caret`): the insertion point, with the same value in light and dark.
- **Raised Graphite** (`surface`): the text page and the window background.
- **Deep Graphite** (`surface-list`): the list pane, one tone darker than the page.
- **White Veil** (`highlight`): the active line and the selected row.
- **Soft White** (`text`): the body text, headings, and row titles.
- **Silver Grey** (`text-muted`): operators, connecting words, row previews, the summary, and icons.
- **Steel Grey** (`text-subtle`): comments, time stamps, and the number of the active line.
- **Iron Grey** (`text-faint`): the numbers of the inactive lines.
- **Alert Red** (`error`): the message that replaces a result.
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
| `surface` | `#F2F2F7` |
| `surface-list` | `#FFFFFF` |
| `highlight` | `rgba(0, 0, 0, 0.05)` |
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

In light, `text-muted` and `text-subtle` are the same grey. In dark, `text-muted` is one step lighter. The page is the darker surface in light and the lighter surface in dark.

The user can choose another light or dark theme for the whole window. The roles stay the same, but another theme can give headings an accent color.

Some pairs stay below a contrast of 4.5:1 because the palette keeps the platform values:

| Token on `surface` | Dark | Light |
|---|---|---|
| `primary` | 4.31 | 3.15 |
| `error` | 4.06 | 3.20 |
| `text-muted` | 4.85 | 2.92 |
| `text-subtle` | 4.27 | 2.92 |
| `text-faint` | 1.53 | 1.51 |
| `orange` | 6.24 | 2.07 |
| `green` | 6.89 | 1.99 |
| `brown` | 4.54 | 3.16 |
| `cyan` | 7.50 | 1.94 |
| `indigo` | 3.97 | 4.56 |

The `highlight` fill lowers each of these ratios on the active line. For example, `primary` falls to 3.58 in dark and to 2.83 in light.

## Typography

The pairing has two jobs. SF Pro, the sans serif of the system, sets the interface. SF Mono, its monospaced companion, sets the page, the line numbers, and the results. macOS supplies both typefaces, so the app ships no font files.

- **Main window sizes:** 11, 12, 13, and 22 px. The first three sizes are one pixel apart, so weight and color carry the hierarchy between them. Only `title` breaks away in size.
- **Page size:** `body` and `heading` share one size, and a heading differs by its bold weight. Line numbers are 11/13 of the page size.
- **Weights:** 400 for text, 600 for row titles and the hovered summary, and 700 for the title and headings.
- **Numerals:** time stamps and the summary use tabular figures. The monospaced face aligns the figures on the page.
- **Tracking and line height:** the interface text keeps the system values. The page has a line height of 2, which gives a line of 26 px at the default size.

The page values are defaults. The user can choose any installed monospaced family, a size from 9 to 32 px, and a line height from 1.0 to 3.0. If the chosen family has no bold face, a stroke of 3% of the font size thickens the headings. If the named family is not available to the app, the monospaced system font replaces it.

## Layout

Spacing uses a base of 4 px, with steps of 4, 8, 12, 16, and 24 px. The window has two panes: a list with a fixed width of 212 px, and a page that takes the remaining width. The minimum window size is 420 by 300 px.

- **Top band:** both panes reserve 52 px at the top. The window controls start 19 px from the left edge, at the middle of the band height, and the page has no visible title bar.
- **Page margins:** 24 px on the left and on the right. The title aligns to the same left margin and has 16 px below it.
- **Number column:** three digits wide, aligned right, with 16 px between the numbers and the text.
- **Result column:** as wide as the widest result, with 16 px between the text and the results. The text wraps before this column.
- **List:** 8 px on each side of the rows and 4 px between them.
- **Page end:** 24 px of space below the last line.

The page has no maximum measure: a wider window moves the results farther from the text.

## Elevation & Depth

The interface is flat. The two panes differ only by tone, with no divider and no shadow between them. The active line and the selected row add a translucent fill over their pane.

Depth above the window belongs to the system: menus and alerts use the platform material. The app icon has a neutral shadow (opacity 0.5) and translucency (0.3), which macOS renders.

**The Two Tones Rule.** Tone alone separates the list from the page.

## Shapes

The corner hierarchy has two steps. The active line uses `sm`, and the list rows use `md`. The panes have square corners inside the rounded window that macOS draws.

The main window has no strokes. The brand mark is an S made of three separate bands, with curved outer corners and cut ends.

## Components

- **`page`:** a flat surface with no border.
- **`page-title`:** an editable field with no fill, no border, and no focus ring. It takes the system label color, which matches `text` in the default theme. It does not follow another theme.
- **`active-line`:** a fill behind the line that holds the insertion point, inset 8 px from each edge of the page. The height is the page size multiplied by the line height. The fill disappears while text is selected.
- **`line-number`:** centered on the height of the line. The number of the active line changes to `text-subtle`.
- **`result`:** aligned right at the 24 px margin. It has no fill, no hover state, and no label.
- **`result-error`:** takes the place and the type of the result, and only the color changes.
- **`caret`:** 2 by 16 px, centered on the line. It keeps this size when the page size changes.
- **`list-pane`:** scrolls below the top band. The scroll knob has an opacity of 0.35 in a scroller 12 px wide, with no visible track. The page uses the same scroller.
- **`list-row`:** padding of 12 px on the sides and 8 px above and below, with 4 px between its two lines. Each line truncates instead of wrapping. The row has no hover fill.
- **`list-row-selected`:** adds the `highlight` fill. On this fill, `text-muted` has a contrast of 4.90 in dark and 2.92 in light, and `text-subtle` has 4.31 in dark and 2.92 in light.
- **`list-row-preview`:** one line below the row title. In light, the preview and the stamp have a contrast of 3.26 on the list pane.
- **`list-row-stamp`:** aligned right, on the baseline of the row title. It shows `HH:mm` for the current day and `dd/MM/yy` for an earlier day.
- **`summary-bar`:** centered text across the page, with 16 px of side padding. On hover, the text changes to `text` and to the 600 weight.
- **`icon-button`:** a system symbol at 15 px in a target of 32 by 28 px, with no fill and no hover state. Icons come from SF Symbols.

The settings window is 500 px wide and uses grouped rows with a control height of 24 px. The default theme keeps the native fills, fields, and accent color. Another theme colors the window with `surface-list`, the rows with `surface`, and the controls with `primary`. Its fields have a corner of 6 px, a border of 1 px, and a height of 22 px. Help and error text use the system caption size (10 px). Error text uses the system red in every theme.

## Do's and Don'ts

- **Do** set the result in the same family, size, and weight as its line, and let color and position separate it.
- **Don't** use `coral` as an interface accent. It belongs to the brand mark, and near `error` it reads as a second red.
