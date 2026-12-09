# Contributing

This is a guild addon. It's plain Lua, it runs on every guild member's computer, and every copy
trusts the others only as far as its own checks allow. So the bar is "obviously correct, and safe
when a message is wrong or hostile", not "clever".

## Getting set up

You need:

- **Node.js** (LTS), for the tests.
- **PowerShell** (Windows PowerShell 5.1 or PowerShell 7), for the scripts.
- **WoW Forever**, to try a change for real. Ideally a second character in the guild too, to see a
  change sync.

Clone, then:

```powershell
.\dev.ps1            # open the browser demo
.\dev.ps1 -Test      # install the test dependencies the first time, then run the tests
```

## The workflow

1. Make the change in `TheLordNelson/`.
2. **New Lua file?** Add it to `TheLordNelson.toc` in the right place. Core files load first, then
   modules, then the UI. The tests fail if a file isn't listed.
3. **Run the tests**: `.\dev.ps1 -Test`. Add a test for anything you fix or add, in
   `tests/test_<module>.lua`. The stubs let a test act as different guild members and pass messages
   between them.
4. **Mirror it in the demo.** If the change affects what players see, update
   [demo/index.html](demo/index.html) to match, and open it to check layout and behaviour.
5. **Try it in game.** `.\dev.ps1 -Install -AddOnsPath <your AddOns folder>`, then `/reload`. For
   anything that syncs, check it from a second character, and check a member and an officer both see
   what they should.
6. Add a bullet under `[Unreleased]` in [CHANGELOG.md](CHANGELOG.md), under `### Added`,
   `### Changed`, `### Fixed`, `### Removed`, `### Deprecated` or `### Security`.
7. If this is your first change, add yourself to [AUTHORS.md](AUTHORS.md) in the same commit.
8. Commit on a branch and open a pull request. Don't commit straight to `main`. CI must pass.

## Things that will bite you

[CLAUDE.md](CLAUDE.md) lists the traps in detail. The ones people hit most:

- **Secret values.** In combat and instances the game hands addons "secret" names and chat text that
  raise errors when used. Read player names with `TLN.SafeUnitName`, call game functions through
  `TLN.Safe`, and check text with `TLN.IsSecret` before using it.
- **Never trust a received record.** Every collection needs a `sanitize` that checks types and
  clamps lengths, and a write rule. Permission checks run on the receiver, against its own roster.
- **Keep the protocol compatible.** Players update at different times. Renaming a field or wire
  code, or changing what one means, breaks sync with older versions and needs a major version.
- **Names are keyed without the realm**, lowercased, with `TLN.Key`.
- **No real player data** in code, tests, the demo, docs or screenshots. Use made-up names.

## Style

- Lua 5.1, two-space indent, `local` everything, module tables registered with
  `TLN.RegisterModule`.
- Text players see: plain English, UK spelling (colour, organise), sentence case, contractions
  fine, no jargon. Say what happened and what to do next.
- UI colours: the window uses dark blue `#1D252C` and tech blue `#32A0B1` with white text. Use the
  constants in `UI/Widgets.lua` rather than new colours. Game colours, such as item quality, are fine
  where the game uses them.

## Reporting security issues

Report them privately, not in a public issue. See [SECURITY.md](SECURITY.md).

## Releasing

This is a maintainer task, documented in [docs/building.md](docs/building.md),
[release.ps1](release.ps1) and [RELEASE_NOTES_TEMPLATE.md](RELEASE_NOTES_TEMPLATE.md). The short
version: run `.\release.ps1 -Version X.Y.Z -DryRun`, check it, then run it for real.
