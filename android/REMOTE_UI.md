# Rayclip remote UI guide

Every screen in the app is drawn from one JSON document in Firebase. Change it, publish, and the app
updates without a Play Store release.

- Firebase: Remote Config > parameter `home_settings_ui` (type JSON)
- Built-in version: `app/src/main/assets/default_ui.json`
- Every changeable text: `REMOTE_TEXT.md`

## How it works

1. The app opens with the last published JSON it saved, or the built-in one. It never waits.
2. It asks Firebase for the latest JSON, and listens for new publishes while it is open.
3. The parser checks the JSON and skips anything it doesn't understand.
4. Each component becomes a real Android view. There is no web page involved.
5. The JSON is saved for next time, including offline.

If the app is closed, a change reaches that phone the next time the app is opened.

| file in `app/src/main/java/com/rayclip/app/remoteui/` | job |
|---|---|
| `RemoteUi.kt` | gets the JSON from Firebase and saves it |
| `UiConfigParser.kt` | checks the JSON |
| `UiConfig.kt` | lists every component, action and native block |
| `UiMemory.kt` | remembers values, and handles `showIf` and `{{...}}` |
| `UiViewFactory.kt` | draws components |
| `ScreenAdapter.kt` | shows a screen as a recycling list |
| `ThemeApplier.kt`, `UiText.kt` | apply the theme and wording to built-in views |
| `UiActions.kt` | runs actions |

## Publishing

1. Copy the section to change from `default_ui.json`, and edit it.
2. Copy the full JSON and run `./check-ui.sh`. It checks your clipboard.
3. In Firebase, edit `home_settings_ui`, paste under **Debug app**, and publish.
4. Check it in Rayclip Debug.
5. Paste the same JSON into **Default value** and publish. That is when users get it.

To undo, use Remote Config's change history.

Two rules:

- A screen section you include replaces that whole screen. Leave a section out to keep the built-in one.
- Each publish replaces the last. Keep all your changes in the same JSON.

## Sections

| section | changes |
|---|---|
| `home`, `files`, `settings` | the three tabs |
| `pairing`, `pairing_code` | the screens before pairing |
| `permissions` | "Why these permissions?" |
| `onboarding` | first-launch pages |
| `screens` | new screens and sheets you invent |
| `theme` | colours, corners, spacing and font everywhere |
| `header` | the bar at the top |
| `tabs` | the bar at the bottom |
| `lists` | how clips and files look |
| `bubble` | the floating button |
| `strings` | messages, dialogs, notifications and other built-in text |
| `state` | starting values for your own keys |

`"schema": 1` is always required.

## Components

| type | what it is | fields |
|---|---|---|
| `text` | words | `text`, `style` (`display`, `title`, `headline`, `body`, `caption`, `overline`), `size`, `icon`, `align` (`start`, `center`), `textColor` |
| `button` | button | `text`, action, `style` (`primary`, `soft`, `inverse`, `text`), `icon`, `background`, `textColor` |
| `image` | picture | `source` (`transfer`, `files`, `lock`, `send` or an https link), `height`, `background`, `corner`, `description`, action |
| `row` | list row | `title`, `body`, `icon`, `value` (text on the right), action, `textColor` |
| `card` | box holding other components | `children`, `background`, `padding`, action |
| `banner` | coloured row | same as `row`, plus `background` |
| `section` | small heading | `text`, `textColor` |
| `badge` | small label | `text`, `icon`, `align` (`start`, `center`, `end`), `background`, `textColor` |
| `toggle` | on/off switch | `title`, `body`, `icon`, `key`, `save` |
| `choice` | pick one | `key`, `options` (each with `label` and `value`), `save` |
| `expand` | opens and closes | `title`, `icon`, `children` |
| `columns` | 2 to 4 side by side | `children`, `gap` |
| `carousel` | scrolls sideways | `children`, `itemWidth`, `gap` |
| `progress` | progress bar | `percent` (leave out for a moving bar), `color` |
| `divider` | thin line | `color` |
| `spacer` | empty space | `height` |
| `native` | built-in block, see below | `id`, `texts`, `icons`, `hide`, `background` (cards only), `textColor` |

Every component also accepts `marginTop`, `showIf`, `hideIf`, `minVersion` and `maxVersion`
(Android `versionCode`).

- Colours are `#RRGGBB`, `#AARRGGBB` or a theme colour name such as `primary`.
- `native`, `section` and `banner` can't go inside another component. Nesting stops at 3 levels.
- Pictures from a link appear after the screen does, and not at all offline.

