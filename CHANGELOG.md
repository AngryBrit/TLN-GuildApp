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

## [2.27.0] - 2027-01-01
### Added

- **Raid groups.** Officers and raid leaders can split everyone who signed up for a raid into up to six
  raids of 10, 20 or 40, in groups of five. Press **Raid groups** on the event, then drag people into
  place, or click someone and then a place. It's a draft that only officers and raid leaders see until
  it's published.
- Once raid groups are published, you're told which raid and group you're in, and again if that changes.
  The event's page shows it too, and so does the reminder 15 minutes before the start.
- **Invite this raid** invites only the people in one raid, leaving out anyone who can't come or is on
  standby.
- Each raid lists the buffs it's missing, and suggests a swap when a group could get one from
  another group in the same raid.
- Raid groups can be exported for Discord or a spreadsheet.
- **A clearer notice when you're out of date.** If you're two or more versions behind, or have been behind
  for a week, a window says which version is out and how to update. **Later** puts it off until tomorrow. It waits
  for fights, dungeons, raids and quiet hours to end.
- Whenever a newer version is out, there's also a button at the top of the guild window and a yellow dot on
  the minimap button, until you update.

### Changed

- **Invite everyone coming** asks first when the event is split into more than one raid.
- The addon remembers that there's a newer version, so it can tell you even when nobody who has it is online.
- Settings no longer says that everyone in the guild should use the same officer rank setting.

### Fixed

- The update notice in Settings could name an older version than the newest one, if guildies were on
  different versions.

## [2.26.0] - 2027-01-01
### Added

- **Report a player in a couple of clicks.** Right-click their portrait, party or raid frame, or name in
  chat, choose **Report to blacklist** and pick what they did. The zone, class and guild are filled in
  where the game gives them. **Add details** opens a small window for more than one offence or a note.
- `/tln add ninja took the staff` reports your target straight away. Use ninja, grief, harass, camp, scam,
  spam or other; the note's optional, and it works in a macro.
- **Recent players** on the report form lists people you've grouped, traded or duelled with, or who've
  whispered or invited you, in the last day, so you can report someone who's already gone. The list
  stays on your computer.

### Fixed
- Coming back after time away, you now get everything that changed while you were gone. Saving
  something, or a guildie changing something, just before your addon caught up could make it skip
  weeks of older changes for good.
- Someone who's only just logged in no longer answers your catch-up ahead of a guildie who's up to
  date. If nobody better is on, you get what they have and your addon asks again a minute later.
- Logging in on a second computer no longer puts an old role, spec or availability back on your
  profile for the whole guild. Your level, professions and gear are shared once your addon has caught
  up. Until then, only you see the change.
- **Use target** on a blacklist report now fills in the player's surname as well as their first name.
- Blacklist warnings for your group, your target, nameplates, tooltips and trades now work for players
  listed by first name and surname. Someone who only shares a first name with them isn't flagged.
- Warnings about duel requests also work for players listed by first name and surname, and so does
  declining their group invites when the game gives only a first name.
- Attendance records everyone's full name, in a party or a raid, and so does the loot history.
- A blacklist report that couldn't be saved, such as one made while the guild roster's still loading, now
  says so instead of saying it was saved.
## [2.25.0] - 2026-12-23
### Fixed

- Playing a character in another guild no longer clears, or holds on to, the account's officer
  data and officer log. Only a rank in The Lord Nelson counts now. A character that older versions
  noted as an officer because of a rank in another guild stops counting after a month.

### Security

- Times and numbers in records from other players are checked properly. A time that isn't a real
  number, or that's centuries out, can no longer get round the checks on when votes, loot, bounty
  claims and group posts can be recorded, or cause error messages when it's shown.

## [2.24.0] - 2026-12-22
### Changed

- **Raid leaders are now a guild rank.** Everyone at the third rank down is a raid leader, and
  promoting or demoting someone in the game's guild panel is all it takes. Officers no longer name
  raid leaders one by one, so **Make raid leader** and `/tln raidleader add|remove` are gone;
  `/tln raidleaders` lists everyone at the rank. Officers' addons keep players still on 2.23.0 in
  step with the rank. A new raid leader's first events wait for a player's guild roster to catch up
  with the promotion rather than being turned away. Events from before someone stepped down still
  reach players catching up, as long as their addon or an officer's saw them at the rank. Players who
  update ask again for the events they turned away before, for the first few days.

