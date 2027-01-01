# The Lord Nelson guild addon

An in-game addon for **WoW Forever** that brings the guild The Lord Nelson together in one window:
announcements, polls, events with sign-ups and attendance (including repeating raids), a group
finder, a professions directory with crafting requests, loot history with wishlists, the guild bank, a roster with
member profiles and raid attunements, recruitment and an officer log for officers, and a shared
blacklist of players and guilds who ninja loot, grief, harass, camp people in PvP or scam.

Everything syncs between guild members automatically, using the game's hidden addon messages. There's
no website, server or account to set up.

![The guild window, showing an event's line-up](docs/images/events.png)

## Get it

The easy way: install **The Lord Nelson** from
[CurseForge](https://www.curseforge.com/wow/addons/the-lord-nelson) with the CurseForge app, on your WoW
Forever install. The app keeps it up to date.

Or download `TheLordNelson-<version>.zip` from the
[latest release](https://github.com/AngryBrit/TLN-GuildApp/releases/latest) and install it by hand,
as below.

## Install

1. Close the game, or be ready to `/reload`.
2. Extract the zip into your WoW Forever `Interface\AddOns` folder, so you end up with
   `...\Interface\AddOns\TheLordNelson\TheLordNelson.toc`. If you have an older version, delete its
   `TheLordNelson` folder first. Your data is kept: it lives in the game's saved variables, not in
   the addon folder.
3. Start the game, or type `/reload` if you're already logged in.
4. On the character select screen, open **AddOns** and make sure **The Lord Nelson** is ticked. If it
   says it's out of date, tick **Load out of date AddOns**.

**Everyone in the guild should run the same version**, so everyone sees the same features. If
a guildie has a newer version than you, the addon tells you in chat, with a button at the top of its window and a
yellow dot on the minimap button. Fall two versions behind, or stay behind for a week, and a window shows you how
to update, once a day until you do. It can't check the internet itself: WoW addons have no web access, so it learns
about new versions from guildies who've already updated.

## What's in it

Open the window with `/tln`, the minimap button, or the AddOns button by the minimap.

| Tab | What it does | Who can change things |
|-----|--------------|-----------------------|
| Home | Who's online, what's new since you were last on, your next three events with quick replies, open groups, craft requests you can make, and announcements | Officers post announcements |
| Polls | Questions from the officers with up to six answers. Vote, and change your vote until the poll closes | Officers start polls, everyone votes |
| Events | Raids, dungeons, PvP and social nights, one-off or repeating weekly, in server time, with your own time alongside when it's different. Reply Coming, Maybe or Can't come, with your role. Reminders 15 minutes before | Officers and raid leaders create events, set a sign-up cut-off, put people on standby, split sign-ups into raids and groups of five, invite and take attendance |
| Group finder | Post what you're doing and who you need. Guildies can whisper or ask to join | Everyone posts their own |
| Games | Challenge a guildie to noughts and crosses, Connect four or Battleships, with sounds and a guild leaderboard | Everyone |
| Roster | The guild with alts under their mains, profiles, attendance, recent loot, raid attunements and gear | Everyone edits their own profile; officers choose which attunements are checked and keep private notes on members |
| Professions | Who can make what, searchable by recipe. Ask for a craft; a crafter claims it and marks it done | Everyone |
| Loot | Who got what on each raid night, from which boss, instance and event. Your wishlist, and who wants a drop. Everyone's copy records epic drops in raids automatically, so nothing's missed when no officer is there | Officers record loot by hand, edit and remove it; everyone keeps a wishlist |
| Guild bank | What's in the guild vault and the guild's gold, as an officer last saw it, with a search across every tab | Officers' visits to the vault update it; officers choose which tabs members see |
| Recruitment | Applicants, trials, notes and one vote per officer | Officers only (members never see it) |
| Officer log | Who added, changed or removed what, as your copy of the addon saw it | Officers only |
| Blacklist | Players and whole guilds to avoid, with on-screen and chat warnings when they're near, in your group or whisper you, and bounties on the worst of them | Members report and claim bounties, officers confirm and post bounties |
| Settings | Turn each alert on or off, set quiet hours, choose the guild's look or the game's own, and show or hide the minimap button | Everyone |

The roster, attendance, loot history, an event's line-up, poll results and the officer log can be
exported as text for a spreadsheet or Discord.

The full tab-by-tab guide is in [docs/using.md](docs/using.md).

## Commands

| Command | What it does |
|---|---|
| `/tln` | Open or close the guild window |
| `/tln add [name]` | Report a player to the blacklist (uses your target if no name) |
| `/tln add <offence> [note]` | Report your target straight away: ninja, grief, harass, camp, scam, spam or other |
| `/tln check <name>` | Look a player or guild up on the blacklist |
| `/tln list` | List every player and guild currently on the blacklist |
| `/tln bounties` | See the bounties on blacklisted players |
| `/tln events` | List upcoming events and your replies |
| `/tln groups` | List guild groups looking for people |
| `/tln lfg <activity>` | Post a group for an hour (`/tln lfg off` closes it) |
| `/tln games` | Open the Games tab |
| `/tln challenge <name> <ttt\|c4\|bs>` | Challenge a guildie to noughts and crosses, Connect four or Battleships |
| `/tln loot [name]` | Open the loot history, or list what someone has had in the last 90 days |
| `/tln bank [item]` | Open the guild bank, or search it for an item |
| `/tln craft <recipe>` | Find guildies who can make something |
| `/tln polls` | Open the guild's polls |
| `/tln attune` | Show which raids this character is attuned to, and which check passed |
| `/tln attune quests` | List the quests in your quest log with their ids, for setting up a new raid's attunement |
| `/tln export roster\|attendance\|loot` | Copy the roster, attendance or loot history as text |
| `/tln recruit [name]` | Officers: open recruitment, or an applicant's page (or add them if they're new) |
| `/tln raidleaders` | List the raid leaders |
| `/tln sync` | Fetch the latest updates from guild members who are online |
| `/tln officerrank <n>` | Set which guild ranks count as officers (default 1, so ranks 0 and 1) |
| `/tln theme [guild\|blizzard\|ellesmere]` | Change the window's look: the guild's, the game's own (the default) or EllesmereUI's |
| `/tln minimap` | Show or hide the minimap button |
| `/tln welcome` | Show the welcome screen again |

## Try it in a browser

[demo/index.html](demo/index.html) is a copy of the in-game window with made-up guild data and a
control panel that simulates guild life: someone signs up, a boss drops loot, a guildie asks for a
craft, someone applies to the guild or votes in a poll. Open it straight from disk, or run
`.\dev.ps1`. Add `#polls`, `#events`, `#groups`, `#roster`, `#professions`, `#loot`, `#recruitment`,
`#log`, `#blacklist` or `#settings` to the address to start on that tab. Your changes are kept in the
browser until you select **Reset demo data**. The demo's server is on UK time; add `?realm=America/New_York`
(or any time zone) before the `#` to see times for a player whose clock is different.

## Good to know

- **Only for The Lord Nelson.** The addon only runs on characters in the guild. On any other
  character, including your own alts in another guild or no guild, it does nothing: no window, no
  syncing, no alerts. Your saved data is kept for when you're back on a guild character.
- **Names only, no realms.** WoW Forever doesn't tell addons which realm a player is on, so players
  are matched by character name: first name and surname together.
- **Officers are a rank setting.** Guild ranks 0 to `/tln officerrank` count as officers, checked by
  each player's own addon against the guild roster. Everyone should leave it at the same value.
- **Raid leaders are a guild rank.** Everyone at the third rank down (rank number 2, where the Guild
  Master is 0) is a raid leader: they create and run events, and nothing else. Promote or demote
  someone in the game's guild panel and every player's addon follows, so there's no setting to match.
- **Combat and instances.** The game hides some player and chat information from addons in combat and
  inside instances. The addon skips anything it can't read, so a few warnings and loot captures won't
  fire there. Loot is only collected in a raid instance, not in dungeons or the open world.
- **Everyone records drops.** In a raid, every guild member's copy records epic drops into the loot
  history, so it's complete even when no officer is there. Officers wait less, so theirs usually goes
  in first, and they can edit or remove any record. Turn it off with **Record good drops in raids** in
  Settings.
- **Times are server time.** Every date and time in the window is the realm's clock, the same for
  everyone. If your computer's clock is different, event times show yours alongside. Quiet hours follow
  your own clock.
- **Syncing needs someone online.** Changes reach everyone online at the time. When you log in, the
  addon fetches what you missed from whoever's online.
- **Poll votes aren't secret.** Results show counts, not names, but votes travel between addons like
  sign-ups do.
- **Attunements are checked by each member's own addon.** A character shows as attuned once its
  player logs in with the addon; until then it shows as unknown.
- **The officer log is your own copy.** It's never shared, and it only holds what your addon saw:
  several changes made while you were offline show as one.
- **Keep reports and notes factual.** Everyone in the guild can read blacklist reports. Recruitment
  notes are visible to every officer.

More in [docs/troubleshooting.md](docs/troubleshooting.md).

## What's here

| Path | Purpose |
|------|---------|
| `TheLordNelson/` | The addon itself: this folder is what goes in `Interface\AddOns`. |
| `TheLordNelson/Core/` | Start-up, the shared record store and its write rules, the message format, guild sync, slash commands. |
| `TheLordNelson/Modules/` | One file per feature: blacklist, announcements, profiles, events, loot, group finder, professions, recruitment. |
| `TheLordNelson/UI/` | Widgets, the main window, and one file per tab. |
| `TheLordNelson/Media/` | The guild's anchor icon, for the minimap button, and the raids' pictures for events. |
| `demo/index.html` | The browser demo. |
| `tests/` | The test runner and the logic tests, run in a Lua VM with WoW API stubs. |
| `build.ps1` | Packages the addon into `dist\TheLordNelson-<version>.zip`. |
| `dev.ps1` | Developer shortcuts: demo, test, build, install into the game. |
| `release.ps1` | Cuts a release. |
| `tools/make_icon.py` | Copies the anchor icon and the raid pictures from `docs/images/` to the game and the demo. |

## Develop and test

You need [Node.js](https://nodejs.org/) (LTS) for the tests, and PowerShell for the scripts.

```powershell
.\dev.ps1                 # open the browser demo
.\dev.ps1 -Test           # syntax-check every Lua file, check the TOC and version, run the logic tests
.\dev.ps1 -Build          # package dist\TheLordNelson-<version>.zip
.\dev.ps1 -Install -AddOnsPath 'D:\Games\WoW Forever\_retail_\Interface\AddOns'   # copy into the game
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

To use the addon for another guild, set `TLN.GUILD` to its name and `TLN.REALM_CLOCK` to when its
realm's clocks change (`"eu"`, `"us"` or `"none"`), both at the top of
[Core/Init.lua](TheLordNelson/Core/Init.lua). The realm's time zone comes from the game.

## Documentation

- [docs/using.md](docs/using.md): every tab, setting and command in detail.
- [docs/how-it-works.md](docs/how-it-works.md): the record store, write rules, sync protocol and
  how the addon copes with the game hiding data.
- [docs/building.md](docs/building.md): the tests, packaging, CI and cutting a release.
- [docs/troubleshooting.md](docs/troubleshooting.md): the addon not loading, things not syncing,
  missing alerts, and how to fix each.
- [CHANGELOG.md](CHANGELOG.md) · [SECURITY.md](SECURITY.md) · [LICENCE](LICENCE)

## Versioning

The version lives in [VERSION](VERSION). [release.ps1](release.ps1) stamps it into the TOC (which
the game shows in the AddOns list) and the demo, and the tests check they all match. Changes are
recorded in [CHANGELOG.md](CHANGELOG.md). Versions follow [semantic versioning](https://semver.org/):
a change that stops older versions syncing with newer ones is a major bump.
