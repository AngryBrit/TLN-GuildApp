# Troubleshooting

Most problems are one of three things: the addon isn't loading, nobody's online to sync with, or the
game is hiding information from addons at that moment. Work through the section that matches.

## The addon doesn't load

### `/tln` says "Type '/help' for a listing of a few commands"

The addon isn't loaded.

1. **Check the folder.** It must be `Interface\AddOns\TheLordNelson\TheLordNelson.toc`. A common
   mistake is an extra folder level, such as `AddOns\TheLordNelson-2.3.0\TheLordNelson\...`, from
   extracting into a new folder. Move the inner `TheLordNelson` folder up.
2. **Check it's ticked** in **AddOns** on the character select screen.
3. **Tick Load out of date AddOns** if it says the addon is out of date. That happens when the game
   updates its interface version before the addon does.
4. **Restart the game** if you added the folder while it was running. `/reload` doesn't find new
   addons, only changed ones.

### It says it "only works for members of The Lord Nelson"

The addon only runs on characters in the guild.

- **Is this character in the guild?** Alts in other guilds, or in none, can't use it.
- **Just logged in?** The game takes a few seconds to load your guild. If `/tln` says it's still
  checking, try again in a moment.
- **Has the guild been renamed?** The addon looks for the exact name in `TLN.GUILD` in
  `Core/Init.lua` (capitals don't matter). A renamed guild needs an update.

### A Lua error appears when logging in or opening a tab

Note the file and line in the error, and the version from **Settings**. Then:

- Make sure the whole folder was replaced. Mixing files from two versions causes errors. Delete the
  `TheLordNelson` folder and extract the zip again.
- Report it with the error text. Leave out other players' names if you're sharing it outside the
  guild.

## Updates don't arrive

### My guildie's change doesn't show up for me

- **Were you both online?** Live changes reach only people online at the time. Anything missed is
  fetched at your next login, or with `/tln sync`, but only if someone who has it is online.
- **Are you on the same version?** Different versions still sync, but a newer one may have features
  yours doesn't show. If a guildie has a newer one, you'll see it in chat
  after login, at the top of the guild window and in **Settings**. It can't know until you've been online
  with someone who's updated.
- **Is it an officer-only change?** Recruitment only ever goes to officers.
- **Do you both agree who the officers are?** Each addon checks officer changes against its own copy
  of the guild roster and its own `/tln officerrank` setting. If yours is lower than everyone else's,
  your addon refuses changes from people it doesn't think are officers. Everyone should use the same
  value. Check yours with `/tln officerrank`.

### I've updated, but it still says there's a newer version

- **Restart the game.** A `/reload` can miss new files, so close the game fully and start it again.
- **Check Settings.** It shows the version you're running. If that's the old one, the update may have gone
  into another copy of the game: in the CurseForge app, make sure you're looking at WoW Forever.
- **Is there an even newer one?** The notice names the version it means.

### No "Synced" line after `/tln sync`

The addon only says how many updates arrived after you press **Sync now** or type `/tln sync`, and
says nothing if none did. That's fine if you were already up to date. Updates that arrive at login or
while you play are applied quietly. If you know you're missing something, check that someone
who has it is online and on the same version, then try again in a minute. If the first person to
answer had nothing newer either, so do you.

### Some updates arrive slowly after logging in

Catch-up is paced to stay under the game's limits for addon messages, and a guild with a lot of
history can take a minute or two to send it all. Live changes jump the queue, so new things still
arrive quickly.

## Alerts and warnings

### A blacklisted player didn't trigger a warning

- **Combat or an instance.** The game hides player names from addons at those times, and the addon
  can't warn about a name it can't read.
- **Settings.** Check the alert, sound, nameplate and tooltip options under **Blacklist warnings**, and
  that **Sounds** isn't set to **No sound**. If you hear nothing at all, check the game's master volume.
  **Alert for reported players too** controls whether unconfirmed reports warn you.
- **Cooldown.** The same player and situation only warns once every few minutes, so you're not
  flooded.
- **A different character name.** The blacklist matches on character name. Players on alts or after
  a name change need a new entry.

### I didn't get an event reminder

Reminders go to people who replied **Coming** or **Maybe**, 15 minutes before the start, and only
while you're logged in at that moment.

### Alerts print in chat but make no sound or on-screen message

Check **Settings** > **Quiet hours**. While quiet hours apply (between the two times, in combat, or in
dungeons and raids, whichever is ticked), sounds and on-screen alerts are skipped and only the chat
line shows.

## Roster

### Someone's attunements show as Unknown

Each member's own addon checks their character and shares the result. It shows as **Unknown** until
that player logs in on that character with the addon.

### Someone is attuned but shows as not attuned

For Onyxia's Lair, they need to have finished the quest chain (their addon needs to be up to date for that) or
carry the Drakefire Amulet in their bags, not their bank. `/tln attune` tells them if the amulet is in
the bank, which the entrance won't accept.

For a raid an officer added, the quest, item or achievement ids may be wrong. Ask them to type
`/tln attune`: it shows which check passed, or what was checked. They can find the right quest with
`/tln attune quests`, which lists the quests in their log with their ids. An officer can then fix the
raid's checks under **Roster** > **Attunements**. Everyone's status updates within a few seconds of
the change reaching them.

## Professions

### I'm not in the professions directory

Your recipes are shared when you open one of your own profession windows with the addon running.
Open each profession once. Linked recipes from chat and NPC trainer windows don't count.

### A crafter's recipes are one long list with no headings

The headings come from the crafter's own profession window, so a list only gets them once that
crafter has opened the profession with a version of the addon that has them. Ask them to open it
once. If yours still has none after opening it, type `/tln recipecheck` with the window open and
send what it prints to whoever looks after the addon.

### A recipe shows as "Recipe 12345"

Recipes are shared as ID numbers, and your game turns them into names. If your game hasn't loaded
that recipe's name yet, you see the number. It usually fixes itself after a moment; reopening the tab
redraws it.

### Nobody's told when I ask for something

Only guildies whose addon has shared the recipe are told, and only if they're online and haven't
turned the alert off in **Settings**. If **Who can make it** on your request is empty, nobody has
shared that recipe yet. Type the item's name exactly as the recipe is named, or shift-click it, so
the match works.

## Loot

### Drops weren't collected while raiding

- Collecting is for officers only, and only while in a group.
- Check **Settings** > **Loot (officers)**: it's on, and the quality is low enough for the item.
- Inside some instances the game hides chat from addons. Nothing can be collected then. Use **Record
  loot** to add it by hand.

### A drop shows the instance but not the boss or mob

- **Boss**: credit lasts 5 minutes after the kill. Loot handed out later than that (for example by
  master loot after a long discussion) only gets the instance. Edit it in the form before recording.
- **Trash**: the game's loot message doesn't say which mob dropped an item. The addon can only name
  the mob when you loot the corpse yourself with it targeted. Trash looted by anyone else shows just
  the instance.

### Shift-clicking an item doesn't put it in the box

Click in the **Item** box first so it has focus, then shift-click the item in your bags, the loot
window or chat. If another addon also captures shift-clicks, try typing the item's name instead.
The same goes for the wishlist box and the attunement form's quest, item and achievement boxes.

## Exporting

### My export won't paste into columns

Choose **For a spreadsheet** in the copy box before copying. That version separates columns with
tabs, which Excel and Google Sheets split into columns when you paste into a single cell. **For
Discord** gives plain lines instead. If you clicked in the box and lost the selection, close it
and export again: it opens with everything selected.

## Recruitment

### The Recruitment tab is missing

It's only shown to officers. If you are one, check `/tln officerrank` covers your rank number (0 is
the Guild Master), and give the guild roster a moment to load after login.

### Invite to guild did nothing

Your guild rank needs the in-game permission to invite. The addon can't grant it.

## Still stuck?

Report it with the version (shown in **Settings**), what you did, what you expected, and any error
text. Leave out other players' names if you're sharing it outside the guild.
