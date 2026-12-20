# Rules for AI agents (tiQ)

Read `CONTEXT.md` first. These rules apply to every task.

## Decide together
1. **Ask before every real decision.** When a choice has more than one reasonable answer (design, UX, a new dependency, architecture, data format, scope, a trade-off), stop and ask. Give the options, the trade-off of each, and your recommendation. Wait for the answer.
2. Never widen the scope on your own. Something extra seems useful? Ask first.
3. If you are not sure whether something is a decision, ask.
4. **Say what you decided alone.** End every report with a section "Decisions I took on my own": each choice you made without asking, and why. If there were none, write "None".

## Git
5. **Never push, merge, open a PR or delete a branch without asking first.** Commit locally, then ask.
6. Push only to `origin` = `git@github-personal:kxushix/tiq.git` (the personal account). Never use the `gh` CLI: it is logged in as a work account.
7. One branch per change, from up-to-date `main`: `feat/<name>` or `fix/<name>`.
8. Never force-push, rebase pushed branches, or rewrite history.
9. Never commit secrets (.env, keys, keystores, google-services files).

## Do not overwrite
10. Read a file before you change it. Edit only what the task needs.
11. Never replace or delete existing work, files or user changes without asking. If a file changed on disk, keep the change.

## First principles
12. Find the real cause before you fix anything. Prove it with a log, a test or a reading of the code. No guess fixes.
13. Choose the simplest design that solves the real problem. No speculative features or abstractions.

## Clean, strict, robust code
14. **DRY:** search for existing code before you write new code. Put repeated logic in one function, widget or class and reuse it.
15. Build small reusable widgets and pure functions. Keep logic out of widgets: UI → Cubit → service.
16. Strict types. No `dynamic`, no `!` without a reason, no silent `catch`. Every error is handled or logged with `Log.e`.
17. Every input can be wrong: empty, null, very long, wrong locale, no permission, offline. Handle each case.
18. **Design tokens only:** every colour, font and text style comes from `lib/brand/tiq_theme.dart` (`TiqColors`, `TiqFonts`, `TiqText`, `TiqTheme`). No `Color(0x…)` and no `TextStyle` with its own size or weight in widgets. Need a new style? Add it there first.
19. Use the central logger (`lib/core/logging/log.dart`) for important steps. Never use `print`.
20. Money is integer paise. Time comes from an injected clock, so tests can control it.

## Done means
21. `fvm flutter analyze` shows no issues, and `fvm flutter test` passes. Use `fvm` for every Flutter and Dart command.
22. **Test on iOS and Android, always both.** Both must build: `fvm flutter build apk --debug` and `fvm flutter build ios --simulator --debug`. Run the changed flow on an Android device/emulator and on an iOS device/simulator. A change to native code (Kotlin or Swift) needs the same fix and the same check on the other platform. If a platform could not be tested, say so in the report.
23. New logic has tests. A bug fix starts with a failing test.
24. **After writing code, run the `app-breaker` agent** (`.claude/agents/app-breaker.md`) on the change. Fix what it finds, and keep its failing cases as tests.
25. Update `CHANGELOG.md` for every branch. Update `CONTEXT.md` when the architecture, status or a decision changes. Keep both short.
26. Report the result honestly: what was tested, what was not, and what still fails.
