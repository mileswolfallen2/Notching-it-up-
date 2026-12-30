# Changelog

All notable changes to Notching it up are documented here.
## [Unreleased]

### Changed

- Redesigned AI usage panel. Each plan is now a card with a meter for every limit the provider reports, such as session, weekly, and per model, each with its own reset countdown. A refresh button syncs all signed-in accounts at once. The compact option now shows one-line cards in a grid.
- The Bluetooth panel uses the same cards and meters, shows left, right, and case levels when a device reports them, and explains when Bluetooth is off or access is missing.
- The Bluetooth live activity shows the battery level when a device connects.

### Removed

- Chat in the AI tab, including its settings and the Apple Intelligence and Ollama backends. New Claude sign-ins no longer request permission to send messages.

### Fixed

- Bluetooth devices no longer appear twice, and speakers and headphones are recognized by device type instead of by name.
- Battery levels now appear for headsets that macOS leaves out of its system report, and no longer jump between the left, right, and case readings.
- Bluetooth detection no longer launches a system process every two seconds, and no longer triggers the Bluetooth permission prompt outside setup.
- Long device names no longer push the Bluetooth live activity off center behind the notch.
- The Bluetooth settings button opens the Bluetooth pane.
- A plan whose sign-in expired stays in the AI tab with a prompt to sign in again instead of disappearing.
- Resets more than a few days away show a date instead of an ambiguous weekday.

## [0.2.6.3]

### Added

- Weather tab. Choose a city manually and see current conditions plus a five-day forecast, with Celsius or Fahrenheit. Weather uses Open-Meteo, so there is no API key and no location permission. It can be enabled, hidden, and reordered like the other top-bar tabs.
- Accessibility and reduced-motion support. Notching it up now follows the macOS Reduce Motion preference and adds a manual "Reduce motion" option in Appearance settings. When motion is reduced, the notch spring, tab capsule, live activities, idle face blinking, status visualizer, marquee scrolling, hover feedback, and other decorative animations become instant.
- VoiceOver labels and keyboard improvements across the notch: music controls, the volume slider, Pomodoro controls, quick notes, tab buttons, and the closed-notch activity now announce useful labels, values, and hints. Escape closes the open notch, and the tab bar supports arrow-key navigation.
- A Motion tab in the hidden Developer panel. It previews the notch spring, tab capsule, panel transition, live activity, idle face, visualizer, marquee, album-art crossfade, slider, AI ring, HUD, hover feedback, and onboarding step, so each animation can be checked with and without reduced motion.
- A Join button in the Calendar list for Zoom, Google Meet, Microsoft Teams, Webex, Whereby, and Jitsi meetings. It appears 15 minutes before the event starts and stays visible while the meeting is in progress.
- Hovering the music visualizer in the closed notch now blurs it and shows a play or pause button, so playback can be controlled without opening the notch.
- Chat in the AI tab, off by default. Turn on “Show chat in the AI tab” in AI settings, then switch between Chat and Usage to ask Apple Intelligence on supported Macs, the Claude, ChatGPT, Antigravity, or Copilot account already signed in for usage, or a local Ollama server. Apple Intelligence has its own on/off switch, and provider and model are configurable in AI settings with a check for Ollama connectivity.
- Grok Build Plus as a manual AI usage plan option in AI settings.

### Changed

- Small AI tab polish: smoother Chat/Usage switching and cleaner chat bubble/composer spacing.
- The unselected top-bar tab hover highlight is taller and rounder; the selected capsule is unchanged.
- Hover-to-open is now off by default. Turn on "Open notch on hover" in Settings to open the notch by hovering over it.
- Hovering the closed-notch visualizer no longer opens the notch, so the play or pause control stays usable.
- Settings, onboarding, and the notch now share one reduced-motion policy instead of animating individually, so enabling the option takes effect consistently across the app.

### Fixed

- The open-notch shadow now follows the full height of the open notch on every tab instead of shrinking to match the current tab's content.
- Card hover shadows in the AI, Bluetooth, and Weather tabs now share the notch's shadow style at 80% size, so hover feedback is consistent across tabs.
- Hardened several crash-prone paths: empty download lists, duplicate Bluetooth device addresses, missing battery data, screen lookups, and removing a custom visualizer no longer force-unwrap values or trap.
- Stopped the idle face and music visualizer timers when their views go away, so timers no longer accumulate across repeated opens.
- Fixed main-actor isolation issues in the display cache and the Shelf open-with panel.
- Guarded album artwork color calculations against empty images and pure black covers, avoiding invalid color values.

## [0.2.6.2]

### Added