## [2.23.0] - 2026-12-22
### Added

- **Raid leaders.** Officers can make any member a raid leader with **Make raid leader** on their
  profile, or `/tln raidleader add <name>`. Raid leaders organise raids: they create, change, cancel
  and remove events, repeat them, put people on standby, invite everyone coming and take attendance.
  Nothing else changes for them; loot and the other officer tools stay with officers. Everyone's addon
  learns who the raid leaders are, so there's no setting to match. Players need this version to see a
  raid leader's events, and once they update, any they missed come through.

### Fixed

- Ready for WoW Forever 1.60.2: the addon won't show as out of date when the game moves to
  interface 16002.

## [2.22.0] - 2026-12-20
### Changed

- New players start with the **Blizzard UI** theme, the game's own look. If you already have the addon,
  your theme doesn't change. Switch any time with **Theme** in Settings or `/tln theme`.
- Every member's addon now records epic drops in raids, not just officers', so the loot history fills
  in even when no officer is there or running the addon. Officers' copies still go first, and officers
  can still edit or remove any record and choose their own quality setting. Members can turn it off
  with **Record good drops in raids** in Settings. A member's copy can only record a drop as it
  happens, and a drop is never lost because someone else's record got its id first. If you check each drop in Waiting first, one a member's copy has already
  recorded says **Already recorded**, and recording it updates that record instead of adding a second.
  Players need this version to see records made by members.
- Drops are only recorded in raids. Loot from dungeons, scenarios and the open world is no longer
  collected, even in a group. The setting is now called **Record good drops in raids**.
- Every date and time is shown and entered in server time, the realm's own clock, so everyone talks about
  the same 20:00 wherever they live: events, loot, announcements, polls, the blacklist, the officer log
  and the rest. When your computer's clock is different, event times show your own time alongside:
  "Sat 21 Dec, 20:00 server time (19:00 your time)" on the event's page, in reminders and in chat, and
  under the start time when an officer creates or edits an event. The lists show server time only.
  Quiet hours still follow your own clock.
- Raid nights, repeating events' dates and the dates in record ids follow the realm's clock too, not
  UK time, so the addon works for a guild on a realm in any time zone. Set `TLN.REALM_CLOCK` beside
  `TLN.GUILD` in `Core/Init.lua` to say when the realm's clocks change: European, American or never.
  For a realm on UK time nothing changes. For any other realm, an officer still on an older version can give a
  repeating date or a drop near midnight another id. Repeating dates are matched by their start time and
  drops by the item, player and time, so neither is recorded twice.

## [2.21.0] - 2026-12-18
### Added

- Officer notes. Officers can keep a private note on any member, from the **Officer note** button on their
  profile: how they play, what they're working towards, anything officers should know. Only officers see
  it, changes go in the officer log, and clearing a note takes what it said off every officer's copy.
- You're told when an officer cancels, brings back or moves an event you're coming to (or might), and its
  15-minute reminder moves with it. The day before an event you haven't replied to, you get a reminder to
  reply. Both can be turned off in Settings.
- Reply to your next three events straight from Home: each has **Coming**, **Maybe** and **Can't** buttons,
  with your current reply picked out. Home also says what's new since you were last on: events, loot, polls,
  craft requests and bounties.
- Point at the minimap button (or the AddOns button) to see what's waiting for you: events to reply to,
  polls to vote in, unread announcements, crafts you can make, your move in a game and, for officers,
  applicants, reports, bounty claims and drops to record.
- Say how much you want each wishlist item: best in slot, upgrade or off-spec. **Wanted by** puts best in
  slot first, and while you're in a group it shows only people in your group or raid (untick **Only people
  in my group** to see everyone, and if the game hides anyone's name in an instance, everyone's shown).
  Players on older versions see every item as wanted the same, and saving
  their own list there drops their priorities, so update before setting them.
- The guild window makes the game's usual sounds when you open and close it and when you pick a page from
  the list down its side, as the character window does.

### Changed

- Picking a page from the list down the side of the window takes you straight to its main view, even if you
  were last on an event, a profile, a form or another view on that page.

### Security

- Officer-only records are only sent to officers who ask on the officer channel, and records passed on by
  whisper are only taken from the guildie you're catching up with, for a few minutes. Before, a tampered copy
  of the addon could ask for officer records or pass off made-up changes as an officer's.
- A record dated in the future is refused. One could stop everyone catching up on that kind of record, and
  couldn't be changed afterwards. Any already saved are brought back to the present.

