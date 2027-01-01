# How it works

The addon is plain Lua in the `TheLordNelson` folder, loaded by the game in the order the TOC lists.
There's no server. Each player's addon keeps its own copy of the guild's records and swaps changes
with the other copies using the game's hidden addon messages.

## The layout

```
TheLordNelson/
  TheLordNelson.toc     load order, version, saved variable (TLN_DB)
  Core/
    Init.lua            namespace, settings defaults, secret-value guards, names, guild roster, events
    Serialize.lua       turns tables into text that's safe to send, and back
    Store.lua           collections of records, write rules, merging, expiry, one old-data migration
    Sync.lua            sending and receiving addon messages, login catch-up, version check
    Slash.lua           /tln and the sub-commands modules register
  Modules/              one file per feature; each registers its collections and commands
  UI/
    Widgets.lua         buttons, inputs, paged lists, steppers, tooltips, the colour palette
    Window.lua          the 820 x 560 window and its tab rail
    Tabs/*.lua          one file per tab, registered with UI.RegisterTab
```

Modules never talk to each other's data directly. They go through the store, and the store handles
saving, permissions and sync.

## What's saved

Everything lives in one saved variable, `TLN_DB`, in the game's `WTF` folder:

| Field | What it holds |
|-------|---------------|
| `data[collection][id]` | The shared records, one table per collection. |
| `settings` | This player's settings, filled from `TLN.DEFAULTS` for anything missing. |
| `sync` | When this player last finished a catch-up, per scope (guild and officer). |
| `caught` | How far each collection has really been caught up, by wire code. The next catch-up asks from there. |
| `profileUnshared` | Characters whose profile has changes from the game that aren't shared yet, as nobody has answered a catch-up. |
| `pendingLoot` | Drops waiting for an officer to record, when they record by hand. Never shared. |
| `autoLoot` | Drops this officer recorded automatically in the last day, so a repeated message isn't recorded twice. Never shared. |
| `games[character]` | That character's games in progress, and finished ones for a day. Shared only with the opponent, a move at a time. |
| `recentPlayers` | Up to 40 players met in the last day (grouped, traded, duelled, whispered or invited), for the report form. Never shared. |
| `seen`, `reminded`, `pos` | Read announcements, reminders already shown, and the window position. |
| `officerChars` | The characters on this account seen as officers, with when the roster last showed them as one, so an alt doesn't wipe officer data. |
| `lastSeen`, `lastSince` | When the addon was last running on a guild character, for "since you were last on". |
| `welcomed` | Set once this player has set up a profile, or asked not to see the welcome screen again. |
| `audit`, `auditSince`, `auditSeq` | The officer log. Never shared, only kept while the character is an officer. |

An early, unpublished development build kept the blacklist in `TLN_DB.entries`. If that table
exists, `Store.Init` moves it into `data.blacklist` and removes it, so test data from that build
isn't lost.

## Guild only

The addon only runs on characters in The Lord Nelson. `TLN.GuildStatus()` in `Core/Init.lua`
compares the player's guild name with `TLN.GUILD`, ignoring case and spaces at either end. It
returns `member`, `outsider`, or `unknown` while the game is still loading the guild after login.

- **Starting up.** The first time the character is a member this session (checked on `PLAYER_LOGIN`,
  `PLAYER_GUILD_UPDATE` and `GUILD_ROSTER_UPDATE`), the addon starts syncing, runs each module's
  login work, prints "Loaded" and shows the minimap button.
- **Staying dormant.** Until then, the event dispatcher skips every handler except loading and the
  guild checks. The send queue refuses messages, incoming messages are ignored, and alerts, tooltip
  tags and chat tags are off. `/tln` and the AddOns menu explain why. Nothing is printed at login,
  so alts in other guilds aren't nagged.
- **Leaving.** If the character leaves or is removed from the guild while playing, the addon stops:
  the window and minimap button hide, and queued messages are dropped. If they rejoin, it starts
  again and catches up.
- **Saved data is never wiped.** `TLN_DB` belongs to the whole account, so an alt outside the guild
  mustn't destroy the main's data.

This check runs in the player's own copy, so someone could remove it by editing the Lua. That
doesn't reach the guild's data, though. Records only travel on the guild's own addon channel, and
catch-up requests are only answered when they arrive there. Receivers check every sender against
their own roster. Recruitment only goes to officers.

## Records and collections

Every record carries `id`, `updated` (server time), `updatedBy`, `createdBy` and, once deleted,
`deleted = true`. Deleted records stay as tombstones so the deletion syncs, and are cleared when the
collection's expiry says so.

Each module registers its collections with `Store.Register`:

