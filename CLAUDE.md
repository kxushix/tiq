# Rules for AI agents (tiQ)

Read `CONTEXT.md` first. These rules apply to every task.

## Git
1. **Never push, merge, open a PR or delete a branch without asking first.** Commit locally, then ask.
2. Push only to `origin` = `git@github-personal:kxushix/tiq.git` (the personal account). Never use the `gh` CLI: it is logged in as a work account.
3. One branch per change, from up-to-date `main`: `feat/<name>` or `fix/<name>`.
4. Never force-push, rebase pushed branches, or rewrite history.
5. Never commit secrets (.env, keys, keystores, google-services files).

## Do not overwrite
6. Read a file before you change it. Edit only what the task needs.
7. Never replace or delete existing work, files or user changes without asking. If a file changed on disk, keep the change.

## First principles
8. Find the real cause before you fix anything. Prove it with a log, a test or a reading of the code. No guess fixes.
9. Choose the simplest design that solves the real problem. No speculative features or abstractions.

## Clean, strict, robust code
10. **DRY:** search for existing code before you write new code. Put repeated logic in one function, widget or class and reuse it.
11. Build small reusable widgets and pure functions. Keep logic out of widgets: UI → Cubit → service.
12. Strict types. No `dynamic`, no `!` without a reason, no silent `catch`. Every error is handled or logged with `Log.e`.
13. Every input can be wrong: empty, null, very long, wrong locale, no permission, offline. Handle each case.
14. **Design tokens only:** every colour, font and text style comes from `lib/brand/tiq_theme.dart` (`TiqColors`, `TiqFonts`, `TiqText`, `TiqTheme`). No `Color(0x…)` and no `TextStyle` with its own size or weight in widgets. Need a new style? Add it there first.
15. Use the central logger (`lib/core/logging/log.dart`) for important steps. Never use `print`.
16. Money is integer paise. Time comes from an injected clock, so tests can control it.

## Done means
17. `fvm flutter analyze` shows no issues, and `fvm flutter test` passes. Use `fvm` for every Flutter and Dart command.
18. **Test on iOS and Android, always both.** Both must build: `fvm flutter build apk --debug` and `fvm flutter build ios --simulator --debug`. Run the changed flow on an Android device/emulator and on an iOS device/simulator. A change to native code (Kotlin or Swift) needs the same fix and the same check on the other platform. If a platform could not be tested, say so in the report.
19. New logic has tests. A bug fix starts with a failing test.
20. **After writing code, run the `app-breaker` agent** (`.claude/agents/app-breaker.md`) on the change. Fix what it finds, and keep its failing cases as tests.
21. Update `CHANGELOG.md` for every branch. Update `CONTEXT.md` when the architecture, status or a decision changes. Keep both short.
22. Report the result honestly: what was tested, what was not, and what still fails.