### Fixed

- The text at the bottom of Settings no longer runs off the window for officers, or when there's an update
  to tell you about.
- Updates made during a boss fight, or just before a loading screen, are sent once the game allows it,
  instead of being lost.
- If nobody else with the addon was online when you logged in, you now catch up as soon as someone is.
- A catch-up cut short (a `/reload`, or someone logging off) no longer leaves gaps that never fill: each
  kind of record is sent oldest first, so the next catch-up carries on where it stopped.
- Two officers changing the same thing in the same second could each keep their own version for good. Now
  every copy settles on the same one.
- Something too big to share with the guild is refused when you save it, instead of being saved but never
  reaching anyone.
- An officer playing an alt below officer rank no longer loses the officer log, recruitment and the guild
  bank's officer copy. They're only cleared once no character on the account is an officer.
- Officers in different time zones work out the same raid nights and repeating-event dates, so loot isn't
  recorded twice and weekly raids aren't made twice. Dates go by UK time, so nothing changes for anyone
  in the UK, and dates already made aren't made again.
- An officer who's been away waits for the guild's latest changes before making the next dates of
  repeating events, so a date someone removed doesn't come back.
- Changing only your role or note after sign-ups close no longer marks your reply late. Changing between
  Coming, Maybe and Can't come still does.
- People who've left the guild no longer show in the professions directory or "who can make it", and a
  profession you've dropped is taken off your shared recipes.
- A wishlist you haven't changed in five months is shared again, so it isn't dropped after six.
- Reinstalling, or logging in after a long break, no longer fills the chat with "New announcement", "New
  poll" and bounty lines for old news. Only things that changed since you were last on are mentioned.
- A blacklist report dated in the future is ignored, so it can't push the real reports off the list.
- Something you weren't allowed to change (cancelling an event, a blacklist entry's status) could look
  changed on your screen until you reloaded. It now stays as it was.
- Long text (an announcement, a profile, blacklist reports) no longer jumps back to the top while you're
  reading it.
- The role you pick on an event before replying is kept if someone else replies in the meantime.
- In the guild look, the open tab's count is no longer hidden. In the Blizzard UI look, the two players in
  a game have different colours. Greyed-out text and buttons follow the theme, and buttons you can't
  press look faded.
- Opening another raid night starts at the top of its list.
- Clicking an item on your wishlist asks before taking it off.
- The roster, professions and tab counts redraw faster in a big guild.

## [2.20.0] - 2026-12-17
### Added

- A welcome screen for anyone new to the addon, as soon as they log in. It says what the addon does and asks
  them to set up their profile. **Later** brings it back at the next login, until the profile's set up or they
  tick **Don't show this again**. `/tln welcome` shows it any time.

### Fixed

- Reinstalling the addon could replace your profile with a blank one, losing your role, spec and the rest. It now
  waits for the guild to send your old one back, which needs someone else with the addon online.

## [2.19.0] - 2026-12-17
### Added

- Dual spec on profiles. **Edit my profile** lists your class's three specs to tick, two at most, the first
  being your main one. If you'd typed your spec before, its boxes are ticked for you.
- An event's line-up shows who can switch: a second icon beside anyone with two specs, and lists of who
  **Could tank**, **Could heal** or **Could DPS** if you're short.

### Changed

- An event's line-up is laid out in blocks with the game's own icons: tanks, healers, then the DPS by
  class. Everyone has their spec's icon and their name in their class's colour, numbered in the order they
  first replied; changing your reply or role keeps your number, but if you say you can't come and
  then sign up again, you go to the end. Hover over someone for their class, spec, role and note. Notes, late replies and
  missing attunements are listed underneath.
- A raid's line-up says how many it takes: "19 of 20 coming". Onyxia's Lair is 40, Hyjal Summit 20 and
  the Barrow Deeps 10. Picking one of them when creating an event also fills in how many tanks, healers
  and DPS it needs. Change them if you like: numbers you've typed yourself aren't replaced.
- The spec comes from your profile, and follows the role you sign up as: a Shadow and Holy priest coming as a
  healer shows as Holy. Without one, your class's icon shows instead.
- The line-up stays where you'd scrolled to when someone's reply comes in.
- Long pages, such as a full line-up or someone's loot history, show a scroll bar you can drag.

## [2.18.1] - 2026-12-16
### Changed