## Actions

Add `"action"` to a button, row, banner, card or image.

| action | does |
|---|---|
| `open_screen`, `open_sheet` | opens `"screen"`, as a page or sliding up from the bottom |
| `close` | closes the current screen or sheet |
| `open_url` | opens `"url"`, which must start with https:// |
| `set` | stores `"value"` under `"key"` |
| `show_message` | shows `"message"` briefly |
| `copy_text` | copies `"value"` |
| `open_home`, `open_files`, `open_settings` | switches tab |
| `send_clipboard` | sends the clipboard to the Mac |
| `scan_qr`, `enter_code` | starts pairing |
| `toggle_bubble`, `show_bubble`, `choose_snooze` | floating button controls |
| `add_tile` | adds the Quick Settings tile |
| `clear_clips`, `clear_files` | clears history |
| `open_downloads` | opens the Downloads folder |
| `open_permissions` | opens "Why these permissions?" |
| `ignore_battery` | asks to keep running in the background |
| `get_mac`, `rate_app`, `share_app` | Mac download, Play Store page, share |
| `unpair` | asks, then unpairs |

For several at once, use a list:
`"actions": [{ "action": "set", "key": "seen", "value": "yes" }, { "action": "close" }]`

## Making things change on tap

A **key** is a name you invent. `set`, `toggle` and `choice` store a value under it. Any component
can react with `showIf` or `hideIf`, or show the value with `{{key}}`.

```json
{
  "schema": 1,
  "state": { "car": "none" },
  "home": [
    {
      "type": "card",
      "hideIf": { "tip_seen": "yes" },
      "children": [
        { "type": "text", "style": "headline", "text": "Hi {{app.phone_name}}!" },
        {
          "type": "button",
          "style": "soft",
          "text": "Got it",
          "action": "set",
          "key": "tip_seen",
          "value": "yes",
          "save": true
        }
      ]
    },
    {
      "type": "card",
      "children": [
        { "type": "text", "style": "headline", "text": "Pick a car" },
        {
          "type": "choice",
          "key": "car",
          "options": [
            { "label": "Lamborghini", "value": "lambo" },
            { "label": "BMW", "value": "bmw" }
          ]
        },
        { "type": "text", "text": "You picked {{car}}.", "hideIf": { "car": "none" } }
      ]
    },
    { "type": "native", "id": "send_card" },
    { "type": "native", "id": "bubble_card" },
    { "type": "native", "id": "bubble_snoozed" },
    { "type": "native", "id": "clipboard_history", "marginTop": 14 }
  ]
}
```

- `"save": true` remembers the value after the app closes. Without it, the value resets.
- `toggle` stores `on` or `off`.
- With several keys in `showIf`, all must match. With several in `hideIf`, any one hides it.

The app also provides these, which you can read but not set:

| key | value |
|---|---|
| `app.paired` | `yes` or `no` |
| `app.bubble` | `on` or `off` |
| `app.screenshots` | `off`, `one_tap` or `auto` |
| `app.mac_name`, `app.phone_name` | device names |
| `app.version` | such as `0.3.6` |

## New screens and sheets

```json
{
  "schema": 1,
  "home": [
    { "type": "banner", "icon": "rocket", "title": "See what's new", "action": "open_screen", "screen": "whats_new" },
    { "type": "native", "id": "send_card" },
    { "type": "native", "id": "bubble_card" },
    { "type": "native", "id": "bubble_snoozed" },
    { "type": "native", "id": "clipboard_history", "marginTop": 14 }
  ],
  "screens": {
    "whats_new": {
      "title": "What's new",
      "content": [
        { "type": "badge", "text": "NEW" },
        { "type": "text", "style": "title", "text": "Faster sending" },
        { "type": "button", "text": "More", "action": "open_sheet", "screen": "details" }
      ]
    },
    "details": {
      "title": "Details",
      "content": [
        { "type": "text", "text": "This slides up from the bottom." },
        { "type": "button", "text": "Close", "action": "close" }
      ]
    }
  }
}
```

## Look and feel

Include only what you want to change. The `theme` values here are the defaults.

