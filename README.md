# Planner

A student planner for Android and iOS: tasks, notes with photos, and expenses in one place. Built with Flutter. Everything stays on the device, with optional zip backups.

## Features

- **Home:** today's tasks, spending this month, what's next.
- **Planner:** tasks with due dates, priority and course; filters for upcoming, overdue and done; swipe to complete or delete.
- **Notes:** rich text with photos, pinning, tags and search.
- **Money:** expenses in rupees by category, monthly summary and an insights screen with charts.
- **Settings:** light, dark or system theme; back up and restore everything as one zip; import expenses from JSON.
- Upgrading from the old Expo version of the app imports its tasks, notes, photos, expenses and theme on first launch.

## Run it

Needs Flutter 3.41 (Dart 3.11).

```sh
flutter pub get
flutter run                # debug build, installs as "Planner" with app id com.studentproductivity.app.dev
flutter run --profile      # judge animation smoothness here, not in debug
flutter test               # unit, widget and accessibility tests
flutter analyze
```

Debug and profile builds use the `.dev` application id, so they install beside the store app without touching its data. Release builds use `com.studentproductivity.app`.

## Docs

- [docs/DESIGN.md](docs/DESIGN.md): the visual design, screens and decisions.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): stack, data model, navigation, legacy import, backup and testing.

## License

See [LICENSE](LICENSE).
