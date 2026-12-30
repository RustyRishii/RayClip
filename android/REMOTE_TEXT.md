# Every text you can change

Use these names in the `"strings"` section. See REMOTE_UI.md for how to publish.

```json
"strings": {
  "toast_sent": "On your Mac!",
  "paired_device": "Linked to %1$s",
  "files_toast_sent": { "one": "File sent", "other": "%1$d files sent" }
}
```

- `%1$s` and `%1$d` are filled in by the app, for example with your Mac's name. Keep them as they are.
- Names with "one / other" need both forms, as shown above.
- Text inside JSON components (such as `"title"` on a row) is changed there, not here.

| name | text now |
|---|---|
| `app_name` | Rayclip |
| `bubble_desc` | Send clipboard to Rayclip |
| `btn_edit` | Edit |
| `btn_save` | Save |
| `device_name_limit_warning` | Device name must be 20 characters or less. |
| `status_not_paired` | Not paired yet. |
| `pair_intro` | Open Rayclip on your Mac, then scan the QR code on its screen. |
| `btn_scan_qr` | Scan QR code |
| `btn_show_code` | Show pairing QR |
| `btn_enter_code` | Enter code instead |
| `section_device_name` | Phone name |
| `title_pair_phone` | Pair with your Mac |
| `show_code_help` | On your Mac, open Rayclip and scan this code. |
| `qr_code_content_desc` | Pairing QR code |
| `waiting_for_peer` | Waiting for your Mac… (expires in 2 min) |
| `btn_cancel` | Cancel |
| `enter_code_help` | On your Mac, choose "Show pairing QR", then scan it here or type the 6-digit code. |
| `title_enter_code` | Enter pairing code |
| `hint_code` | 6-digit code |
| `btn_pair` | Pair |
| `btn_back` | Back |
| `btn_unpair` | Unpair this device |
| `btn_send_clipboard_now` | Send clipboard to Mac |
| `clip_from_phone` | Phone · %1$s |
| `clip_from_mac` | Mac · %1$s |
| `paired_device` | Paired · %1$s |
| `btn_clear_clipboard` | Clear all |
| `clear_clipboard_title` | Clear clipboard? |
| `clear_clipboard_body` | This removes the current Android clipboard and RayClip clipboard history on this phone. |
| `clear_clipboard_confirm` | Clear |
| `clear_clipboard_done` | Clipboard cleared |
| `send_help` | Tap to send from any app. Hold to snooze. |
| `btn_enable_overlay` | Floating button (Display over other apps) |
| `snooze_duration_title` | Snooze duration |
| `snooze_duration_dialog_title` | Snooze the floating button for |
| `snooze_until_resumed` | Until I bring it back |
| `snooze_minutes` | one: %1$d min / other: %1$d min |
| `snooze_hours` | one: %1$d hour / other: %1$d hours |
| `snooze_hours_minutes` | %1$s %2$s |
| `snooze_custom_enter` | Enter custom minutes |
| `snooze_caption` | Each time you snooze, it stays hidden this long |
| `snooze_caption_custom` | Custom time · drag the slider to pick a preset |
| `snooze_caption_indefinite` | Stays hidden until you tap Show now |
| `snooze_custom_title` | Custom snooze |
| `snooze_custom_message` | The floating button stays hidden for this many minutes each time you snooze it. |
| `snooze_custom_hint` | Minutes |
| `snooze_custom_suffix` | min |
| `snooze_custom_helper` | Minimum %1$d, maximum %2$d (7 days) |
| `snooze_custom_error` | Enter a number from %1$d to %2$d |
| `bubble_snoozed_title` | Floating button is snoozed |
| `bubble_snoozed_body_until` | Comes back at %1$s. Bring it back now to send clipboard from other apps. |
| `bubble_snoozed_body_indefinite` | Stays hidden until you bring it back. |
| `bubble_show_now` | Show now |
| `bubble_permission_opening` | Allow Display over other apps to enable the floating button |
| `bubble_enabled_toast` | Floating button enabled |
| `clipboard_history_title` | Recent clips |
| `clipboard_search_hint` | Search copied text |
| `clipboard_history_empty` | Things you copy will show up here for 10 days. |
| `clipboard_history_no_results` | No matching clips. |
| `clipboard_history_delete` | Delete |
| `clipboard_history_copied` | Copied to clipboard |
| `nav_home` | Home |
| `nav_folders` | Files |
| `nav_settings` | Settings |
| `files_history_title` | Received |
| `files_delete_history` | Clear history |
| `files_history_empty` | Files from your Mac will appear here.\nTo send a file, tap Share in another app and choose Rayclip. |
| `files_history_cleared` | History deleted |
| `files_history_unknown_size` | Unknown size |
| `files_open_failed` | Couldn't open Downloads |
| `unpair_confirm_title` | Unpair this device? |
| `unpair_confirm_body` | Rayclip will stop syncing with your Mac. |
| `unpair_confirm_action` | Unpair |
| `pair_error_network` | Couldn't reach the server. Check your connection. |
| `pair_error_invalid` | That code is invalid or expired. |
| `pair_error_expired` | Code expired. Generate a new one. |
| `pair_need_six` | Enter the 6-digit code. |
| `pair_error_qr_invalid` | This QR code is not a Rayclip pairing code. |
| `toast_sending` | Sending… |
| `toast_sent` | Clipboard sent ✓ |
| `toast_sent_offline` | Saved — your Mac is offline. It'll sync when it reconnects. |
| `toast_send_failed` | Send failed — check your connection |
| `toast_clipboard_empty` | Clipboard is empty |
| `toast_nothing_selected` | Nothing selected |
| `toast_not_paired` | Pair Rayclip with your Mac first |
| `toast_snoozed` | Floating button snoozed for %1$s |
| `toast_snoozed_indefinite` | Floating button snoozed until you bring it back |
| `bubble_snooze_target` | Snooze |
| `files_toast_none` | No files to send |
| `files_toast_same_wifi` | Keep both devices on Wi-Fi |
| `files_toast_failed` | File send failed |
| `files_toast_canceled` | Send canceled |
| `files_toast_sending` | one: Sending file to Mac… / other: Sending %1$d files to Mac… |
| `files_toast_sent` | one: File sent ✓ / other: %1$d files sent ✓ |
| `files_toast_received` | one: File received ✓ / other: %1$d files received ✓ |
| `files_notif_received_title` | one: Rayclip received a file / other: Rayclip received %1$d files |
| `peer_fallback` | Your other device |
| `notif_unpaired_title` | Rayclip unpaired |
| `notif_unpaired_body` | %1$s unpaired this device. Tap to pair again. |
| `notif_file_sending_title` | Sending to Mac |
| `notif_file_sending_body_one` | Sending file |
| `notif_file_sending_body_many` | Sending %1$d files |
| `notif_file_cancel` | Cancel |
| `notif_file_canceled` | Send canceled |
| `notif_file_unreachable` | Couldn't reach your Mac |
| `notif_file_failed` | Send failed |
| `screenshots_help` | Send new screenshots to your Mac. |
| `screenshot_mode_off` | Off |
| `screenshot_mode_one_tap` | Ask me |
| `screenshot_mode_auto` | Always |
| `shot_prompt_title` | New screenshot |
| `shot_prompt_body` | Send it to your Mac? |
| `shot_action_send` | Send to Mac |
| `shot_result_sent` | Screenshot sent ✓ |
| `shot_result_offline` | Saved — your Mac is offline. |
| `shot_result_failed` | Screenshot send failed |
| `shot_result_too_large` | Screenshot too large to send |
| `perm_images_needed` | Allow photo access to sync screenshots |
| `onboarding_skip` | Skip |
| `onboarding_next` | Next |
| `notif_title` | Rayclip running |
| `notif_body` | Clipboard sync active |
| `notif_body_snoozed` | Floating button snoozed until %1$s |
| `notif_body_snoozed_indefinite` | Floating button snoozed |
| `notif_action_snooze` | Snooze %1$s |
| `notif_action_snooze_indefinite` | Snooze |
| `notif_action_show` | Show now |
| `tile_send_label` | Send to Mac |
| `tile_send_subtitle` | Rayclip |
| `tile_send_subtitle_unpaired` | Not paired |
| `shortcut_send_short` | Send clip |
| `shortcut_send_long` | Send clipboard to Mac |
| `quick_send_body` | Send without the floating button: use the "Send to Mac" Quick Settings tile, or long-press the app icon. |
| `quick_send_manual_tile` | To add the tile, pull down Quick Settings, tap the edit (pencil) button, and drag "Send to Mac" into your tiles. |
| `btn_add_tile` | Add Quick Settings tile |
| `tile_added` | Tile added to Quick Settings |
| `tile_already_added` | Tile is already in Quick Settings |
| `tile_add_failed` | Couldn't add the tile. Add it from the Quick Settings edit panel. |
| `peer_mac_fallback` | your Mac |
| `tile_dialog_reading` | Reading clipboard… |
| `tile_dialog_sending` | Sending to %1$s… |
| `tile_dialog_sent` | Sent to %1$s |
| `tile_dialog_offline_title` | Saved for later |
| `tile_dialog_offline_body` | %1$s is offline. It'll get this clip when it reconnects. |
| `tile_dialog_failed_title` | Couldn't send |
| `tile_dialog_failed_body` | Check your connection and try again. |
| `tile_dialog_empty_body` | Copy some text first, then tap the tile again. |
| `tile_dialog_close` | Close |
| `tile_dialog_retry` | Retry |
| `share_app` | Tell a friend |
| `share_app_text` | I use Rayclip to copy and paste between my Android phone and my Mac. Try it: https://rayclip.app |
| `bubble_title` | Floating button |
| `version_label` | Rayclip %1$s |
| `battery_already_allowed` | Already allowed to keep running |
| `link_open_failed` | Couldn't open the link |