```json
{
  "schema": 1,
  "theme": {
    "colors": {
      "background": "#F6F6F6",
      "surface": "#FFFFFF",
      "fill": "#F4F4F5",
      "line": "#E7E7EA",
      "text": "#0A0A0A",
      "textSecondary": "#52525B",
      "textMuted": "#656569",
      "primary": "#0A0A0A",
      "onPrimary": "#FFFFFF",
      "onPrimaryMuted": "#A1A1AA",
      "success": "#16A34A",
      "warning": "#D97706",
      "error": "#DC2626"
    },
    "corners": { "card": 24, "button": 18, "icon": 12 },
    "spacing": { "gap": 12, "side": 16, "card": 16 },
    "font": "default",
    "textScale": 100
  },
  "header": { "title": "Rayclip", "logo": true, "icon": "zap", "background": "#0A0A0A", "iconColor": "#FFFFFF" },
  "tabs": { "files": { "label": "Inbox", "icon": "folder", "hidden": false } },
  "lists": {
    "clips": { "lines": 4, "size": 16, "icon": true, "time": true, "delete": true, "macIcon": "laptop", "phoneIcon": "phone" },
    "files": { "badge": true, "details": true, "arrow": true }
  },
  "bubble": { "icon": "send", "size": 52, "background": "#FFFFFF", "border": "#000000", "iconColor": "#0A0A0A" },
  "strings": { "toast_sent": "On your Mac!", "btn_pair": "Connect" }
}
```

- Fonts: `default`, `condensed`, `serif`, `mono`, `casual`. `textScale` is 80 to 140 percent.
- Only the `files` tab can be hidden.

## Native blocks

These do real work in Kotlin, such as reading the clipboard. JSON can move, reword, recolour and
partly hide them. Leave one out to hide it. Required ones are added back at the end.

| screen | id | `texts` | `icons` | `hide` |
|---|---|---|---|---|
| home | `send_card` (required) | `button` | `art`, `button` | `art` |
| home | `bubble_card` | `title`, `body` | `icon` | `icon`, `body` |
| home | `bubble_snoozed` | `title`, `button` | `icon` | `icon` |
| home, pairing | `clipboard_history` (required) | `title` | `empty` | `search`, `clear` |
| files | `file_history` (required) | `title`, `button`, `empty` | `empty` | `button` |
| settings | `screenshots_card` | `body` | `icon` | `icon`, `body` |
| settings | `quick_send_card` | `body`, `button` | `icon`, `button` | `icon`, `body` |
| settings | `device_name_card` | | | |
| settings | `unpair` (required) | `title` | `icon` | `icon` |
| settings | `version` | | | |
| pairing | `pair_card` (required) | `title`, `body`, `scan_button`, `code_button` | `art`, `scan_button`, `code_button` | `art`, `body` |
| pairing_code | `code_card` (required) | `title`, `body`, `pair_button`, `scan_button`, `back_button` | `icon`, `scan_button` | `icon`, `body`, `scan_button` |
| permissions | `permission_details` (required) | | | |

## Onboarding

`skip`, `next` and `start` are button labels. `pages` holds up to 6 pages, each with a `content`
list. Copy the built-in one from `default_ui.json` to start. A new user can see the built-in pages if
yours take more than about 2 seconds to arrive on first launch.

## Icons

`alert`, `arrow_right`, `battery`, `bell`, `book`, `bubble`, `calendar`, `camera`, `car`, `chart`,
`check`, `clipboard`, `clock`, `cloud`, `code`, `coffee`, `copy`, `credit_card`, `crown`,
`download`, `external`, `eye`, `flame`, `folder`, `folder_open`, `gift`, `globe`, `grid`, `heart`,
`help`, `home`, `image`, `info`, `keyboard`, `laptop`, `link`, `lock`, `mail`, `map_pin`, `message`,
`mic`, `minus`, `moon`, `music`, `pencil`, `phone`, `plus`, `qr`, `refresh`, `rocket`, `search`,
`send`, `settings`, `share`, `shield`, `sparkles`, `star`, `sun`, `swap`, `thumbs_up`, `trash`,
`trophy`, `upload`, `user`, `users`, `video`, `wifi`, `x`, `zap`

## What still needs an app release

- New component types, icons or fonts, and new features or permissions
- The app's name, launcher icon and splash screen
- Names shown by Android itself: the tile in the edit panel, the share and text-selection menus, and
  notification categories
- The permission explanations, which are a Google Play disclosure
- Android's own dialogs, such as permission requests

## Adding a new component type

1. `UiConfig.kt`: add a data class inside `UiNode`.
2. `UiConfigParser.kt`: read its fields in `node()`.
3. `UiMemory.kt`: add it to `resolve()`.
4. `UiViewFactory.kt`: draw it in `build()`.

App versions without the new type skip it.