| Collection | Wire code | Channel | Who can write | Kept for |
|------------|-----------|---------|---------------|----------|
| `blacklist` | `bl` | Guild | Members report; officers confirm, clear, remove and set severity (custom merge) | Until removed |
| `announcements` | `an` | Guild | Officers | 180 days unless pinned |
| `profiles` | `pr` | Guild | The owner (or an officer) | Until removed |
| `events` | `ev` | Guild | Officers and raid leaders | 120 days after the event |
| `series` | `es` | Guild | Officers and raid leaders (repeating events) | 120 days after it stops |
| `signups` | `su` | Guild | The owner, one per event (`eventId:member`) | With the event |
| `raidplans` | `rp` | Guild | Officers and raid leaders (an event's raid groups: `eventId` published, `eventId:draft` the draft) | With the event |
| `polls` | `po` | Guild | Officers | 30 days after it closes |
| `pollvotes` | `pv` | Guild | See below (`pollId:member`) | 30 days after the poll closes |
| `loot` | `lo` | Guild | Officers; members add drops they see in raids | 365 days |
| `wishlist` | `wl` | Guild | The owner, one list each; each item `{ i, n, l, p }`, where the optional `p` is `b` best in slot, `u` upgrade or `o` off-spec (older versions drop it) | 180 days after it last changed |
| `groups` | `gf` | Guild | The owner, one post each | Until it expires (2 hours at most) |
| `attunements` | `at` | Guild | Officers | Until removed |
| `bank` | `gb` | Guild | Officers (the tabs shown to members, by number, and `gold`) | Until removed |
| `recipes` | `rc` | Guild | The owner, one record per profession (`owner:profession`) | Until replaced by a new scan |
| `requests` | `cr` | Guild | See below | 14 days once done, otherwise 45 |
| `recruits` | `rr` | Officer | Officers | 365 days once accepted or declined |
| `votes` | `rv` | Officer | Each officer, only their own vote (`recruit:officer`) | 365 days |
| `gameresults` | `gm` | Guild | The player who lost (for a draw, the one whose name sorts first) | 365 days |
| `bounties` | `bt` | Guild | See below: officers write bounties, each hunter their own claim | Open ones a week after they end; collected ones 365 days |
| `bankall` | `ga` | Officer | Officers (every guild bank tab an officer has seen, by number) | Until removed |
| `onotes` | `on` | Officer | Officers (one note per member, `id` = the member's key) | Until removed |
| `raidleaders` | `rl` | Guild | Officers: officers' copies keep it in step with the raid leader rank (one record per raid leader, `id` = the member's key, with `seen`; a tombstone, with `till`, when they stop) | Until removed |

The write rules are `"officer"`, `"owner"`, `"member"`, or a function `(rec, author, existing, relay)` for
anything finer (`relay` is true for a record whispered in a catch-up rather than sent live). A
function may also return `"later"`: the record is refused for now but held (`Store.Hold`, for 10
minutes, at most 20 from one author and 100 in all, the oldest going first) and tried again at each
roster update, though not while the roster's empty (a loading screen can empty it for a moment). A
fresh roster is asked for, and asked again every 30 seconds while anything's still held, in case a
request goes unanswered. Every roster request goes through `TLN.RequestRoster` (at most every 30
seconds) or `TLN.AskRosterNow`, so the game's own limit on them doesn't swallow ours. It's for an author our roster may
not have caught up with yet, such as a member just promoted.


- **Owner** records can't change owner, and only the owner or an officer can change them.
- **Crafting requests**: the asker creates and edits their own request. Anyone else may only claim
  it, give it back, or mark it done; the item, quantity and note must stay as they were. Officers can
  do anything.
- **Raid leaders** (events and repeating events): an officer, or a guild member at rank
  `TLN.RAID_LEADER_RANK` (2, the third rank down) or above in the receiver's own roster. The rank is a
  constant for the guild, not a setting, so every copy agrees. A `raidleaders` record never lets
  anyone in on its own. A record relayed in a catch-up is also taken if it was written no more than
  an hour after the author was last known to have the rank (`RaidLeaders.LastSeen`): the latest of
  when this copy's roster last showed them at it (`TLN_DB.raidLeaderSeen`, kept 150 days), a live
  record's `seen` and a tombstone's `till`. Those two are when an officer's copy saw them at the rank.
  A record without them proves nothing: one a 2.23.0 officer made by hand, or one passed on by a
  2.23.0 copy, which drops fields it doesn't know. So what they did as a raid leader still reaches
  players catching up after they've stepped down, as long as this copy or an officer's saw them at
  the rank. Anything else from a guild member is held (`"later"`), in case our roster hasn't shown
  their promotion yet.
- **The `raidleaders` mirror.** In 2.23.0 officers named raid leaders by hand in this collection, and
  that version still goes by it. So each officer's copy, 30 seconds after a roster update
  (`RaidLeaders.Mirror`), adds a record for every member at the rank who isn't an officer there
  (refreshing its `seen` daily), and tombstones every live record of anyone without the rank. That includes anyone a 2.23.0 officer
  names by hand. 2.23.0 copies then follow the rank too. Two rules stop officers' copies undoing each
  other. The first is that it goes by the rank alone, never anyone's `/tln officerrank`: whether an
  officer has a record doesn't matter. The second is that a record another officer changed after this
  copy's last fresh roster is left alone, and a fresh roster is asked for. A roster update that says
  the game's copy is out of date (`GUILD_ROSTER_UPDATE` with `canRequestRosterUpdate`) asks for a
  fresh one, and only counts as fresh if it comes within 10 seconds of a request of ours. Sightings
  are noted on every update. The officer log records only additions and removals here, not the daily
  refresh. A tombstone's `till` is the latest time anyone knew them at the
  rank (`LastSeen`: this copy's sightings and the replaced record's `seen`), or 0 if never.
- **Votes**: only an officer, and only for themselves.
- **Poll votes**: only for yourself, for an answer the poll has, and no later than 5 minutes after
  the poll closes (a vote made just before closing may arrive a little late).

Each collection also has a `sanitize` function that checks types and clamps lengths on every
incoming record, and returns nil to reject it.

## Saving a change

`Store.Put` stamps the meta fields, checks the write rule against this player, saves the record, and
hands it to `Sync.Broadcast`. The UI refreshes through `TLN.Changed`, which is debounced so a burst
of updates redraws once.

`Store.Delete` works on a copy, so a refused delete never hides the record locally.

## Merging an incoming change

`Store.Apply`:

1. Drops officer-only collections outright if this player isn't an officer.
2. Normalises the meta fields and runs the collection's `sanitize`.
3. Drops it if it's already expired.
4. Keeps it only if it's **newer** than what's stored (last writer wins, by `updated`).
5. Checks the write rule **against this player's own guild roster**. A record claiming to be from an
   officer is refused if this player's roster says that person isn't one.
6. Saves it and calls the collection's `onChange` with the previous version, which is how
   notifications such as "Collingwud Ashford is making your Flask of the Titans" work.

The blacklist uses its own `apply` so reports from different people are merged rather than
overwritten. A blacklisted guild is a record with `kind = "guild"`, filed under `g:` and the guild's
name in lower case. No character name can contain a colon, so the two kinds can't collide, and a
record is refused if its kind doesn't match its key. Versions before guilds were added refuse guild
records for the same reason, since the key isn't the name's.

Every change that's stored, from `Store.Put` or `Store.Apply` (including the blacklist's merge), is
passed to the functions registered with `Store.OnRecorded(fn(col, id, rec, previous))`. The officer
log is the only one: [Audit.lua](../TheLordNelson/Modules/Audit.lua) records it while the player is
an officer.

