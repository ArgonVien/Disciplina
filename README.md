# Disciplina

> *"Waste no more time arguing what a good man should be. Be one."*  
> - Marcus Aurelius

A habit tracker built on the philosophy of Stoicism. No streaks for show - only deliberate, daily practice.

---

## Features

- **Daily practice tracking** - mark habits done, see your streak in Roman numerals
- **Laurel wreath animation** - a golden wreath appears when you complete a habit
- **Practice timer** - built-in countdown timer with sound & vibration feedback
- **Calendar heatmap** - visualise your consistency across months
- **Progress & achievements** - Golden Habit, Veteran, Perfect Day
- **Daily Stoic reflection** - quotes from Marcus Aurelius, Seneca, and Epictetus
- **Reminders** - daily notifications at a custom time per habit
- **Dark & light theme** - warm parchment palette in both modes
- **Offline-first** - all data stored locally, no account required

---

## Philosophy

Disciplina is rooted in three Stoic principles:

1. **Discipline over motivation** - show up every day regardless of how you feel
2. **Focus on what you control** - track actions, not outcomes
3. **Virtue through practice** - small repeated acts build character

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Framework | Flutter / Dart |
| Storage | SharedPreferences (local JSON) |
| Notifications | flutter_local_notifications |
| Calendar | table_calendar |
| Typography | Google Fonts - Playfair Display & Inter |

---

## Getting Started

### Prerequisites

- Flutter SDK `^3.12`
- Android SDK

### Build

```bash
# Install dependencies
flutter pub get

# Run in debug mode (with connected device)
flutter run

# Build release APK
flutter build apk --release
```

Release APK: `build/app/outputs/flutter-apk/app-release.apk`

---

## Project Structure

```
lib/
└── main.dart        # Full application - single-file architecture
android/             # Android platform configuration
assets/
└── icon/
    └── icon.png     # App icon source (1024x1024)
```

---

## License

MIT License

Copyright (c) 2025 Aristoteles

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

---

<p align="center"><i>Virtus et Disciplina</i></p>
