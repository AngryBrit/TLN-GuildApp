# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

An **in-game** World of Warcraft addon for the WoW Forever guild The Lord Nelson. Not a website: it
runs inside the game client. It has announcements, events with sign-ups and attendance, a group
finder, loot history, a roster with profiles, a professions directory with crafting requests,
officer-only recruitment, and a shared blacklist with bounties. Every player's copy syncs with the others over
hidden addon messages; there's no server.

WoW Forever runs the **Retail Midnight client, interface 16001**.

Read [README.md](README.md) for the player's view, and [docs/how-it-works.md](docs/how-it-works.md)
for the store, write rules and sync protocol.

## Commands

```powershell
.\dev.ps1                       # open the browser demo (demo\index.html)
.\dev.ps1 -Tab loot             # open the demo on one tab
.\dev.ps1 -Test                 # npm test: Lua syntax, TOC, version check, logic tests in a Lua VM
.\dev.ps1 -Build                # package dist\TheLordNelson-<ver>.zip
.\dev.ps1 -Install -AddOnsPath '<game>\Interface\AddOns'   # copy into the game, then /reload

.\release.ps1 -Version 2.4.0 -DryRun   # rehearse a release; writes and publishes nothing
.\release.ps1 -Version 2.4.0           # cut it for real; GitHub then uploads to CurseForge and posts to Discord
gh workflow run publish.yml -f version=2.4.0   # rerun that from GitHub (retry, or an older version)
.\release.ps1 -Version 2.4.0 -CurseForgeOnly   # upload to CurseForge from this PC instead
.\release.ps1 -Version 2.4.0 -DiscordOnly      # post to Discord from this PC instead
```

Publishing the GitHub release starts `.github/workflows/publish.yml`, which runs `release.ps1
-CurseForgeOnly` and then `-DiscordOnly` on GitHub with the repository secrets `CURSEFORGE_API_TOKEN`
and `DISCORD_WEBHOOK_URL`. The upload also needs `## X-Curse-Project-ID:` in the TOC. The Discord post
goes to the guild's `#addon-updates` channel, never pings anyone and skips prereleases. Run on this
PC, the same switches read the token and URL from the environment or `.env` (git-ignored; see
`.env.example`); the work network blocks both sites. A missing secret or value skips its step with a
warning. Never commit the token or the webhook URL, and never read `.env` out loud.

## Layout

- `TheLordNelson/Core/` - Init (namespace, settings, secret-value guards, names, roster), Serialize
  (codec), Store (collections, write rules, merge, expiry), Sync (messages, catch-up), Slash.
- `TheLordNelson/Modules/` - one file per feature; each registers its collections with
  `Store.Register` and its commands with `TLN.AddCommand`.