- No more "Synced N update(s) from the guild" lines filling the chat at login. Updates are still
  applied as they arrive, quietly; the count only shows after you press **Sync now** or type `/tln sync`.

## [2.18.0] - 2026-12-15
### Added

- Bounties on the blacklist. Officers put a bounty on a confirmed player, with points and, if they like,
  gold they pay by hand. Members who get them claim it, saying where and when, and an officer confirms
  it. Press **Bounties** on the blacklist, or type `/tln bounties`, to see them and the bounty hunters'
  board. A player with a bounty out shows a gold coin on the list, and the bounty shows on their
  tooltip and in blacklist warnings.

## [2.17.0] - 2026-12-15
### Added

- The roster's attunement filter can show who's attuned to a raid ("Attuned: Ony"), as well as who isn't.
- Games have sounds: a click when you move, a chime when it's your move, a splash, thud or boom for
  Battleships shots, a fanfare when you win, and sounds when your challenge is accepted or turned down.
  They're our own. Untick **Play sounds in games** in Settings to turn them off.

### Changed

- The **Game default** theme is now called **Blizzard UI**. Your choice is kept. `/tln theme blizzard`
  picks it, and `/tln theme game` still works.

## [2.16.1] - 2026-12-13
### Fixed

- On a raid night's page in Loot, the raid's picture sits beside the title and date instead of
  running into the date.

## [2.16.0] - 2026-12-13
### Added

- Games: challenge a guildie to noughts and crosses, Connect four or Battleships from the new Games
  tab or with `/tln challenge <name> <ttt|c4|bs>`. Moves are whispered between your two copies of
  the addon, and games carry on after a `/reload`. Both players need this version.
- A guild leaderboard of wins, losses and draws from the last year, for each game or all of them.
  Each result is written by the player who lost, so nobody can give themselves a win.
- A sound setting for being challenged to a game.

### Changed

- The Loot tab groups loot into raid nights: each raid and evening is one row, with the raid's
  picture (for raids that have one), how many items dropped and who got them. Click one to see its loot. Loot after midnight counts as the night
  before. Searching still lists matching items from every night.
- Officers' copies of the addon record good drops in their group straight away, instead of keeping
  them in Waiting to be checked. Two officers in the same raid still make one record for each drop.
  Untick **Straight away** under Loot in Settings to check each drop first, as before.
- Loot no longer records or shows a difficulty, as WoW Forever's dungeons and raids don't have
  difficulty settings. The loot form, the loot export and raid nights leave it out.
- Games and Settings sit together at the foot of the tab list, with Sync now below them.

### Fixed

- Chat no longer fills with "No player named ... is currently playing." when a guildie logs off while
  your addon is still sending them updates. Messages for someone who's gone are dropped, and the
  game's line is hidden when the addon caused it.


## [2.15.0] - 2026-12-13
### Added

- **Raid pictures on events.** Raids to Onyxia's Lair, Hyjal Summit and the Barrow Deeps show the
  raid's picture: a small one beside the name in the Events and Home lists, and a big one on the
  event's page. It's picked from the event's name ("Onyxia's Lair", "Ony", "Hyjal", "Barrow Deeps"),
  and a raid needing the Onyxia attunement gets Onyxia's picture whatever it's called.
- **Pick the raid or dungeon when creating an event.** For a Raid or Dungeon event, the form has a
  picker beside the type with WoW Forever's raids or all 35 of its dungeons, new and classic.
  Choosing one fills in its name as the title (and Onyxia's Lair's attunement). Pick Something else
  to name it yourself.
- **Dungeon levels on events.** A dungeon event's page shows the dungeon's level range and zone.

## [2.14.0] - 2026-12-13
### Changed

- **A new icon.** The minimap button and the AddOns list show the guild's blue "TLN" anchor.
- **Onyxia's Lair counts the finished quest chain.** A character is attuned once they've finished the
  chain's last quest (Drakefire Amulet for the Alliance, Blood of the Black Dragon Champion for the
  Horde), as well as while they carry the amulet. `/tln attune` still says if the amulet is in your
  bank, as the entrance looks in your bags. If your officers have edited Onyxia's Lair's checks, their
  version stays: add quests 6502 and 6602 to it under **Attunements** on the Roster tab.

## [2.13.0] - 2026-12-13
### Added

- **Clear a search in one click.** Every search box (roster, professions, loot, guild bank, officer
  log and blacklist) has a clear button at its right end while there's something typed in it.

