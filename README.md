# LOOKI

LOOKI is a native iPhone app for recreating the same shot over time.

It helps people create a private visual journey: take an anchor photo, set a simple guide overlay, return later, align the next capture to the same frame, and export the captures as a local timelapse video.

LOOKI is intentionally not a social app, not an AI app, and not a camera replacement. The product is the Journey.

## What LOOKI Does

- Create a Journey for a recurring subject or scene.
- Capture the first photo as the Anchor.
- Choose a template such as Baby, Fitness, Pet, Couple, Parents, House, Coffee, or Custom.
- Lock an aspect ratio per Journey.
- Add a minimal overlay guide for consistent alignment.
- Return later and continue capturing with the saved guide.
- Move and resize the guide when needed.
- View captures in a timeline.
- Retake, replace, or delete captures.
- Set local reminder days and times.
- Preview timelapse exports before saving.
- Choose export speed per photo.
- Save or share the final video locally.

## Product Principles

- Journey first, camera second.
- Keep the capture flow fast.
- Never punish users for missing a day.
- Keep all media local.
- Avoid social mechanics, feeds, likes, followers, accounts, and communities.
- Avoid AI-generated content or AI analysis.
- Avoid pro camera controls such as ISO, shutter speed, RAW, or long exposure.
- Use the native iPhone camera experience as much as possible.

## Current Scope

LOOKI currently supports:

- SwiftUI app shell and onboarding.
- Camera permission explanation.
- Home and Journey list.
- Create Journey flow.
- Template selection.
- Aspect ratio selection.
- Anchor capture.
- Continue capture.
- Editable overlay guide.
- Local JSON metadata storage.
- Local image file storage.
- Timeline with capture management.
- Journey settings.
- Local reminders.
- Export preview with speed control.
- Save to Photos and Share options.
- Local quote loading during export processing.

## Tech Stack

- SwiftUI for interface and navigation.
- AVFoundation for camera preview and photo capture.
- Photos framework for saving exported video.
- AVAssetWriter for timelapse video generation.
- UserNotifications for local reminders.
- Codable JSON for local Journey metadata.
- Local file storage for captured images and generated exports.

There is no backend, no login, no remote sync, and no upload.

## Project Structure

```text
LOOKI/
  LOOKIApp.swift
  RootView.swift
  Models/
    JourneyModels.swift
    Quote.swift
  Services/
    CameraManager.swift
    ImageFileStore.swift
    JourneyStore.swift
    QuoteService.swift
    ReminderScheduler.swift
    TimelapseExporter.swift
  ViewModels/
    CreateJourneyDraft.swift
  Views/
    Camera/
    Components/
    Create/
    Home/
    Onboarding/
    Settings/
    Timeline/
  Resources/
    looki_quotes_approved_50.json
```

## Data Model

### Journey

A Journey contains:

- `id`
- `name`
- `template`
- `aspectRatio`
- `createdAt`
- `reminderSettings`
- `overlaySettings`
- `captures`

### Capture

A Capture contains:

- `id`
- `date`
- `imageFileName`
- `isAnchor`
- `note`

### Overlay Settings

Overlay settings are normalized relative to the capture frame so they stay consistent across iPhone sizes:

- `type`
- `opacity`
- `position`
- `size`
- `rotation`

## Storage

LOOKI stores all user data locally.

- Journey metadata is saved as `journeys.json` in the app documents directory.
- Capture images are saved as JPEG files in `Documents/JourneyImages`.
- Generated exports are saved in `Documents/Exports`.
- Quotes are loaded from the bundled JSON resource.

## Privacy

LOOKI is local-first by design.

- No user account.
- No backend.
- No analytics pipeline.
- No social graph.
- No AI upload.
- No cloud processing.
- Photos and videos remain on the device unless the user explicitly shares or saves them elsewhere.

## Running the App

1. Open the project in Xcode:

```bash
open "/Users/ys/Documents/New project/LOOKI/LOOKI.xcodeproj"
```

2. Select the `LOOKI` scheme.
3. Choose an iPhone Simulator or a real iPhone.
4. Press Run.

For real camera testing, use a physical iPhone. The Simulator shows a placeholder camera preview because AVFoundation camera capture is only available on device.

## Command Line Build

You can verify the project from Terminal with:

```bash
xcodebuild -project LOOKI.xcodeproj -scheme LOOKI -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

## Current Limitations

- No iCloud sync.
- No backend backup.
- No collaborative Journeys.
- No advanced manual camera controls.
- No AI guide generation.
- No social publishing flow.

These omissions are intentional for the current product direction.

## Roadmap

Potential future work:

- More export formats.
- Better export presets.
- iCloud backup or sync, if privacy expectations are clear.
- Additional guide templates.
- More timeline organization tools.
- App Store polish, including screenshots, privacy labels, and final copy.

## License

No license has been selected yet.