- `TheLordNelson/UI/` - Widgets, Window, and `Tabs/*.lua`, each registered with `UI.RegisterTab`. Small windows
  of their own: `Welcome.lua`, `UpdateNotice.lua` (`Modules/Updates.lua` decides when and what it says), and
  `Report.lua` (the right-click menu's "Add details"). `RaidGroups.lua` is the
  Events tab's raid groups page.
- `demo/index.html` - a self-contained JavaScript copy of the window for previewing. It mirrors the
  Lua by hand; it doesn't run it.
- `TheLordNelson/Media/` - `anchor.tga`, the guild's anchor icon (minimap button and TOC icon), and
  `raids/<id>.tga` and `<id>-small.tga`, each raid's picture for its events (`EV.RAIDS` in Events.lua),
  and `sounds/<name>.ogg`, the games' sounds (`TLN.GAME_SOUNDS` in Init.lua).
- `tests/` - `run.cjs` (runner), `stubs.lua` (WoW API fakes), `test_*.lua`.
- `tools/make_icon.py` - copies the icon from `docs/images/anchor-64.png` (64x64, the "TLN"
  anchor on a transparent background) to the game's TGA and the demo's embedded copy. Replace the PNG and run it to change the
  icon. It also makes the raid pictures from `docs/images/raids/<id>.png` (256x256, transparent outside
  the frame). To add a raid, add its picture there and an entry to `EV.RAIDS`, then run it; the tests
  fail if a raid has no picture. The CurseForge logo, `docs/images/curseforge-logo.png`, is separate artwork.
- `tools/make_sounds.py` - makes the games' sounds from sine waves and noise, so they're ours (MIT),
  and the demo's embedded copies (`GAME_SOUNDS`). To change one, edit its recipe and run it; to add one,
  add a recipe and its name to `TLN.GAME_SOUNDS`. The tests fail if a name has no file. Needs
  `pip install numpy soundfile`. Never add sound files from the game or elsewhere.

## Things that will bite you

- **The TOC is the load list.** A Lua file not listed in `TheLordNelson.toc` never loads, silently.
  The tests check every file is listed. Order matters: Core, then Modules, then UI.
- **Secret values (Midnight).** In combat and instances, unit names, chat text and sometimes message
  senders are secret; using them raises errors. Use `TLN.SafeUnitName`, `TLN.Safe` (pcall, up to 4
  returns, nil if the first is secret) and `TLN.IsSecret`. Never compare or concatenate a value that
  might be secret before checking.
- **Never trust received data.** Every collection needs `sanitize` (types, length clamps) and a
  write rule. Read received numbers with `TLN.Num` and times with `TLN.Time`, never `tonumber` alone:
  the game reads "nan" and "inf" as numbers, NaN gets past every comparison, and times far out of range
  make `date()` fail. Permission is checked by the receiver against its own roster. Live records must come
  from their `updatedBy`; whispered catch-up records are relays and are checked against the claimed
  author, and only taken from a catch-up peer (`Sync.IsPeer`). A record dated more than 5 minutes
  ahead is refused. Tests deliver whispered records with `Receive`, which makes the sender a peer;
  `DeliverRaw` doesn't.
- **Guild only.** The addon runs only on characters in `TLN.GUILD`. `TLN.Active()` is the switch.
  `TLN.On` events are skipped automatically while dormant, but anything else (hooks, tooltip or
  chat filters, tickers, delayed timers) must check `TLN.Active()` itself. Never wipe `TLN_DB` when
  dormant: it's shared by every character on the account.
- **Right-click menus** are added to with `Menu.ModifyMenu` (`BL.AddToMenu`), never by changing the game's
  menus, which breaks protected buttons such as Set focus. The menu's names can be secret, or in any form.
- **Officer-only collections** (`channel = "OFFICER"`) are never sent to, kept by or answered for
  non-officers. Keep it that way for anything new and sensitive.
- **The protocol is the public contract.** Prefix `TLN`, message kinds, wire codes and record
  fields. Players update at different times, so renaming or repurposing any of them is a major
  version. Adding a collection or optional field is minor.
- **Raid group drafts** (`<eventId>:draft` in `raidplans`) reach every member's copy, as raid leaders can't use the
  officer channel. Read them with `RP.DraftRecord`, which gives members nothing, and never alert about one.
  The buffs the check looks for are `RP.BUFFS` in `RaidPlans.lua` (and `BUFFS` in the demo).
- **`Store.Delete` works on a copy** so a refused delete doesn't hide the record locally. Keep that.
- **`onChange(id, rec, isNew, previous)`** gets the previous record; notifications compare the two.
- **Names are keys: full name, no realm**: `TLN.Key(name)` lowercases and strips the realm. WoW Forever
  doesn't expose realms reliably. Characters can have surnames, and first plus last name is what's
  unique. The roster gives the full name ("Collingwud Ashford"), so `TLN.Me()` takes my name from my
  roster entry (matched by GUID), or from `UnitName` until the roster loads, and `TLN.Key` turns a
  bare first name into the full name of the one member who has it. Records can't be saved until the
  roster has loaded, so nothing is filed under a first name by mistake. `UnitName(unit)` gives the first
  name and the surname as two values, for every unit: always use `TLN.SafeUnitName`, which joins them.
  Duel requests, and sometimes raid lists, give "First-Surname" with a hyphen: `TLN.Key` and `TLN.Pretty`
  read that as a surname unless it's our realm, so never cut a name at a hyphen yourself. For an event
  that also gives a GUID, `TLN.FullName(name, guid)` finds a missing surname. `test_names.lua` has every form.
- **Everything uses server time** (the realm's clock). Ids built from dates, repeating events' dates,
  raid nights and every time shown or entered use `TLN.ServerDate`/`TLN.ServerTime` (or
  `TLN.FormatDate`/`TLN.FormatDateTime`), never `date()`/`time()`, which follow each player's own
  clock. Event times use `TLN.FormatEventTime`, which adds the player's own time when it's different.
  Quiet hours are the one thing on the player's clock. The game doesn't say when the realm's clocks
  change: `TLN.REALM_CLOCK` beside `TLN.GUILD` does, and a guild on another realm sets both.
- **Codec limits**: tokens are `~`-separated, `MAX_TOKENS` 4000, depth 6. Big lists (recipe IDs) are
  stored as one comma-separated string to stay under the limit.
- **The catch-up request is two messages.** `Q` lists the 17 guild collections it had in 2.20.0
  (`Sync.Q_CODES`, about 238 of the 255 bytes an addon message allows); it's frozen, so never add to
  that list. Guild collections added since go in `U`, sent straight after `Q`, and answerers merge the
  two. `U` has room for about 17 more; `test_store.lua` fails if either no longer fits. Officer
  collections go in `R`.
- **Catch-up asks from `TLN_DB.caught`, not the newest record held.** Only answers to our own catch-up move
  it on. Anything saved automatically at login can come from an old copy of the data, so wait for
  `Sync.CaughtUp()` (or use `Sync.OnCaughtUp`) before sharing it, as `PR.RefreshFromGame` does.
- **The tests have a clock.** Timers run when they're due and move `NOW` on. `Advance(seconds)` runs what
  falls due in that time and `RunTimers()` runs everything waiting, so don't expect `NOW` to be the same
  afterwards. `CatchUp(ns)` gets the login catch-up answered, and `EndSession()` logs out.
- **Tests: call `RunTimers()` before `ClearSent()`.** Otherwise messages queued on a timer arrive
  after the clear and break the next assertion.
- **The UI can't be tested outside the game.** Check it in the demo, then in game. Use the demo's
  `#tab` start and a headless browser screenshot for a quick layout check.
- **Keep the demo in step.** When a module or tab changes, change the matching JavaScript in
  `demo/index.html`. Bump its `localStorage` key (`tln-demo-vN`) when the seed data's shape changes.
- **Version lives in four places**: `VERSION`, the TOC `## Version:`, the fallback in
  `Core/Init.lua`, and the demo's Settings text. `release.ps1` stamps all of them and the tests fail
  if they differ. Don't edit one by hand.

## Conventions

- **Versioning.** [VERSION](VERSION) is the source of truth. Record changes under `[Unreleased]` in
  [CHANGELOG.md](CHANGELOG.md), and let `release.ps1` promote the heading.
- **Wording players see**: plain English, UK spelling, sentence case, contractions, no jargon.
  Prefer "You're not in a group" to error codes.
- **Colours and themes**: the default is the **Blizzard UI** theme: the game's own frame, buttons, tick
  boxes and gold. **The Lord Nelson** theme is the guild's dark blue `#1D252C` and tech blue `#32A0B1`,
  with white text. A theme that can't be used falls back to the default (`TLN.DEFAULTS.theme`). The
  **EllesmereUI** theme is offered only when that addon hands over its skinning API (`EllesmereUI.RegisterSkin`,
  documented in its repo's `SKINNING_API.md`): our widgets pass their frames to it (`W.SkinFrame`) and take
  its accent, panel colour and font. Its licence reserves all rights, so call the API, never copy its art or
  code. A window it skins (`S.Shell`) has its own textures faded, so put lines on `W.Chrome(f)`. Use the
  constants in `UI/Widgets.lua` (`W.DARK`, `W.DARK2`, `W.TECH`, `W.EDGE`, `W.MUTED`, `W.FONT`) and its widgets,
  never fixed colours, so every theme works. They're set in place at load, so keep references to the
  tables rather than copying their values. Switching theme rebuilds the window (`UI.Rebuild`),
  so a tab's `build` must create everything fresh and work when called again. Game colours (item quality,
  class) are fine where the game uses them. No logo in the window.
- **No real player data** in the repo: the demo and tests use made-up names. Give every character a
  first name and surname ("Collingwud Ashford"), as WoW Forever does, so surname bugs show up in
  tests. Only the tests of what happens with a bare first name use one on its own.
- **Permissions model**: officers create events, announcements, loot, recruitment records and bounties;
  raid leaders (the guild rank `TLN.RAID_LEADER_RANK`, `Modules/RaidLeaders.lua`) create and run events only, checked
  with `TLN.IsRaidLeader`, which counts officers too; members sign up, post groups, ask for crafts, report players, claim bounties and edit their own profile.
  Members' addons also record epic drops they see in raids (automatic loot records only; only officers
  edit or remove loot).

## Testing

1. `.\dev.ps1 -Test` (all checks must pass).
2. Open the demo on the affected tabs and check layout and flows. A quick headless check:
   `msedge --headless --screenshot=out.png "file:///.../demo/index.html#professions"`.
3. In game: `/reload`, then try it as a member and as an officer, and from a second character for
   anything that syncs.
