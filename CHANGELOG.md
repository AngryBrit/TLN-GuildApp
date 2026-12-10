# Changelog

Every notable change to the addon is recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[semantic versioning](https://semver.org/spec/v2.0.0.html).

The single source of truth for the current version is [VERSION](VERSION).
[release.ps1](release.ps1) stamps it into `TheLordNelson.toc` (which the game shows in the AddOns
list), the fallback in `Core/Init.lua` and the demo, and the tests check all four agree.

**What counts as a breaking change here.** The addon's external contract is its **sync protocol**
(the `TLN` message prefix, the message kinds, the collection wire codes and the record fields) and
its **saved variable** (`TLN_DB`). Guild members run whatever version they last installed, so a
change that stops an older version syncing with a newer one, or that loses players' saved data, is a
major bump. Adding a collection or an optional record field that older versions simply ignore is a
minor one.

Add entries under `[Unreleased]` as you go. **Don't promote that heading by hand.**
[release.ps1](release.ps1) renames it to the new version with today's date, starts a fresh
`[Unreleased]`, and fixes up the compare links at the bottom.

`release.ps1` also builds the release notes from the section it promotes:

- `### Added`, `### Changed`, `### Deprecated` and `### Removed` become the highlights.
- `### Fixed` and `### Security` become the fixes.
- `### Breaking changes` is used verbatim if present.

Bullets under any other heading aren't picked up, so anything you want published belongs under one of those.

## [Unreleased]

Nothing yet.

## [2.6.0] - 2026-12-10
### Changed

- **Only for members of The Lord Nelson.** The addon now only runs on characters in the guild. On any other character, including alts in another guild or none, there's no window, minimap button, syncing or alerts, and `/tln` explains why. If you leave or are removed from the guild while playing, it stops straight away. Saved data is kept for your guild characters.

### Security

- **Alts in other guilds could share this guild's data.** Saved data belongs to the whole account. An alt in another guild that also ran the addon could answer that guild's sync requests with The Lord Nelson's records, and could see them in its own window. It now stays dormant outside the guild.

## [2.5.0] - 2026-12-10
### Added

- **Themes.** Settings > Appearance offers **The Lord Nelson**, the guild's dark blue look and the default, and **Game default**, which matches the game's own windows: its frame, red buttons, tick boxes and gold headings. It changes straight away, without a reload. `/tln theme` switches from chat.
- **Choice of alert sounds.** Settings > Sounds lets you pick the game sound, or none, separately for blacklist warnings, event reminders and finished crafts, and requests to join your group, with a Play button to hear each one. The defaults are the sounds the addon already used.
- **Minimap button.** Click it to open the guild window, or drag it round the minimap's edge. Turn it off in Settings, or with `/tln minimap`.

## [2.4.0] - 2026-12-09
### Added

- **Where loot came from.**
  - Collected drops now record the instance and its difficulty, for example "Molten Core" and "Heroic". When a boss dropped the item, the boss is recorded alongside them.
  - When you loot a trash mob yourself, its name is recorded.
  - The Loot tab shows the boss and instance together, the record form has Instance and Difficulty boxes, and search also matches the instance.
  - These are optional record fields, so older versions still sync. If someone on an older version edits a record, they're dropped.

### Changed

- **Update notice.** Logging in on an older version now always gets you told about a newer one, as long as anyone online has it. Before, you were only told when someone newer logged in after you. The notice links to the releases page, and Settings shows it too.
- **Boss credit for collected loot.** It now lasts 5 minutes after the kill instead of 15. Starting the next pull or leaving the instance clears it, so trash is no longer credited to the last boss. Trash that someone else loots is recorded with just the instance, because the game doesn't say which mob it came from.

## [2.3.0] - 2026-12-09

The first public release. Earlier versions were development builds and were never published.

### Added

- **One guild window with a tab for each feature.** Open it with `/tln` or the AddOns button by the
  minimap. Tab badges show what needs your attention.
- **Announcements.** Officers post, pin and edit them. New ones are marked on Home, and unread ones
  are mentioned at login.
- **Events, sign-ups and attendance.** Officers create raids, dungeons, PvP and social events with
  role targets. Members reply Coming, Maybe or Can't come with their role, and get a reminder 15
  minutes before the start. Officers can invite everyone coming and take attendance, with a prompt 15
  minutes in. Attendance shows on the Roster over 60 days, with alts counted towards their main.
- **Roster and profiles.** The whole guild with alts grouped under mains. Everyone edits their own
  profile: main, role, spec, when they're on and a short note. Class, level and professions fill in
  from the game.
- **Group finder.** Post what you're doing and who you need, for 30 minutes to 2 hours. Guildies can
  whisper you or ask to join, which pops up an invite for you.
- **Loot history.** Officers record who got what, from which boss and event, with item tooltips.
  While an officer is in a group, good drops are collected for them to confirm. Each member's recent
  loot shows on their profile.
- **Professions directory.** Recipes are shared when members open their profession windows. Search
  for a recipe to see who can make it.
- **Crafting requests.** Ask for an item, how many, and whether you'll bring the materials.
  Guildies who know the recipe are told. A crafter claims it, then marks it done or gives it back,
  and the asker is told at each step.
- **Recruitment for officers.** Applicants with class, spec, source and notes, trials with a day
  count, and one yes or no vote per officer. Members never receive any of it.
- **Shared blacklist.** Members report players who ninja loot, grief, harass, camp or scam; officers
  confirm them and set a severity. Warnings when a listed player is nearby, targeted, in your group,
  whispers, invites, trades or duels you, plus tooltip lines and chat tags.
- **Slash commands** for the common jobs: `/tln add`, `check`, `list`, `events`, `groups`, `lfg`,
  `loot`, `craft`, `recruit`, `sync` and `officerrank`.
- **A browser demo** (`demo/index.html`) of the whole window with made-up guild data and simulated
  guild activity.
- **Tests and release tooling.** Every Lua file is syntax-checked, the TOC and version are checked,
  and 245 logic checks run in a Lua VM with WoW API stubs. CI, a packaged zip with a checksum, and a
  scripted release.
- **Built for WoW Forever's Midnight client** (interface 16001). Every read of player names, chat
  and loot messages is guarded against the client's secret values, so the addon skips what it can't
  read in combat and instances instead of erroring.
- **Changes sync as they happen, and catch up at login.** One guild member answers each catch-up
  request with only what's newer, and sends are paced to stay within the game's limits.

[Unreleased]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.6.0...HEAD
[2.6.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.5.0...v2.6.0
[2.5.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.4.0...v2.5.0
[2.4.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.3.0...v2.4.0
[2.3.0]: https://github.com/AngryBrit/TLN-GuildApp/releases/tag/v2.3.0
