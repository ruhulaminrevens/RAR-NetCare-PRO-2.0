# RAR NetCare PRO design system

Every screen is built from the parts below, in `app/lib/design/`. A new screen
uses these parts and these sizes. It does not set its own padding, radius,
font size or icon size.

## Tokens (`nc_tokens.dart`)

| Token | Values | Use |
| --- | --- | --- |
| `NcType` | hero 34, page 24, value 20, card 16, item 14, body 14, caption 12.5, tag 11 | The only text sizes. The theme maps them to Material text styles. |
| `NcSpace` | xs 4, sm 8, md 12, lg 16, xl 24; `card` 16, `gap` 12, `maxWidth` 1180 | Padding inside a card is `card`. Space between cards is `gap`. |
| `NcSpace.page(width)` | 32 on a wide screen, 24 on a tablet, 16 on a phone | Side gutter of every page. |
| `NcRadius` | sm 12, md 16, lg 20 | Cards use md. Inputs and tiles use sm. |
| `NcAccent` | home, wifi, nearby, tracker, isp | One colour per section. A page uses its section's accent. |
| `NcTone` | good, fair, poor, neutral | Status colour for a number or a notice. |

## Text styles (`nc_theme.dart`)

| Style | Size / weight | Use |
| --- | --- | --- |
| `displaySmall` | 34 / 900, tabular figures | The one hero number on a page. |
| `headlineSmall` | 24 / 900 | Page title, in `NcPageHeader` only. |
| `titleLarge` | 20 / 800, tabular figures | A metric value. |
| `titleMedium` | 16 / 700 | Card title, in `NcCardHeader`. |
| `titleSmall` | 14 / 700 | Item title inside a card. |
| `bodyMedium` / `bodySmall` | 14 / 12.5 | Text and footnotes. |
| `labelSmall` | 11 / 800 | Tags and section labels only. Not for footnotes. |

## Components (`nc_components.dart`)

| Component | Use |
| --- | --- |
| `ncPagePadding(context)` | Padding of every scrolling page: the gutter, centred to `maxWidth`, with room at the bottom. |
| `NcPageHeader` | Page title with a 44 px icon badge and a one-line subtitle. Once per page. |
| `NcSectionLabel` | Small capitals above a group of cards. Never repeats the card title below it. |
| `NcCard` | Every card. `highlight` only for the page's main card. |
| `NcCardHeader` | Card title row: 36 px icon badge, title, optional subtitle and one trailing action. |
| `NcMetricTile` | A live number with a label, unit, tone and a small trend line. Fixed height, so a row of tiles lines up. |
| `NcStat` / `NcGrid` | A label and value in a responsive grid. Pass `itemHeight` so every tile in a grid is the same height. |
| `NcActions` | A row of buttons that wraps on narrow screens. Each button keeps its own width, up to `NcButton.maxWidth`, instead of stretching across a wide page. |
| `NcInfoRow` | A label on the left and a value on the right, in a list. |
| `NcNotice` | A one-line note, warning or error inside or above a card, with an optional action. |
| `NcEmptyState` | What to show when there is nothing yet, or while loading. Always says what to do next. |
| `NcIconSize` | page 44, card 36, row 32. No other badge sizes. |

## Rules

1. One card system. No hand-made `Container` cards.
2. Every page has a title once. The top bar shows the app name, not the page title.
3. Every list or result area has an empty, loading and error state.
4. Numbers use tabular figures so columns line up.
5. Equal controls look the same: one filled button per card for the main action.
6. No decorative gradients or stripes on cards. Accent colour marks the section and the page's main card only.
7. Text sizes, spacing, radii and icon sizes come from the tokens above.