- Bluetooth support across the notch:
  - First-run setup now asks for Bluetooth access, and the permissions guide explains what it is used for. The prompt is part of setup only, so normal launches do not ask again.
  - Devices tab for connected headphones and speakers, with battery levels, hover details, and a shortcut to Bluetooth settings. The tab is optional and can be enabled during setup or in Settings.
  - Bluetooth Live Activity for speaker and headphone connect and disconnect events. Non-audio Bluetooth devices, including cameras, are ignored, and the activity can be turned off in Settings.
- Hidden Developer settings panel. Select About and press Command-7 to unlock permission controls, including Bluetooth request and reset, plus app diagnostics for the current session. Press Command-7 again to relock it.
- First-run setup now defaults to Home and Files, lets users choose which tabs to enable, and opens AI settings when AI is selected. It also walks through Camera, Calendar, Reminders, Bluetooth, Accessibility, and media access.
- First-run permissions guide that explains when Calendar, Media, Bluetooth, Accessibility, and Notification access is requested as features are enabled.
- “Reset Notching it up” in Advanced. The red destructive action restores every setting, removes local AI sign-ins, notes, and saved shelf entries, then restarts the app.

### Changed

- Improved tab switching: the selection capsule glides between tabs with a smooth animation, drag gestures switch tabs and settle cleanly, and tab spacing compacts automatically so every enabled tab fits around the physical notch.
- Bluetooth connection activity now enters with a softer spring, dismisses with a gentler fade and scale, and resizes the notch chin in step with the activity. The animation can be disabled in Settings.
- Bluetooth device rows now show connection state and battery details with clearer hover feedback, while the live activity shows the device name and a clear connected or disconnected state.
- Developer permission tools can reset individual privacy decisions through the helper, reset all permissions at once, and copy a full diagnostics snapshot.
- Local test builds can be packaged as a DMG with `make_test_dmg.sh`. Test DMGs use an ad-hoc signature with hardened runtime disabled so the bundled MediaRemote adapter loads, and they are excluded from git.

### Fixed

- Kept onboarding and Bluetooth prompts first-run only. Completing setup prevents them from appearing on later launches.
- Fixed the test DMG failing to launch because of library validation on the ad-hoc-signed MediaRemote adapter.
- Fixed Bluetooth activity removal leaving a visible pop or clipped chin by fading and scaling it out inside the existing spring animation.

## [0.2.6.1]

### Added

- AI ring color styles: Monochrome (default), Provider, Accent, and Usage. The Usage style switches from green to amber to red as a plan runs low.
- “Show manual plans in the notch” setting. Adding a provider that is not signed in turns it on automatically.

### Changed

- The notch now shows signed-in AI providers by default. Manual plans stay hidden until you enable them in AI settings.
- Monochrome remains the default AI card style. Color is only applied when a different ring style is chosen.
- Standardized notch panel headers, card corners, focus states, and tab hover feedback, and clarified AI settings labels and copy.

### Fixed

- Fixed Notes not accepting keyboard input. The notch panel can become key only while the Notes tab is visible, so typing works without changing how the other tabs behave.
- Fixed the top bar running under the physical notch when all five tabs were enabled. Tab buttons now tighten their spacing as more tabs are shown.
- Hardened AI sync and storage: stale sign-in results are discarded, provider requests time out cleanly, and an unreadable account file is preserved as a backup instead of being overwritten.

## [0.2.6] - 2026-11-02

### Added

- Live AI usage for signed-in accounts. Connect Claude, ChatGPT (Codex), Antigravity, or GitHub Copilot once and the notch reads the same limits your provider shows.
- Automatic AI usage refresh every five minutes, when the app activates, and on demand. Manual plans keep their own reset countdowns.
- New Notes tab: a persistent local scratchpad that stays available between launches and can be shown, hidden, or reordered with the other notch tabs.
- Low-usage alerts and reset countdowns for tracked AI plans.

### Changed

- Redesigned AI usage cards around a simple monochrome ring, a centered percentage, and the provider name. Plan, account, and reset details moved to hover text and the context menu.
- Simplified AI settings by removing redundant display toggles and folding maintenance actions into a menu.
- AI cards and settings now stay monochrome instead of using per-provider accent colors.
- AI sign-ins now use the new local credential store, so sign in once after updating.

### Fixed

- Removed the repeated Keychain approval prompt. Provider tokens are now stored in the app's private Application Support folder with restricted permissions, so rebuilding or updating the ad-hoc signed app no longer asks for Keychain access.
- Fixed the AI Usage settings pane jumping upward when opened. Each settings pane now starts at the top instead of inheriting the previous pane's scroll position.
- Fixed top-bar tab drag reordering. Dragging a tab now inserts it at the drop position instead of swapping it with the target and scrambling the surrounding order.
- Fixed calendar date-range comparisons that could misclassify all-day and multi-day events.

### Security

- AI credentials no longer use the login Keychain. The local account file is excluded from backups and written atomically with owner-only permissions.