### Changed

- New releases are announced in the guild Discord's #addon-updates channel, with what's changed and
  where to get it.

## [2.12.0] - 2026-12-13
### Added

- **Guild bank.** A new Guild bank tab shows what's in the guild vault, laid out like the game's, with
  each tab's items, stack sizes and tooltips, the guild's gold, and a search across every tab
  (`/tln bank <item>` searches it too). It's the vault as an officer last saw it: an officer's addon
  copies each tab they click through at the vault. Officers see every tab they can open, and tick
  **Members can see this tab** to show one to everyone; new tabs stay hidden from members until they do.

- **Guilds on the blacklist.** Use **Report a guild** on the Blacklist tab to list a whole guild, with
  the same reports, severity and officer checks as a player. Anyone in a listed guild is flagged when
  you meet them: in your group, as your target, on their nameplate, in a trade and on their tooltip.
  A guild walking past raises one nearby alert, not one per member. Whispers, invites and duels only
  match players listed by name, as the game doesn't say which guild they come from. A guild's page
  lists any of its members who are also listed on their own, and a player's page says when their guild
  is listed too. `/tln check` looks up guilds as well as players.
- **Gear on profiles.** A member's roster profile shows their average item level, and its **Gear**
  button opens a character sheet laid out like the game's own: every slot labelled, with the item's icon,
  name and item level, shirt and tabard included. Hover over an item to see it, or shift-click to link it in chat.
  Each member's addon shares their own gear a minute after it changes, so it shows what they wore when
  they last played, even while they're offline. Members show gear once they've logged in with this version.
  Item links in other text, such as a profile's recent loot or an announcement, can be hovered and
  shift-clicked too.
- **Sort the roster.** Click any column's heading to sort by it: name, rank, level, role, professions,
  attunements, attendance or last seen. Click it again to reverse the order. Alts stay under their
  main, and the roster remembers your choice. It starts sorted by last seen, with whoever's online
  first.

### Changed

- **Room for surnames in the roster.** The Name column is wider, so a first name and surname fit
  without being cut off. The other columns are a little narrower to make room.
- **Less clutter in the Attuned column.** Members whose attunements aren't known yet show nothing
  there instead of "Unknown". Hovering still says they're not known.
- **Surnames are capitalised.** A name typed in lower case, such as "sneakyloot fenn", now shows as
  "Sneakyloot Fenn", not "Sneakyloot fenn".

### Fixed

- **Attunements added by officers with a surname now reach everyone.** A new attunement's id included
  the officer's name, and a surname's space made every other player refuse it. Nobody else saw it, and
  it never counted as attuned. New ids leave the space out, and attunements already added this way
  are now accepted, so they show up once everyone has updated.

## [2.11.0] - 2026-12-12
### Changed

- **Profession icons in the roster.** The Professions column shows each member's primary professions
  as the game's own icons, leaving out cooking, fishing and first aid. Hover over them for the names
  and skill of every profession, secondary ones included. A member's profile still lists every
  profession. Icons from the game itself show once that member has logged in with this version;
  until then, the usual icon is matched by name.