## Sync

All messages use the addon prefix `TLN`. Records are serialised by
[Serialize.lua](../TheLordNelson/Core/Serialize.lua): tokens separated by `~`, with pipes, `%`,
control characters and every non-ASCII byte `%XX`-escaped. That keeps chat escape codes out of
messages and lets a record be cut into chunks anywhere.

| Message | Sent on | Meaning |
|---------|---------|---------|
| `V<version>` | Guild, at login, and in reply to an older one | "This is the version I'm running." Older versions show an update notice, with the download link (see [Updates](#updates)). A client that hears an older version waits 1 to 7 seconds, then replies with its own. It skips the reply if someone on the same or a newer version replies first, and it replies at most once a minute. |
| `H<version>` | Whisper, in reply to `V` | "I'm running it too." Whoever's online whispers this back to someone who's just said `V`, after 2 to 12 seconds and at most once every five minutes each. It's how the roster knows who's online with the addon. It counts towards the update notice. |
| `Q<code>:<time>,...` | Guild | "Send me anything newer than these times", one time per collection: the 17 in `Sync.Q_CODES`. |
| `U<code>:<time>,...` | Guild | The same for guild collections added after `Q` was frozen, sent straight after `Q`. |
| `R<code>:<time>,...` | Officer | The same for officer-only collections. |
| `S<name>` / `T<name>` | Guild / Officer | "I'm answering this person", so everyone else stands down. |
| `D<id>:<i>:<n>:<chunk>` | Any | Chunk `i` of `n` of one record (220 characters each, 60 chunks at most). |
| `J<role>` | Whisper | Group finder: "please invite me to your group". |
| `G<sub><game id>[:fields]` | Whisper | Games, between the two players. See below. |

Modules can add their own one-letter kinds with `Sync.Handle`, and send them with `Sync.Whisper`.

**The request is split in two.** The game limits an addon message to 255 bytes, and each collection's
code and 10-digit time take about 14. `Q` lists the 17 guild collections it had in 2.20.0
(`Sync.Q_CODES`), about 238 bytes, and is frozen. Any guild collection added since goes in `U`, sent
on the guild channel straight after `Q`. An answerer that has a `Q` or `U` pending for someone merges
the other into it, whichever arrives first, and answers once. A `U` whose `Q` went missing is answered
only for the collections it lists. Older versions ignore `U`, and don't know those collections anyway;
for an older requester's `Q`, the collections it doesn't list count as never seen, as before.
`test_store.lua` checks both fit with every collection at its longest.

**Raid leaders go first.** An answer sends each collection oldest first, and the collections in a
fixed order: those marked `first` (`raidleaders`), then the rest by name. A raid leader's events can't
arrive before the record that lets them in, and be refused.

**Asking again after an update.** Versions before 2.24.0 don't know the raid leader rank, so they
refuse some raid leaders' events. A refused record isn't kept, and catch-up only goes back a day
before the newest record held, so it might never be asked for again. The first time 2.24.0 or later
loads (flag `TLN_DB.raidLeaderRankRewound`), it calls `Sync.Rewind`, which keeps `TLN_DB.rewind`: each
catch-up asks for events and repeating events from 21 December 2026 (`RaidLeaders.RELEASED`) instead
of from the newest one held. It stops at the first answer from someone on 2.24.0 or later at least 3
days on (`Sync.REWIND_HOLD`). An older answerer hasn't got the events either. A newer one in the first
few days may still be asking again itself, because everyone updates around the same time.

A possible later improvement: a per-collection count and checksum after `S`, so an answerer sends only
the collections that differ instead of a day's overlap of everything.

**Games** are whispered between the two players with the `G` kind. Each message is `G`, a sub-kind,
the game's id, and any fields after colons:

| Sub-kind | Fields | Meaning |
|----------|--------|---------|
| `i` | game: `ttt`, `c4` or `bs` | Invite |
| `a` | | Accept |
| `d` | | Decline, take back a challenge, or close a quiet game. Also the answer to `p` for a game this player doesn't have |
| `m` | move number, move | A move: a cell 1-9, a column 1-7, or a Battleships shot at a cell 1-100 |
| `y` | | Battleships: "my ships are placed" |
| `r` | move number, answer | Battleships: the answer to a shot, `h` hit, `m` miss or `s` and the ship's length for sunk |
| `v` | board | Battleships: my board as 100 characters (`.` or the ship's number), sent when the game ends |
| `q` | | Resign |
| `p` | moves I have, my first unanswered shot | "Send me anything I've missed." Sent after a `/reload`, on opening a game, and when a move arrives out of order |

A receiver takes a message only from its opponent in that game, and a move only if it's the next one,
it's that player's turn and it's legal. Every message can be sent twice safely, so `p` repairs a lost
whisper. Games are saved in `TLN_DB.games`, per character, and finished ones are cleared after a day.

**Bounties** keep two kinds of record in the `bounties` collection, so the catch-up request has room:
a `bounty` (target, gold, points, note, `at`, `ends`, status `open` or `done`, and once collected
`hunter`, `doneAt`, `confirmedBy` and `paid`) and a `claim` (`bounty` id, `hunter`, note, `at`,
status `pending`, `confirmed` or `rejected`). The write rule is a function: officers write anything,
and a member only a claim in their own name while it's pending. So a hunter never edits an officer's
bounty, and nobody confirms their own claim. Confirming sets the bounty to `done` and settles every
pending claim on it. Clearing or removing a player calls off their open bounties
([Blacklist.lua](../TheLordNelson/Modules/Blacklist.lua)). The addon can't see kills, so confirming is
the officer's judgement.

Results go in the `gameresults` collection, written by the loser, so the `"owner"` write rule and
`sanitize` (the owner must be the loser, or for a draw the player whose key sorts first) stop anyone
recording a win for themselves. In Battleships each player's copy answers the shots at its own fleet.
When the game ends both copies send `v`, and the loser writes the result only once the winner's board
matches every answer it gave.

**Live changes** go to the guild channel (or the officer channel for officer-only collections). A
record arriving there must come from the same player as its `updatedBy`, on the collection's own
channel.

**Times from the future are refused.** Server time is shared, so a record whose `updated` is more than
5 minutes (`Store.FUTURE_SLACK`) ahead of the server clock was made up. It's refused, `Store.Watermark`
never reports a time past that, and `Store.Init` brings any such time already saved back to now.
Otherwise one record could win every merge and stop catch-up for its collection.

**Same-second changes** are settled the same way on every copy (`Store.Wins`): newer wins; on a tie the
author whose key sorts first; then the record whose canonical text (keys sorted) sorts first. A
collection can give its own rule (`wins` in `Store.Register`): loot does (see "Loot capture").

**Catching up at login.** About 15 seconds after login, the addon sends `Q` (and `R`, for officers)
with the time each collection has been caught up to. Everyone who can answer waits a random
1 to 7 seconds. The first to answer announces it with `S`/`T`, so the rest stand down, then whispers
every record newer than the requester's times, minus a day's overlap to cover clock differences and
missed messages. On seeing someone answer, the requester whispers back anything it changed since its
own last catch-up, so changes made while nobody else was online still spread. Whispered records are
relays, so the receiver checks the write rule against the claimed author instead of the sender.

Because of that, whispered records are only taken from a **catch-up peer**: someone who answered our
`Q`/`R` (their `S`/`T` naming us, within 5 minutes of our request) or someone we're answering. A peer
counts for 5 minutes, renewed by 2 minutes with every chunk they send. `S` only counts on the guild
channel, and `T` only on the officer channel from an officer.

Each collection's records are sent **oldest first**, and a record is queued only if all its chunks fit.
A transfer cut short then leaves the requester with everything up to some time, so its watermark is
honest and the next catch-up carries on from there. `Store.Put` refuses a record too big to send
(over 60 chunks), since every receiver would drop it.

The time asked from is `TLN_DB.caught`, not just the newest record held: a record saved here or received
live is dated today, and would hide whatever changed while the player was away. Only records in an
answer to our own catch-up move it on, and only those we keep.

**Someone still catching up isn't a good source.** A copy that's waiting for its own answer, or still
receiving it (nothing for 20 seconds means it's finished), waits 10 to 16 seconds more before answering
anyone, and only does if nobody else has. Two people logging in together may have only each other.
Older versions answer straight away, so the requester checks too: it sees everyone's `Q`, and if its
answerer has asked within the last minute and not been answered, it takes the records but keeps asking,
a minute later. By then nobody better is on. An answerer who's asking never moves `caught` on.

**My own profile waits for the catch-up.** The copy here may be old, if I last played on another
computer. Until `Sync.CaughtUp()`, what `PR.RefreshFromGame` reads stays in this copy only, with the
profile's old time, so a newer profile from the guild still replaces it. `Sync.OnCaughtUp` then shares it.

If nobody answers (no one else with the addon was online), the request is sent again, a few seconds
after the first `V` or `H` that arrives 30 seconds or more after it.

**Sending is paced.** Two queues, live changes first and catch-up after, are sent a message at a
time. If the game reports throttling, the queue waits and tries again. If it holds addon messages back
(`AddOnMessageLockdown`, during boss fights) or says we're not in a guild (a loading screen), the
message is tried again every 2 seconds, for up to 15 minutes and 1 minute respectively.

**Whispers to someone who's logged off are dropped.** Each one would make the game print "No player
named 'X' is currently playing.", and a catch-up reply can be hundreds of messages. Before sending a
whisper, the queue skips it if the roster shows that person offline and they haven't sent us
anything in the last minute (the roster can lag behind someone logging in). If the game prints that
line for someone we whispered in the last 30 seconds, everything still waiting for them is dropped,
the line is hidden, and they aren't whispered again for five minutes, or until they send something.

Only guild members' messages are processed at all. Officer-scope requests are answered only by
officers, only to officers, and only on the officer channel.

## The game hiding data

The Midnight client marks some values as secret in combat and instances: unit names, chat text, and
sometimes the sender of a message. Touching a secret value in the wrong way raises an error. The
addon guards every such read:

- `TLN.IsSecret(v)` tells whether a value is secret.
- `TLN.Safe(fn, ...)` calls a game function in `pcall` and returns nothing if it fails or its
  first result is secret.
- `TLN.SafeUnitName(unit)` returns a name only when it's safe to use.

When a value is secret, the feature that needed it skips that moment. A blacklist warning or loot
capture might not fire in combat, but nothing errors.

## Features worth knowing about

- **Loot capture** builds patterns from the game's own `LOOT_ITEM` strings, so it reads "X receives
  loot" in any language. Drops are only collected in a raid instance (`Loot.InRaid`: `GetInstanceInfo`'s
  type is `raid`), never in dungeons, scenarios or the open world. Every member's copy in the group
  records drops, so the history fills in even when no officer is there. An officer's copy records the
  quality they choose (`lootQuality`), straight away (`lootAuto`) or into `pendingLoot` on their own
  computer to check first. A member's copy records Epic and better (`Loot.MEMBER_QUALITY`), straight away.
  An automatic record's id is `auto-<item id>-<player>-<night>-<n>`: the night is the raid night's date
  (before 6am counts as the day before) and `n` counts copies of that item to that player that night.
  Every copy in the raid works out the same id and waits before writing (`Loot.AutoWait`): an officer's
  1 to 5 seconds, a member's 6 to 20, so an officer's goes first and a raid of members doesn't all
  write at once. It writes only if no record of that drop has arrived (or been removed) by then, so
  the raid makes one record between them. "That drop" is the same item to the same player within two
  minutes, by the record's `player`, not its id: the id turns every letter that isn't plain A to Z into
  `_`, so "Jöhn" and "Jähn" look the same in it. If a different drop already has the id, the next free
  copy number is used, which every copy works out the same way.

  The write rule only lets a member add a drop as it happens: the record's id must be the one
  `Loot.AutoId` gives for its own item, player and night (copy 1 to 20, written plainly), written no
  more than 10 minutes after the drop, with no note. The night may be the one either side, for a copy
  whose realm clock is an hour out near the 6am line. It never replaces a different drop unless it was
  written earlier: a copy that hadn't caught up can give a second drop of the same item the first
  drop's id. A record sent live must also be no more than 30 minutes old by the receiver's clock (the
  game can hold addon messages back for a whole boss fight, `Sync.WAIT_SECONDS`). A catch-up relays older
  records, so the write rule is told which it is (`Store.Apply`'s `relay`): a modified client
  answering a catch-up could still slip in a made-up drop, which an officer can remove. Only officers
  edit, remove or record by hand. Which copy wins
  (`LootWins`): an officer's beats a member's whatever their times, so a member's copy written just
  after an officer's on a slow connection gives way everywhere; of two members' copies the first
  written stays, so a later one can't replace it. An officer who checks drops in Waiting first sees
  "Already recorded" on one a member's copy has recorded (`Loot.RecordedAs`), and recording it updates
  that record instead of adding another. Before 2.22 loot was officers' only, so older copies refuse
  members' records until they update.

  Each loot
  record has `source` (boss or mob), plus the optional `instance` field, which comes from
  `GetInstanceInfo` in a dungeon, raid or scenario. The optional `difficulty` field is still part of
  the record but is left empty and never shown, because WoW Forever's dungeons and raids have no
  difficulty settings. Older versions ignore both fields. The
  `source` is chosen in this order:
  1. The mob whose corpse the officer looted the item from. On `LOOT_OPENED`, each slot's
     `GetLootSourceInfo` GUID is matched against the target's or mouseover's GUID, and the match is
     kept for 2 minutes.
  2. The last boss from a successful `ENCOUNTER_END`, for 5 minutes. `ENCOUNTER_START` clears it,
     and so does moving to another instance.
  3. Otherwise it's left empty. A loot message doesn't name its source, so trash looted by someone
     else can't be identified.
- **Recipe scanning** runs two seconds after a profession window opens or changes. It skips linked,
  guild and NPC windows, reads the learned recipe IDs and their categories, and shares them only if
  they've changed. The IDs are stored in the window's category order, and the optional `cats` field
  says how many belong to each category (`Potions=4;Elixirs=2`). A list without it shows as one group.
  Recipe names are looked up on each player's computer, so they appear in that player's language.
- **Group finder posts** expire by themselves (at most 2 hours). A ticker clears expired posts every
  minute.
- **The guild bank** can only be read while the vault is open, so officers' addons copy it then. On
  `GUILDBANKBAGSLOTS_CHANGED` the addon reads the tab open in the vault (`GetCurrentGuildBankTab`), if
  the officer's rank can view it, and shares it 3 seconds after the last change or when the vault
  closes. The newest reading of a tab wins, so one taken while the tab was still loading is replaced
  before it's sent. A tab is shared only if it changed, or if the copy is over 6 hours old. Items are
  one string, `slot:item:count[:enchant:suffix]` per slot, comma-separated; slots go down each of the
  14 columns, 7 to a column, as in the game. Every tab goes to `bankall` for officers. A tab is shown
  to members while `bank` holds a live copy of it, so ticking the box copies it there and unticking
  it leaves a tombstone; officers' later looks update both. The gold, from `GetGuildBankMoney`, is
  `bank`'s `gold` record. Tabs past `GetNumGuildBankTabs` are removed. Only showing and hiding tabs
  goes in the officer log.
- **Recruitment** is officer-only end to end: the records use the officer channel, members' addons
  ignore them, and an addon whose character stops being an officer wipes them on the next roster
  update, along with every other officer-channel collection (the guild bank's `bankall`). The
  officer log is wiped at the same time.
- **Repeating events** are a `series` record plus ordinary events whose ids are
  `seriesId:YYYYMMDD`. Officers' addons create any dates missing in the next 28 days, at login and
  then hourly. Because the ids are fixed, two officers doing it at once make the same record, not two.
  The check uses every stored event including tombstones, so a date that was removed or edited on
  its own is never made again or overwritten. Start times are worked out in server time from the
  first date's day and hour, so a 20:00 raid stays at 20:00 across clock changes. Dates are also
  matched by their start, so a date whose id has another day (made before 2.21 with the officer's own
  day, or before 2.22 with the UK's) isn't made twice.
- **Raid groups** ([RaidPlans.lua](../TheLordNelson/Modules/RaidPlans.lua)) are two records per event, so the
  guild keeps seeing what was last published while a new draft is worked on. Publishing writes `eventId`
  and leaves a tombstone for `eventId:draft`. A record's `raids` is a list of `{ name, size, slots }`, where `slots`
  is the names in order, comma-separated, with nothing between the commas for an empty place. Six raids
  of 40 fit in one record. Drafts travel on the guild channel, because raid leaders can't use the officer one, so
  members' copies hold them too: the window hides them, but they aren't secret. They never set off
  alerts or go in the officer log. The page shares a draft 5 seconds after its last change, so moving people
  about isn't a message per click, and the last save wins.
- **The buff check** (`RP.Check`) goes by each person's class, and the spec on their profile for the role
  they signed up as. What it looks for is `RP.BUFFS`, one table to correct when the game changes. It comes
  from fan guides read in December 2026, as there's no official list.
- **Late sign-ups and standby.** A reply is late if its reply (coming, maybe, can't come) last changed
  after the event's cut-off (`closes` minutes before the start). That's the sign-up's optional
  `statusAt` (added in 2.21.0), or `updated` without it. A changed sign-up arriving without `statusAt`
  takes it from the copy we had when the reply's the same. Standby is the event's `bench` list.
- **Server time.** Everything uses the realm's clock: the times the window shows and asks for
  (`TLN.FormatDate`, `TLN.FormatDateTime`, `TLN.ServerDate`, `TLN.ServerTime`; day pickers use
  `W.SERVER_CLOCK`), the dates in record ids (repeating events' `seriesId:YYYYMMDD`, automatic loot
  ids), raid nights and repeating events' start times. Server time is the same for every player, so
  every officer works out the same ids and times whatever their own time zone. Event times
  (`TLN.FormatEventTime`) add the player's own time when that's different. Quiet hours are the only
  thing on the player's own clock: they're about when the player is asleep.

  The game gives the realm's clock now (`C_DateAndTime.GetServerTimeLocal`, or `GetGameTime` without
  it), rounded to 15 minutes, but not when it changes. `TLN.REALM_CLOCK` (top of Core/Init.lua) says
  that: `changes` is `"eu"` (last Sunday in March to last Sunday in October, 01:00 GMT), `"us"` (second
  Sunday in March to first Sunday in November, 02:00 local) or `"none"`, and `standard` is the realm's
  winter hours ahead of GMT, used only if the game gives no clock. `TLN.RealmOffset` takes the realm's
  winter time from the clock now and adds summer time by that rule. A reading more than 14 hours from
  GMT, or not within two minutes of a quarter hour, is ignored (early in login the game can give 0),
  and the clocks aren't read at all until `PLAYER_ENTERING_WORLD`. A good reading is kept for a minute
  and remembered in `TLN_DB.realmStandard`, which stands in until the game gives one. A reading that's
  different from the one remembered has to hold for 30 seconds before it's used, so a wrong one the
  game gives for a moment isn't taken. In the hour before and after US clocks go back, the clock fits
  both winter and summer time; the one remembered (or `standard`) decides. A guild on another realm sets
  `TLN.REALM_CLOCK` along with `TLN.GUILD`.

  Before 2.22 ids used UK time. For a realm on UK time that's the same thing. Otherwise a date or
  drop near midnight can have another day in its id on an older version, so repeating dates are also
  matched by their start, and an automatic loot record isn't written if one for the same item and
  player, under any id, is less than two minutes old.
- **Officer data and alts.** `TLN_DB` is shared by every character on the account, so the characters seen
  as officers are kept in `TLN_DB.officerChars`. Officer-channel collections and the officer log are
  wiped only when a character in that list is found without officer rank and no other is left. Only a
  rank in The Lord Nelson counts, and nothing is checked or wiped while the addon is dormant, so an
  officer who leaves keeps the data until they're back below officer rank. Others in the list that the
  roster shows below officer rank are dropped from it; one not on the roster is kept for 30 days, in case
  it hasn't loaded. A character below officer rank on an officer's account keeps them, but doesn't show
  or receive them. With no list yet (the first run after updating from 2.20), a character below officer
  rank in the guild wipes them, as before.
- **Older repeating-event ids.** Before 2.21 a series date's id had the officer's own day. Topping up
  skips a date whose series and start already exist under any id, and changing a series matches an older
  date by its guild-time day.
- **Since you were last on.** `TLN_DB.lastSeen` is saved at logout, and `TLN.since` is taken from it at
  load (a `/reload` within two minutes keeps the time from before it; with nothing saved, a day ago).
  `TLN.IsNews(rec)` is true for records changed since then. "New announcement", "New poll", bounty
  and craft request alerts only fire for news, so a reinstall's catch-up doesn't flood the chat.
  Home's "Since you were last on" line comes from `TLN.SinceLastOn()` in
  [Summary.lua](../TheLordNelson/Modules/Summary.lua), which counts others' changes since then.
- **What's waiting.** `TLN.Waiting()` (also in Summary.lua) lists what needs me, from the same counts as
  the tabs' badges, for the minimap and AddOns buttons' tooltips. It reads only; nothing is sent.
- **Spec icons** in the line-up need nothing new in the sync. A profile's `spec` is text:
  the tick boxes save up to two names, main one first ("Holy, Shadow"), and older profiles hold whatever
  was typed. [Specs.lua](../TheLordNelson/Modules/Specs.lua) matches either to the class's three talent
  trees by how the words start. Who could switch role is worked out from that, not stored. `EV.LineUp` groups and numbers the replies.
- **Sign-up order** is a sign-up's optional `first`: the time of the first reply, or of coming back after
  "Can't come" (`updated` if it's missing). Versions up to 2.18.1 drop it, so when a changed sign-up
  arrives without one, each addon takes it from the copy it had, unless the person is coming back.
  Lateness still goes by `updated`.
- **Attunements** can only be checked for the player's own character, so each addon checks itself
  (`C_QuestLog.IsQuestFlaggedCompleted`, `C_Item.GetItemCount` for bags only, because raid entrances
  don't look in the bank, and `GetAchievementInfo`) and puts the ids it meets in its profile's `att`
  field. A profile without `att` is "unknown", not "no". Built-in raids live in the code with ids
  starting `std-`. There's one: of WoW Forever's launch raids, only Onyxia's Lair needs an
  attunement. It checks the quest chain's last quest (6502 for the Alliance, 6602 for the Horde) or the
  Drakefire Amulet (item 16309) in the character's bags.
  A record in `attunements` with the same id replaces a built-in one, and a tombstone hides it. The check runs
  with the profile refresh, 5 seconds after a quest is turned in or an achievement earned, after bag
  changes if any raid checks an item, and when the definitions change.
- **Gear** works the same way: each addon reads its own character's worn items and shares them in its
  profile's `gear` field, one `slot:item:enchant:item level` entry per slot, comma-separated (the
  shirt and tabard included, for the character sheet), with the average item level in `ilvl`. That's a few hundred bytes
  rather than full item links. It's shared a minute after the last `PLAYER_EQUIPMENT_CHANGED`, and
  only if something changed. Receivers rebuild a link from the item and enchant ids for the tooltip,
  so it shows the base item; the item level shown is the wearer's own. A profile without `gear` was
  shared by a version from before 2.12.0.
- **Polls** show counts, not names, but votes are ordinary guild records, so they aren't secret.
- **The officer log** starts when it first records something and ignores older records that
  catch-up brings in, so a new officer's log isn't filled with history. It keeps 90 days and at most
  1,000 entries.
- **Quiet hours** only stop sounds and on-screen alerts (`TLN.Quiet()`); chat lines always print.
- **Game sounds** are our own `.ogg` files in `Media/sounds`, played with `TLN.PlayGameSound(name)`
  (Core/Init.lua). They need both the `sound` and `gameSounds` settings, quiet hours silence them
  unless the Games tab is open, and the same sound won't play twice within 0.3 seconds.
  [tools/make_sounds.py](../tools/make_sounds.py) makes them from sine waves and noise.
- **Export** builds plain text in [Export.lua](../TheLordNelson/Modules/Export.lua): tab-separated
  with a header row for spreadsheets, or one line per row for Discord. The copy box is
  `W.CopyBox`.

### Updates

Addons can't look online, so `Modules/Updates.lua` goes by the versions guildies send in `V` and `H`.

- **Chat line**: once a session, for any newer version heard in a `V`, or remembered.
- **Button, minimap mark and window**: only for a version that an officer runs, or that at least two members
  run or beat (`Sync.ConfirmedVersion`). Otherwise one person with an edited copy could nag the whole guild.
- **When the window shows**: two or more versions behind by the middle number, a new first number, or a
  week after first hearing of a newer one. Closing it puts it off until the next server day. It waits
  for combat, instances, quiet hours and the welcome screen, and never takes the keyboard by itself.
- **What's remembered**: `TLN_DB.update = { v, since, heard, later }`, for the whole account. It's cleared once
  this copy catches up, or when nobody's been seen on that version for 30 days.

There's no setting to turn it off. Copies from before this was added only print the chat line.

## The browser demo

[demo/index.html](../demo/index.html) is a single self-contained page. It mirrors the Lua modules and
tabs in JavaScript with made-up data, so the layout and behaviour can be checked without the game. It
doesn't run the Lua. When a module or tab changes, the matching part of the demo should change with
it. The demo keeps its data in `localStorage` under a versioned key; bump the key when the seed data's
shape changes.
