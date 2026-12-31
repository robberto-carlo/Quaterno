# Quaterno

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/mark-night.png">
    <img src="assets/brand/mark.png" width="100" alt="Quaterno logo">
  </picture>
</p>

<p align="center"><strong>Your class notes, organized by subject.</strong></p>

<p align="center">
  <img src="https://img.shields.io/badge/Version-v1.5.18-7855D9?style=for-the-badge" alt="Version 1.5.18">
  <img src="https://img.shields.io/badge/Platform-Android%2010%2B-3DDC84?style=for-the-badge" alt="Android 10 or later">
  <img src="https://img.shields.io/badge/License-MIT-C68C35?style=for-the-badge" alt="MIT License">
</p>
<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.41.9-02569B?style=for-the-badge" alt="Flutter 3.41.9">
  <img src="https://img.shields.io/badge/Dart-3.11.5-0175C2?style=for-the-badge" alt="Dart 3.11.5">
  <img src="https://img.shields.io/badge/Recognition-ML%20Kit-4285F4?style=for-the-badge" alt="Google ML Kit">
</p>

---

## Overview

Quaterno is an **Android app that automatically organizes class-note photos** by subject and schedule. I built it because finding a photo of a whiteboard or notebook among hundreds of everyday pictures was becoming increasingly difficult.

You can keep using your regular camera. Quaterno matches each photo's capture time to your class schedule to identify its subject. **Flutter and Dart** power the interface, calendar, and timetable parsing; native Android integration handles gallery access, and **Google ML Kit** provides on-device recognition. Uncertain photos are sent for review, and the originals are never modified.

**Example:** You take a photo on Monday at 10:48. Your schedule shows Calculus from 10:00 to 11:30. If the image looks like class notes, it automatically appears in Calculus.

<p align="center"><strong>Light Mode</strong></p>
<p align="center">
  <img src="docs/media/home.png" alt="Light mode: home" width="175">
  <img src="docs/media/subjects.png" alt="Light mode: subjects" width="175">
  <img src="docs/media/schedule.png" alt="Light mode: schedule" width="175">
  <img src="docs/media/review.png" alt="Light mode: photo review" width="175">
</p>

<p align="center"><strong>Dark Mode</strong></p>
<p align="center">
  <img src="docs/media/home-dark.png" alt="Dark mode: home" width="175">
  <img src="docs/media/subjects-dark.png" alt="Dark mode: subjects" width="175">
  <img src="docs/media/schedule-dark.png" alt="Dark mode: schedule" width="175">
  <img src="docs/media/review-dark.png" alt="Dark mode: photo review" width="175">
</p>

<p align="center"><sub>Home, subjects, weekly schedule, and photo review, using sample data.</sub></p>

### Contents

