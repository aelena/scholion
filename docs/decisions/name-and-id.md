# Name and application ID

**Question.** What is the app called, and what is its permanent application ID?

**Choice.** The owner decided:
- Installed app and store name: **Scholion Reader**
- Heading on the library screen: **Scholion**
- Application ID on Android and iOS: `io.github.aelena.scholion`

Both names live in `lib/app_name.dart`. The platform project files repeat the installed name and the ID; `test/app_name_test.dart` fails if they drift apart. The ID cannot change once the app is published.

**Date.** 2026-12-27