- **Attunement icons in the roster.** The Attuned column shows an icon for each raid a member is
  attuned to, taken from the game: the achievement's icon, or the item's (the Drakefire Amulet for
  Onyxia's Lair). Hover over it to see every attunement and whether they have it.

### Fixed

- **Crafters listed twice.** Someone with a surname could show up twice in Professions, once under
  their first name and once under their full name ("Collingwud" and "Collingwud Ashford").
  Those first-name copies were left over from before the addon used full names. They're now cleared away once the
  guild roster has loaded, and anything else filed under a first name, such as a crafting request,
  is moved to the full name.

## [2.10.0] - 2026-12-11
### Changed

- **The update notice points to CurseForge.** When a guildie has a newer version, the addon now says
  to update it in the CurseForge app or get it from [CurseForge](https://www.curseforge.com/wow/addons/the-lord-nelson).
- **Pick dates from a calendar.** When you create or edit an event, click the day and a calendar for
  the month opens: pick a day, or change month with the arrows or the mouse wheel. Today is
  highlighted. The start time is two quick lists, hour and minutes, instead of stepping through it a
  quarter of an hour at a time. Recording loot uses the same calendar for its day.

### Fixed

- **Event times across a clock change.** Moving an event's day past the change to or from summer time
  no longer shifts its start by an hour.

Nothing yet.

## [2.9.0] - 2026-12-11
### Added

- **An EllesmereUI theme.** If you use EllesmereUI, Settings > Appearance offers a third theme,
  **EllesmereUI**, and the guild window takes on EllesmereUI's look: its window, buttons, boxes, tick
  boxes and dropdowns, in your own accent colour and font. Change the colour in EllesmereUI and the
  window follows. It only appears when EllesmereUI is running with its skinning turned on for The
  Lord Nelson (it's on unless you've turned it off). Without EllesmereUI nothing changes, and if you
  remove it later the window goes back to the guild's look until you add it again. `/tln theme
  ellesmere` picks it too.

Nothing yet.

## [2.8.0] - 2026-12-11
### Changed

- **Every choice is a dropdown.** Roles, filters, event and group options, poll lengths, severity,
  recruitment status and the export format all open a list to pick from, like Settings already did,
  instead of stepping through one choice per click. Filters just say what they show, such as
  "Upcoming" or "Blacklisted", without "Showing:" in front.

### Added

- **See who's running the addon.** In the roster, a green dot after a name means they're online with the
  addon, and a yellow one means an older version. The footer counts them, and their profile shows the
  version. Players on 2.7.2 or earlier only show if they log in after you, until they update.
- **Recipes by category, with links.** A crafter's recipes are grouped under the same headings as the
  game's profession window, and each heading folds away. Next to each recipe is the item it makes:
  hover over either for the game's tooltip, or shift-click to link it in chat. Lists show their
  headings once the crafter has opened that profession with this version.

### Fixed

- **Characters with surnames.** The guild roster shows a character's surname but the game's own name
  for you doesn't, so the addon couldn't match the two: your profile, role and professions didn't
  appear in the roster, your profile said you weren't in the guild, and officer checks could fail.
  The addon now uses everyone's full name, and finds yours from your place in the guild roster.
- **Search boxes.** The hint text in the roster and blacklist search boxes no longer runs past the
  edge of the box, and a hint that's too long for any box is now cut short inside it.

## [2.7.2] - 2026-12-10
### Changed

- **On CurseForge.** Install and update the addon with the CurseForge app, for WoW Forever.
- **Dropdowns in Settings.** Pick the theme, each alert's sound, the quiet hours and (for officers)
  which loot to collect from a list, instead of clicking through every choice.
- **The guild's anchor.** The minimap button and the AddOns list now show the guild's anchor instead
  of a stock game icon.

### Fixed

- **No more "you've left the guild" when zoning.** Loading into an instance could briefly look like
  leaving the guild, so the addon stopped and said "Welcome back" a moment later. It now waits a few
  seconds and checks again before stopping.

## [2.7.1] - 2026-12-10
### Removed

- **Keystone board.** WoW Forever doesn't have Mythic+, so the Group finder's Keystones view and
  `/tln keys` are gone.

## [2.7.0] - 2026-12-10
### Added

- **Polls.** Officers ask a question with two to six answers; everyone votes and can change their
  vote until the poll closes. Results show counts, not names. A new Polls tab shows how many you
  haven't voted in.
- **Repeating events.** An event can repeat weekly or every two weeks, with the next four weeks of
  dates always in place. Edit one date or that date and every later one; **Stop repeating** ends it.
- **Sign-up cut-off and standby.** Officers can close sign-ups an hour to a day before the start
  (later replies are marked late), and put people on standby, who count as attending but aren't
  invited with everyone else.
- **Raid attunements, checked automatically.** Each member's addon checks its own character for a
  completed quest, an item carried in their bags or an achievement, and shares the result. Onyxia's
  Lair is built in (the Drakefire Amulet, which every raider must carry), and officers can change it
  or add raids in game as WoW Forever releases them. The roster gets an Attuned column and filter; events can say which attunement they
  need, and the line-up marks anyone without it. `/tln attune` and `/tln attune quests` help find the
  right quest ids.
- **Loot wishlist.** Keep a list of up to 40 items you want. Officers see who wants a drop, best
  attendance first, when they record it, and the item comes off your list when you get it.
- **Keystone board.** The Group finder's Keystones view lists everyone's Mythic+ key this week.
  Click your own to post a group for it. Also `/tln keys`.
- **Export as text.** Copy the roster, attendance, loot history, an event's line-up, poll results or
  the officer log, either tab-separated for a spreadsheet or as plain lines for Discord. Also
  `/tln export roster|attendance|loot`.
- **Quiet hours.** No sounds or on-screen alerts between two times, in combat, or in dungeons and
  raids. Chat messages still show.
- **Officer log.** Officers see who added, changed or removed what, with search and export. It's
  kept by each officer's own addon, never shared, and wiped if they lose officer rank.

## [2.6.0] - 2026-12-10
The first public release. Earlier versions were test builds and have been withdrawn.

### Added

- **One guild window with a tab for each feature.** Open it with `/tln`, the minimap button or the
  AddOns button by the minimap. Tab badges show what needs your attention.
- **Only for members of The Lord Nelson.** The addon only runs on characters in the guild. On any
  other character, including alts in another guild or none, there's no window, minimap button,
  syncing or alerts, and `/tln` explains why. If you leave or are removed from the guild while
  playing, it stops straight away. Saved data is shared by every character on the account, so it's
  kept for your guild characters, and an alt in another guild can't see or pass on the guild's
  records.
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
- **Loot history.** Officers record who got what, from which boss, instance, difficulty and event,
  with item tooltips. While an officer is in a group, good drops are collected for them to confirm,
  with the instance and difficulty filled in. A boss gets the credit for 5 minutes after the kill,
  until the next pull or until you leave the instance. Trash you loot yourself is recorded with the
  mob's name. Search matches item, name or place, and each member's recent loot shows on their
  profile.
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
- **Themes.** Settings > Appearance offers **The Lord Nelson**, the guild's dark blue look and the
  default, and **Game default**, which matches the game's own windows: its frame, red buttons, tick
  boxes and gold headings. It changes straight away, without a reload. `/tln theme` switches from
  chat.
- **Minimap button.** Click it to open the guild window, or drag it round the minimap's edge. Turn it
  off in Settings, or with `/tln minimap`.
- **Choice of alert sounds.** Settings > Sounds lets you pick the game sound, or none, separately for
  blacklist warnings, event reminders and finished crafts, and requests to join your group, with a
  Play button to hear each one.
- **Update notice.** If you're on an out-of-date copy, you're told a newer version is out as long as
  anyone online has it, with a link to the releases page. Settings shows it too.
- **Slash commands** for the common jobs: `/tln add`, `check`, `list`, `events`, `groups`, `lfg`,
  `loot`, `craft`, `recruit`, `sync`, `officerrank`, `theme` and `minimap`.
- **A browser demo** (`demo/index.html`) of the whole window with made-up guild data and simulated
  guild activity.
- **Tests and release tooling.** Every Lua file is syntax-checked, the TOC and version are checked,
  and 319 logic checks run in a Lua VM with WoW API stubs. CI, a packaged zip with a checksum, and a
  scripted release.
- **Built for WoW Forever's Midnight client** (interface 16001). Every read of player names, chat
  and loot messages is guarded against the client's secret values, so the addon skips what it can't
  read in combat and instances instead of erroring.
- **Changes sync as they happen, and catch up at login.** One guild member answers each catch-up
  request with only what's newer, and sends are paced to stay within the game's limits.

[Unreleased]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.27.0...HEAD
[2.27.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.26.0...v2.27.0
[2.26.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.25.0...v2.26.0
[2.25.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.24.0...v2.25.0
[2.24.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.23.0...v2.24.0
[2.23.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.22.0...v2.23.0
[2.22.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.21.0...v2.22.0
[2.21.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.20.0...v2.21.0
[2.20.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.19.0...v2.20.0
[2.19.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.18.1...v2.19.0
[2.18.1]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.18.0...v2.18.1
[2.18.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.17.0...v2.18.0
[2.17.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.16.1...v2.17.0
[2.16.1]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.16.0...v2.16.1
[2.16.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.15.0...v2.16.0
[2.15.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.14.0...v2.15.0
[2.14.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.13.0...v2.14.0
[2.13.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.12.0...v2.13.0
[2.12.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.11.0...v2.12.0
[2.11.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.10.0...v2.11.0
[2.10.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.9.0...v2.10.0
[2.9.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.8.0...v2.9.0
[2.8.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.7.2...v2.8.0
[2.7.2]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.7.1...v2.7.2
[2.7.1]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.7.0...v2.7.1
[2.7.0]: https://github.com/AngryBrit/TLN-GuildApp/compare/v2.6.0...v2.7.0
[2.6.0]: https://github.com/AngryBrit/TLN-GuildApp/releases/tag/v2.6.0