[Features](#features) · [How It Works](#how-it-works) · [Privacy](#privacy) · [Installation](#installation) · [Usage](#using-quaterno) · [Troubleshooting](#troubleshooting) · [Testing](#testing-and-build) · [Structure](#repository-structure) · [Demo](#demo)

---

## Features

- **Automatic organization:** Finds photos taken during classes, including a 15-minute window before and after each session, and organizes them by subject.
- **Class schedule:** A weekly calendar with validity dates. Create classes, drag them to another time, or delete multiple classes by subject or day. Each class can include a building, room, course code, and CRN.
- **Timetable import:** Reads Tec de Monterrey timetable PDFs (IRIS or MiTec) and previews classes and scheduling conflicts before saving.
- **Subjects and folders:** Groups notes by subject and date, and subjects by semester. Customize covers with a color, illustration, or photo.
- **Photo review:** Confirm uncertain photos individually or in batches, move them to another subject, or hide unrelated photos. These decisions can be undone.
- **Photo viewer:** Swipe or tap to navigate between photos and zoom up to 5×.
- **Appearance:** Light and dark modes.

---

## How It Works

### Photo classification

```text
Android gallery (MediaStore)
          |
          v
Camera photo taken during a class?  -- no --> skip analysis
          |
          yes
          v
On-device recognition (ML Kit)
          |
          +-- likely class notes --> matching subject
          +-- uncertain ---------> review queue
          `-- unrelated ---------> excluded from Quaterno
```

1. **Check the time first.** Quaterno compares each photo's capture date and time with the timetable before opening the image. Photos outside class hours are not analyzed. Automatic scanning requires a timetable.
2. **Analyze the image.** A small in-memory copy is checked for light or dark surfaces with markings, while ML Kit helps recognize whiteboards, paper, and slides.
3. **Recognize text only when needed.** If the result is still uncertain, Quaterno looks for text without saving the transcription.
4. **Respect manual decisions.** Corrections made by the user always take priority.

Reviewing uncertain photos:

<p align="center">
  <img src="docs/media/review.gif" width="480" alt="Review uncertain photos, accept two together, and reject a dog photo">
</p>

| Situation | Quaterno's behavior |
| --- | --- |
| Photo between consecutive classes | The class actually in session takes priority. The time margin only applies when no class is in session. |
| Two possible subjects at the same time | Sends the photo to the review queue, even if it clearly contains notes. |
| Screenshot | Excludes it from automatic scanning. |
| Photo without a capture timestamp | Does not classify it automatically; it can be added manually. |
| Photo outside class hours | Skips automatic analysis; it can be added manually. |
| Schedule changes | Photos without manual assignments are reorganized according to the updated schedule during synchronization. |

The scan processes photos in batches of four to display results progressively and caches classification results to avoid repeating work. If an image cannot be opened, Quaterno skips it for the current scan, reports the error, and retries it the next time you synchronize.

### Schedule and PDF import

<p align="center">
  <img src="docs/media/import.gif" width="480" alt="Import a timetable PDF and populate the weekly calendar">
</p>

The PDF is processed on the device. Android 15 and later can extract embedded text directly; on older versions or image-based PDFs, text recognition is used. Quaterno does not guess missing days, times, or dates. It creates the subject alone and warns the user when schedule details are incomplete.

When a new class conflicts with an existing class, the user chooses which to keep. A new class replaces an existing one only during its own validity dates, preserving the organization of photos from earlier semesters. Password-free PDFs of up to 20 MB and 30 pages are supported.

---

## Privacy

- **No account or internet connection is required.** The app does not request internet permission.
- **Original photos remain in the gallery.** Quaterno does not move, edit, or delete them.
- **Only necessary data is stored locally:** subjects, schedule, covers, photo references, and user decisions.
- **You control access.** Android 14 and later allow access to selected photos only.
- **No backup is provided.** Clearing app data or uninstalling it removes the schedule and organization, but not the original photos.
- **Repository examples use fictional data.** The screenshots and sample timetable do not contain a real person's schedule.

---

## Requirements

| Component | Required or tested version |
| --- | --- |
| Phone or emulator | Android 10 or later (API 29) |
| Flutter | 3.41.9 |
| Dart | 3.11.5 |
| Android SDK | API 36 |
| Java | Java 17 compilation target; tested with JDK 21 |

Except for the Android minimum, these are the versions used to test the project, not necessarily the minimum supported versions.

## Installation

Quaterno is not yet published in an app store. Connect a phone with USB debugging enabled or start an Android emulator, then run the following commands from the project directory:

```bash
flutter pub get
flutter run
```

Run `flutter doctor` to check for missing development tools.

### Using Quaterno

1. **Grant photo access.** Allow all photos or select specific ones.
2. **Add your schedule.** In the Schedule tab (**Horario**), tap **+** and select **Importar horario del Tec**, or create classes manually. You can try this [sample timetable](docs/examples/sample-timetable.pdf), which uses fictional dates from December 21–27, 2026; adjust the class dates if you want to test automatic organization with newer photos.
3. **Take photos as usual** with your phone's camera.
4. **Return to Quaterno.** The gallery synchronizes when the app opens.
5. **Review uncertain photos** in the review queue (**Por revisar**). Long-press a photo to select multiple items.
6. **Find your notes** in Subjects (**Materias**), or tap a class in the schedule and select **Ver apuntes**.

You can also add photos manually, even when they were taken outside class hours.

### Troubleshooting

| Problem | What to check |
| --- | --- |
| No photos appear | Make sure a timetable exists, its dates include the photo's capture date, and the app can access the photo. |
| A specific photo is missing | Check that it was taken with the camera during a class or within 15 minutes before or after it. Otherwise, add it manually. |
| A photo is in the wrong subject | Move it from the viewer and check the corresponding class time in your timetable. |
| Everything appears unassigned or in the review queue | Check for overlapping classes in the schedule. |
| The PDF is not recognized | Make sure it is an IRIS or MiTec timetable without password protection. Classes can also be created manually. |

---

## Testing and Build

```bash
flutter analyze
flutter test --concurrency=1
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

Tests cover PDF parsing, the calendar, photo review, subjects and folders, themes, thumbnail caching, and the photo viewer.

The native schedule filter has a standalone test that does not require Android. With Kotlin and Java installed, run:

```bash
mkdir -p build
kotlinc android/app/src/main/kotlin/dev/carlo/quaterno/ClassSchedule.kt test/native/ClassScheduleTest.kt -include-runtime -d build/schedule-tests.jar
java -jar build/schedule-tests.jar
```

[GitHub Actions](.github/workflows/ci.yml) runs the analyzer, Flutter unit and widget tests, and the native schedule checks on pushes to `main` and pull requests. The workflow uses Flutter 3.41.9 and resolves the committed dependency lockfile.

- **Last local verification (December 31, 2026):** 76 Flutter tests and 17 native schedule checks passed; static analysis reported no issues. On the Android 15 emulator, a controlled six-photo scan skipped one corrupted image, organized the five valid samples under the matching class, and kept the viewer usable at 200% text size.
- **Version:** `pubspec.yaml` defines **1.5.18+67**. Flutter uses an architecture-specific offset for split APKs (the ARM64 APK has Android version code `2067`). No manual version override is needed.
- The APK uses a debug signing key. Configure a separate signing key before distribution and keep it outside the repository.

**Current limitations:**

- Blurry, dark, distant, or low-contrast photos may be misclassified.
- PDF import depends on document formatting. Real MiTec timetables and additional IRIS variants still need validation.
- Classification accuracy on physical devices still needs to be measured.

---

## Repository Structure

```text
Quaterno/
|-- android/              # Android integration and classifier
|-- lib/
|   |-- app.dart          # Application, language, and theme
|   |-- main.dart         # Entry point
|   |-- models/           # Classes, covers, and illustrations
|   |-- screens/          # Notes, subjects, schedule, review, and home
|   |-- services/         # Android bridge, PDF parsing, and caching
|   |-- theme/            # Colors and theme
|   |-- utils/            # Dates, counts, and haptic feedback
|   `-- widgets/          # Reusable UI components
|-- assets/               # Branding and fonts
|-- docs/
|   |-- examples/         # Sample timetable PDF
|   `-- media/            # Screenshots, GIFs, web trailer, and credits
|-- test/                 # Flutter and native schedule tests
`-- pubspec.yaml          # Dependencies and resources
```

Key files:

| File | Responsibility |
| --- | --- |
| [`PhotoClassifier.kt`](android/app/src/main/kotlin/dev/carlo/quaterno/PhotoClassifier.kt) | Determines whether a photo contains notes, needs review, or should be excluded. |
| [`ClassSchedule.kt`](android/app/src/main/kotlin/dev/carlo/quaterno/ClassSchedule.kt) | Matches a photo's capture time to a class. |
| [`MainActivity.kt`](android/app/src/main/kotlin/dev/carlo/quaterno/MainActivity.kt) | Permissions, gallery access, local storage, and PDF reading. |
| [`tec_schedule_parser.dart`](lib/services/tec_schedule_parser.dart) | Converts timetable text into classes. |
| [`album_screen.dart`](lib/screens/album/album_screen.dart) | Manages state shared by the main screens. |

## Technologies

| Technology | Purpose |
| --- | --- |
| [Flutter](https://flutter.dev/) / [Dart](https://dart.dev/) | Interface, state management, and schedule |
| [Android](https://developer.android.com/) | Native integration |
| [Google ML Kit](https://developers.google.com/ml-kit) | On-device image and text recognition |
| [Android MediaStore](https://developer.android.com/training/data-storage/shared/media) | Gallery access and photo timestamps |
| [Remotion](https://www.remotion.dev/) / [Three.js](https://threejs.org/) | Trailer production and 3D interface animation |
| [FFmpeg](https://ffmpeg.org/) | Video editing and export |

---

## Recent Changes (v1.5.18)

- Schedule-based photo filtering and bulk class deletion.
- Subject folders, batch photo review, and swipe or tap navigation in the viewer.
- Improved thumbnail loading, startup animation, and calendar editing.
- Separation of screens, services, models, and UI components, with additional tests and clearer notices.

## Next Steps

- **Shared availability (planned):** Add friends' timetables with their permission and select the people you want to meet. Quaterno would compare their schedules and show when everyone is free. Change the group at any time or restrict the meeting window, for example from 09:00 to 19:00.

- **iOS support (planned):** Bring Quaterno to iPhone, with native photo-library access, on-device recognition, and the same schedule and photo organization experience.

## Developer

<p align="center"><a href="https://github.com/robberto-carlo">Roberto Carlo Ponce</a></p>

## License

Quaterno's original source code is licensed under the [MIT License](LICENSE). Third-party dependencies and fonts retain their respective licenses. Branding and demonstration media are not covered by the source-code license; see the [media credits](docs/media/CREDITS.txt) for applicable attribution and licenses.

---

## Demo

<p align="center">
  <a href="docs/media/demo.mp4">
    <img src="docs/media/preview.gif" width="640" alt="Quaterno: each photo is organized into the class matching its capture date and time">
  </a>
</p>

<p align="center"><strong><a href="docs/media/demo.mp4">Watch the full trailer (MP4)</a></strong></p>

The 52-second trailer demonstrates timetable import, rescheduling a class, automatic photo organization, and the review of seven uncertain photos. It uses the real interface with fictional data. Camera and pointer movements are editorial animations and do not represent measured app performance.

**Video:** 1920 × 1080, 60 FPS, Full HD. [Credits and licenses](docs/media/CREDITS.txt).
