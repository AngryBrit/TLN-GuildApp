# Using The Lord Nelson guild addon

A tab-by-tab guide. For installing, see the [README](../README.md#install). Everything here works the
same in the [browser demo](../demo/index.html), which is a safe place to try it first.

## Opening it

The addon only works on characters in The Lord Nelson. On any other character, `/tln` just says so, and nothing is shown, sent or shared. Your saved data stays put for your guild characters.

Open it with `/tln`, the minimap button, or the AddOns button by the minimap. Use the tabs down the left side. Drag the minimap button to move it round the minimap's edge. Point at either button to see what's waiting for you: events to reply to, polls to vote in, unread announcements, crafts you can make and your move in a game, and for officers, applicants, blacklist reports, bounty claims and drops to record.

The first time you log in with the addon, a welcome screen comes straight up. It says what the addon does and asks you to set up your profile: press **Set up my profile**, then pick your role, tick your specs and save. If you choose **Later**, it asks again next time you log in, until your profile's set up or you tick **Don't show this again**. It waits if you're fighting or in a dungeon. If you've reinstalled, it closes by itself when your old profile comes back from the guild. Type `/tln welcome` to see it again.

**Keeping up to date.** When a guildie has a newer version, the addon says so in chat after you log in. A button at the top of the window and a yellow dot on the minimap button stay until you update: press the button to see how. If you're two or more versions behind, or have been behind for a week, that window opens by itself once a day. **Later** puts it off until tomorrow. It waits for fights, dungeons, raids and quiet hours to end. Restart the game after updating, as a `/reload` isn't always enough.

## Home

![The Home tab](images/home.png)

Shows who's online, how many groups are looking for people, how many craft requests you can make, how many players are on the blacklist, the next three events, and the guild's announcements. New and pinned announcements are marked. If there are unread ones, you're told when you log in.

Reply to each of the next three events with its **Coming**, **Maybe** or **Can't** button; your current reply is picked out. It uses the role you last gave for that event, or your profile's. To change your role or add a note, open the event.

Under the summary, **Since you were last on** counts what others have added or changed while you were away: upcoming events, loot, open polls, craft requests and bounties. It's left out when there's nothing new.

**Officers** can post, edit, pin and remove announcements.

## Polls

Questions from the officers, such as which night suits people for a raid. Click a poll and pick an answer. You can change your vote until the poll closes. Each answer shows how many votes it has, with a bar. The tab shows how many open polls you haven't voted in. You're told in chat about new polls, and at login about any you haven't voted in, unless you turn that off in Settings.

Results show counts, not names. Votes are shared between guild members' addons like sign-ups are, though, so they aren't secret.

**Officers** can:
- **New poll**: write the question, give two to six answers, and choose how long it stays open (a day, three days or a week). The answers can't change once it starts.
- **Close poll now** to end it early, or **Remove** it.
- **Export results** as text.

Closed polls are cleared out 30 days after they close.

## Events

![An event with its line-up](images/events.png)

Raids, dungeon runs, PvP nights and social events. Click an event to see who's coming against how many tanks, healers and DPS it needs: the tanks, the healers, then the DPS by class. Everyone has the game's icon for their spec and a number, which is the order they first replied in. Changing your reply or role keeps your number, but if you say you can't come and then sign up again, you go to the end. Hover over someone for their class, spec, role and note. Reply **Coming**, **Maybe** or **Can't come**, and pick the role you'll play with the **As:** button. It starts on the role in your profile. The tab shows how many events in the next week you haven't replied to.

Your spec's icon comes from **Your specs** on your profile. If you have dual spec, the one that suits the role you signed up for is used, and the other shows as a small icon after your name. Without a spec, your class's icon shows.

Under the line-up, **Could tank**, **Could heal** and **Could DPS** list people who are coming as something else but have a spec for that role, with the role they signed up for in brackets. Use them to see who can switch if you're short. Notes, late replies and missing attunements are listed under the line-up.

A raid to Onyxia's Lair, Hyjal Summit or the Barrow Deeps shows that raid's picture: a small one beside its name in the lists, and a big one on its page. It comes from the event's name. When an officer creates a raid, the form's **Raid** picker fills in the title, how many tanks, healers and DPS it usually needs, and Onyxia's attunement for them. Numbers they've already typed stay as they are; pick **Something else** to name it yourself. A title that names one of these raids ("Ony", "Hyjal", "Barrow Deeps") gets its picture too, and a raid that needs the Onyxia attunement gets Onyxia's picture whatever it's called. Its line-up also shows how many are coming out of the raid's size: 40 for Onyxia's Lair, 20 for Hyjal Summit and 10 for the Barrow Deeps.

Dungeon events work the same way: the form's **Dungeon** picker lists all of WoW Forever's dungeons, its new ones first and then the classic ones, by level, and fills in the title. A dungeon event's page shows the dungeon's level range and zone.

If you said you're coming or might come, you get an alert 15 minutes before the start. You're also told if an officer or raid leader cancels the event, brings it back, or moves it, and the 15-minute alert moves with it. The day before an event you haven't replied to, a line in chat reminds you to. Turn both off with **Tell me when events change, and about ones I haven't answered** in Settings.

If an event needs a raid attunement and your character doesn't have it, you're told when you sign up. You can still sign up.

**Officers and raid leaders** can:
- create, edit, cancel or remove events. Click the day to pick it from a calendar (the arrows or the mouse wheel change month), then choose the hour and minutes from the two lists beside it. Times are your local time.
- **Repeat** a new event weekly or every two weeks. The addon keeps the next four weeks of dates in place, so the guild can sign up ahead. Editing one date asks whether to change just that date or that date and every later one. **Stop repeating** ends it and removes the dates that haven't started.
- set when **Sign-ups close**: an hour, two hours, four hours or a day before the start. Replies after that still count, but are marked *late*.
- choose which attunement an event **Needs**. Anyone signed up whose character isn't attuned is marked *(not attuned)* in the line-up.
- split everyone into **Raid groups**: see below.
- put people on **Standby**. They show in their own group in the line-up, aren't counted against the roles needed, and aren't invited with everyone else. Standby counts as attending when attendance is taken.
- **Invite everyone coming** to the group. It turns your party into a raid if needed.
- **Take attendance**, which records everyone in your group. If you're in a group 15 minutes after the start, the addon asks if you want to take it. You can take it more than once; new names are added.
- **Export line-up** as text, with who's coming, standby, late and not-attuned flags, and who attended.

### Raid groups

![Splitting sign-ups into raids](images/raid-groups.png)

When one night's sign-ups fill more than one raid, officers and raid leaders can split them up. Press **Raid groups** on a raid's page.

- Everyone still to place is on the left: people who are coming, then maybes. Anyone on standby isn't listed, so take them off standby first.
- Drag someone into a place, or click them and then the place. If someone's already there, the two swap. Right-click someone to take them out.
- **Add raid** makes another, up to six. Give each one a name, and a size of 10, 20 or 40 players.
- Under each raid is what it's **Missing**, such as *No Mage: Arcane Intellect*. **Not sure** means someone's spec isn't on their profile, so ask them. **Swap** suggests a move that would get a group a buff that only reaches five people.
- Your changes are a draft. It saves itself a few seconds after you stop, and other officers and raid leaders can carry on with it. If two of you change it at the same moment, the last one to save wins, so agree who's doing it.
- **Publish** shows the groups to the guild and tells everyone where they are. Changes after that are a new draft, and the guild sees the last published groups until you publish again. **Discard draft** goes back to those. **Take down** hides them again and keeps them as a draft.
- **Invite this raid** invites that raid's people once the groups are published. Anyone who can't come now, or is on standby, is left out, and you're told who.
- **Export** copies the groups as text for Discord or a spreadsheet.

The addon doesn't move people into their groups in the game's raid window; the raid's leader does that.

Once the groups are published, you get an alert with your raid and group, and another if they change. The event's page shows where you are too. Turn the alerts off with **Tell me when events change, and about ones I haven't answered** in Settings. Everyone needs a version of the addon with raid groups in it to see them.

Attendance shows on the Roster as a percentage of events with attendance taken in the last 60 days. Alts count towards their main.

## Group finder
Post what you're doing (a dungeon, a quest, a battleground) and which roles you need. Your post shows for 30 minutes, an hour or two hours, then disappears. Each character has one post; posting again replaces it.

Click someone's post to **whisper** them or **ask to join**. Asking sends them a popup with your name, level, class and role, and an **Invite** button. You're told in chat when a guildie posts, unless you turn that off in Settings. Quick version from chat: `/tln lfg Deadmines, need a healer`.

**Officers** can close anyone's post.

## Games
Play a guildie at **noughts and crosses**, **Connect four** or **Battleships**. Pick someone online and a game, and press **Challenge**. They get a popup and a sound (choose it in Settings), and the challenge waits in their Games tab if they're busy. Unanswered challenges lapse after 10 minutes. From chat: `/tln challenge Collingwud Ashford c4` (`ttt`, `c4` or `bs`).

- **Who goes first:** whoever challenged. In noughts and crosses they're X; in Connect four they're blue and the other player is gold.
- **Battleships:** your fleet (5, 4, 3, 3 and 2 squares) is placed at random. Press **Shuffle ships** until you like it, then **Ready**. Take turns firing at their waters. Each player's copy answers the shots at its own fleet, and when the game ends both fleets are shown so each copy can check the answers it got. If they don't match, the game isn't counted.
- **Leaving:** a game carries on after a `/reload` or logging out, as long as you both come back. **Resign** counts as a loss. If nobody's moved for 30 minutes, either of you can **close** it with no result.
- **Sounds:** a click when you move, a chime when it's your move (even with the window shut), a splash, a thud or a boom for your shots in Battleships, a fanfare when you win, and a sound when someone accepts or turns down your challenge. Untick **Play sounds in games** in Settings to turn them off. Quiet hours silence them too, except while you've got the Games tab open.
- **Leaderboard:** wins, losses and draws from the last year, for one game or all of them. Each result is written by the player who lost (for a draw, by one of the two), so nobody can give themselves a win.

You both need version 2.16.0 or later, and the list only offers guildies who are online with it. Moves are whispered between your two copies of the addon, and the game sometimes hides who sent a message in dungeons and raids, so play in the open world or a city.

## Roster

![The Roster tab](images/roster.png)

The whole guild, with alts grouped under their mains, and each main's attendance. The Professions column shows each member's primary professions as the game's icons (not cooking, fishing or first aid): hover over them to see every profession, secondary ones included, with skill. The Attuned column shows an icon for each raid they're attuned to (for Onyxia's Lair, the Drakefire Amulet): hover over it to see every attunement and whether they have it. A member's profile lists every profession, and also shows their recent loot, raid attunements and average item level. Press **Gear** on a profile to see what they're wearing on a character sheet laid out like the game's: each slot labelled, with the item's icon, name and item level, or "Nothing worn". Hover over an item for its tooltip, or shift-click it to link it in chat. Gear is shared by each member's own addon, so it shows what they wore when they last played, for members who run the addon. Search by name, class or profession, filter by role, or show only people who are online. Click a column's heading to sort by it, and click it again to reverse the order; the roster remembers your choice. It starts sorted by **Last seen**, with whoever's online first. Alts stay under their main, sorted with them. Click someone to see their profile, whisper them or invite them to your group. **Export** copies the roster as text.

**Raid leaders** are everyone at the guild's raid leader rank, the third rank down. They can do everything an officer can on the Events tab (create, change, cancel and remove events, repeat them, put people on standby, split them into raid groups, invite them and take attendance) and nothing else: loot, announcements, recruitment and the rest stay with officers. To make someone a raid leader, promote them to that rank in the game's guild panel; demote them to stop. The top of their window says **Raid leader**. Everyone's addon reads the rank from the guild roster, so nobody has to change a setting. Players still on 2.23.0 follow the rank too once an officer with a newer version has been online, and players on older versions won't see raid leaders' events until they update.

**Officers** see an **Officer note** button on each profile. Write anything officers should know about a member, such as how they play or what they're working towards. The note shows on the profile, with who last changed it and when, for officers only: members never see it, and their addon never receives it. Keep it factual, as every officer can read it. **Clear** removes it. Changes go in the officer log.

A green dot after a name means that person is online and running the addon; a yellow dot means they're on an older version, and their profile says which. Anyone online without a dot isn't running it, or hasn't logged in since they updated to a version that answers.

### Raid attunements

Each member's addon checks their own character and shares the result, so the **Attuned** column fills in by itself, with an icon for each raid. A character's column stays empty until its player logs in with the addon; hover over it to see which attunements aren't known yet. The attunement filter shows who's **Attuned** to a raid, or who's **Not attuned** to it (including anyone not known yet).

A character counts as attuned if any one of the raid's checks passes: a completed quest, an item carried in their bags, or an achievement. Of WoW Forever's launch raids, only Onyxia's Lair needs an attunement, so it's the one built in: a character counts as attuned once they've finished the quest chain (its last quest, for the Alliance or the Horde) or while they carry a Drakefire Amulet in their bags (it doesn't need to be equipped). The entrance looks for the amulet in your bags, not your bank, and `/tln attune` tells you if yours is in the bank. The Barrow Deeps and Hyjal Summit need nothing to enter.

**Attunements** shows what's checked for each raid, and whether your character has it. **Officers** can change a raid's checks, **Add a raid** for WoW Forever's own content, or remove one (built-in raids can be brought back). In the form, click a box and shift-click a quest from your quest log, an item or an achievement to add its id. `/tln attune quests` lists the quests in your log with their ids, and `/tln attune` shows which check passed for your character, which helps confirm the ids are right.

**Edit my profile** lets you set:
- your main, if this character is an alt
- your role (tank, healer or DPS)
- your specs: tick up to two of your class's three, your main one first
- when you're usually on, and a short note about yourself

Your class, level and professions fill in from the game automatically.

## Professions

![Crafting requests](images/professions.png)

Who in the guild can make what. Recipes are shared when a member opens one of their profession windows with the addon, and again whenever they learn something new, so the list fills up as people play.

- The directory lists each crafter, their skill and how many recipes they know. Click one to see their recipes, grouped under the same headings as the game's profession window. Click a heading to fold it away.
- Next to each recipe is the item it makes. Hover over either for the game's tooltip, shift-click either to link it in chat, or click the row to ask for one.
- Type in the search box (two letters or more) to find a recipe and who can make it. Hover over a recipe for its tooltip, shift-click it to link it in chat, or click the result to ask for it.
- **Ask for something**: shift-click the item into the box or type its name, say how many, whether you'll provide the materials, and add a note. Everyone in the guild sees it, and guildies who know the recipe are told in chat.
- **Requests** lists what people have asked for. The Professions tab shows how many open requests you can make.
- On a request, a crafter can click **I'll make it** to claim it, then **Mark as done** or **Give it back**. You're told when someone starts making your request and when it's done. You can edit or remove your own requests; officers can remove any.

Quick version from chat: `/tln craft flask` lists recipes matching "flask" and who knows them.

## Loot
A history of who got what, grouped into raid nights, newest first. Each row is one raid on one evening, such as "Onyxia's Lair" on Tue 08 Dec, with the raid's picture if it has one, with how many items dropped and who got them. Loot after midnight counts as the night before, and loot with no instance is listed as "Other loot". Click a night to see its loot, with the time each item dropped. Search by item, name, boss or instance to list matching items from every night, and hover an item to see its tooltip. Clicking a record shows that person's loot over the last 90 days, alts included. **Export** copies the history (or what matches your search) as text.

**My wishlist** holds up to 40 items you're hoping for. Shift-click an item into the box, choose how much you want it (**Best in slot**, **Upgrade** or **Off-spec**) and select **Add**, or use **Add to my wishlist** on a loot record, which adds it as an upgrade. Click an item's **How much** to change it, or the item to take it off your list. When you're given an item on your list, it comes off by itself. Wishlists are shared with the guild, and are cleared out if they haven't changed in six months.

**Officers** record loot:
- **Record loot**: shift-click the item into the Item box (from your bags, the loot window or chat), or type its name. Add who got it, the boss or mob, the instance, the event and a note.
- **Recorded straight away**: while you're in a group, epic and better drops are recorded for the guild as they drop, and chat tells you each one. If several officers are in the raid, each drop is still recorded once. Edit or remove a record if it's wrong. Change the quality, or turn it off, in Settings.
- **Waiting**: untick **Straight away** in Settings to check drops first. They're collected on your own computer instead: click one to check it and record it, or dismiss it. Nobody else sees this list. The **Wanted** column shows how many guildies have the item on their wishlist.
- When recording an item, **Wanted by** lists who has it on their wishlist: best in slot first, then upgrades, then off-spec, and within each the best attendance first, with how many items each has had in the last 30 days. While you're in a group, it lists only people in your group or raid, and so does the **Wanted** count; untick **Only people in my group** to see everyone.

What gets filled in for a drop recorded this way:
- **Instance**: always, when you're in a dungeon, raid or scenario (for example "Molten Core").
- **Boss**: when a boss died in the last 5 minutes. Starting the next pull, or leaving the instance, clears it.
- **Trash mob**: only for items you loot yourself from a corpse you have targeted. The game's loot messages don't say where an item came from, so trash that someone else loots is recorded with just the instance. Fill in the mob by hand if you know it.

Members can read the history but can't change it.

## Guild bank
What's in the guild vault, laid out like the game's: pick a tab along the top, hover over an item for its tooltip, or shift-click it to link it in chat. The guild's gold is at the top right. Type in **Search every tab** to find an item: the tabs show how many of it they hold, and anything else fades. `/tln bank <item>` opens the tab with that search.

The game only lets an addon read the vault while someone has it open, so this is the vault as an officer last saw it. Under each tab it says who saw it and when.

**Officers** update it just by using the vault: open it and click through its tabs, and your addon shares each tab a few seconds after it stops changing. You see every tab you can open in the game. Tick **Members can see this tab** to show a tab to everyone, or untick it to hide it again; new tabs stay hidden from members until you do. Showing and hiding tabs is recorded in the officer log.

## Recruitment (officers only)
Members never see this tab, and its data is only ever sent to officers.

- **Add applicant** with their name, level, class, spec, where they came from and notes.
- Move them along with **Start trial**, **Accept** or **Decline**. A trial shows which day it's on. **Reopen** brings a finished applicant back.
- Each officer can **Vote yes** or **Vote no**; voting again changes your vote. Everyone's votes show on the applicant.
- **Whisper** them or **Invite to guild** from the applicant's page. Inviting needs the guild's invite permission in game.
- An officer looking at a member's profile on the Roster also sees their recruitment status.

Accepted and declined applicants drop off the list (pick **All** from the filter to see them) and are cleared out after a year. If a character stops being an officer, their addon forgets all recruitment data.

## Officer log (officers only)

Who added, changed or removed what, and when: announcements, events, sign-ups, polls, loot, wishlists, recruitment, attunements, crafting requests and the blacklist. Search by name or what changed, and **Export** it as text.

It's kept by your own addon and never shared, so it only holds what your copy saw. Several changes someone made while you were offline arrive as one, so they show as one. It starts empty, keeps the last 90 days (up to 1,000 changes), and is wiped if your character stops being an officer.

## Blacklist
The quickest way to report someone is to right-click them: their portrait, their party or raid frame, or their name in chat. Choose **Report to blacklist** and pick what they did. That saves the report and shares it with the guild straight away, and only an officer can remove it. To tick more than one offence or add a note, choose **Add details**. Guildies don't have it on their menu.

You can also target someone and type what they did, with a note if you like: `/tln add ninja took the staff`. Use *ninja*, *grief*, *harass*, *camp*, *scam*, *spam* or *other*, in lower case. It works in a macro.

For the full form, type `/tln add` or use **Report a player** on the Blacklist tab. If they've already gone, pick them from **Recent players**: people you've grouped, traded or duelled with, or who've whispered or invited you, in the last day. The list stays on your computer. Keep notes short and factual.

The game can hide names in combat and inside instances. Someone it's hiding won't have **Report to blacklist** on their menu, and may be missing from **Recent players**.

To list a whole guild, use **Report a guild**. Type the guild's name, or target one of its members and press **Use target**. Guilds show in angle brackets, such as *<Bad Company>*, and go through the same reports and officer checks as players.

- **Members'** reports show as *Reported* until an officer looks at them.
- **Officers'** reports go straight onto the list as *Blacklisted*, and officers set the severity: *Watch*, *Avoid* or *Kill on sight*. Officers can also confirm, clear or remove any entry.

You get a chat message, an on-screen alert and a sound when a listed player:
- joins your group
- appears nearby or becomes your target
- whispers you, invites you to a group, opens a trade or challenges you to a duel

Their tooltip shows a blacklist line, and their chat messages get a **[Blacklist]** tag. **Warn my group** posts a one-line heads-up to group chat.

### Bounties
Officers can put a bounty on a player who's confirmed on the blacklist: open their entry and press **Post a bounty**. A bounty has points for the bounty hunters' board, and can have gold too, which the officer pays by hand. It lasts from a day to a month. Players with a bounty out have a gold coin beside their name on the list, and the bounty shows on their tooltip and in the warnings when you meet them.

Press **Bounties** on the blacklist (or type `/tln bounties`) to see every bounty and the **Bounty hunters** board: points, bounties collected and gold earned over the last year.

- **Claiming:** got them? Open the bounty, say where and when, and press **Claim it**. You can withdraw your claim while it's waiting.
- **Confirming (officers):** you're told when a claim comes in, and the Blacklist tab's count includes claims waiting. Click a claim, then **Confirm claim** or **Turn down**. Confirming gives the hunter the bounty and turns down any other claims on it.
- **Gold (officers):** send the hunter the gold by mail or trade, then press **Mark the gold paid**. The hunter's told.
- **Ending:** an officer can change a bounty or call it off. Clearing or removing the player from the blacklist calls it off too. Once a bounty ends it can't be claimed, but claims made in time can still be confirmed for a week.

The addon can't see who killed whom, so claims are on trust: a screenshot in Discord helps the officer check.

Members of a listed guild are flagged when they join your group, appear nearby, become your target or open a trade, and their tooltip says their guild is listed. You get one nearby alert per guild, not one per member. Whispers, invites, duels and chat tags only work for players listed by name, because the game doesn't say which guild those come from.

## Settings
Turn each warning on or off, choose whether to hear about new announcements at login, new group finder posts, craft requests you can make and changes to events, and auto-decline invites from listed players. Officers can also choose which drops are collected for recording.

Under **Appearance**:
- **Theme**: **The Lord Nelson** (the guild's dark blue look, the default) or **Blizzard UI**, which matches the game's own windows, with its frame, red buttons, tick boxes and gold headings. If you use EllesmereUI, there's also **EllesmereUI**, which gives the window EllesmereUI's look in your own accent colour and font. It's offered while EllesmereUI is running with its skinning on for The Lord Nelson (EllesmereUI's options, under Blizzard Skins+, Window Skins, Third-Party Addons). The theme changes straight away. You can also type `/tln theme` to swap between the first two, or `/tln theme guild`, `/tln theme blizzard` or `/tln theme ellesmere`.
- **Quiet hours**: no sounds or on-screen alerts between two times every day, in combat, or in dungeons and raids, whichever you tick. Chat messages still show, so you can catch up afterwards.
- **Sounds**: pick a sound for each kind of alert: blacklist warnings, event reminders and finished crafts, and someone asking to join your group. Each kind has a choice of the game's own sounds, such as raid warning, ready check, alarm clock or boss emote, or no sound. **Play** lets you hear one first. **Play sounds in games** turns the games' own sounds on or off. **Play alert sounds** under Blacklist warnings turns them all off at once.
- **Show the minimap button**: turn it off if you'd rather open the window with `/tln` or the AddOns button. `/tln minimap` does the same.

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
| `/tln craft <recipe>` | Find guildies who can make something |
| `/tln polls` | Open the guild's polls |
| `/tln attune` | Show which raids this character is attuned to, and which check passed |
| `/tln attune quests` | List the quests in your quest log with their ids |
| `/tln export roster\|attendance\|loot` | Copy the roster, attendance or loot history as text |
| `/tln recruit [name]` | Officers: open recruitment, or an applicant's page (or add them if they're new) |
| `/tln raidleaders` | List the raid leaders |
| `/tln sync` | Fetch the latest updates from guild members who are online |
| `/tln officerrank <n>` | Set which guild ranks count as officers (default 1, so ranks 0–1) |
| `/tln theme [guild\|blizzard\|ellesmere]` | Change the window's look: the guild's, the game's own or EllesmereUI's (on its own, it swaps between the first two) |
| `/tln minimap` | Show or hide the minimap button |
| `/tln welcome` | Show the welcome screen again |

## Good to know

- **Names only, no realms.** WoW Forever doesn't tell addons which realm a player is on, so players are matched by character name: first name and surname together.
- **Combat and instances.** The game hides some player information from addons in combat and inside instances. The addon skips anything it can't read, so a few warnings won't fire during fights.
- **Syncing.** A change goes to every guild member online at the time. When you log in, the addon asks whoever's online for anything newer than what you have, and sends back anything you changed while they were away.
- **Officer checks.** Each player's addon checks officer changes against its own copy of the guild roster, so everyone should leave `/tln officerrank` at the same value.
- **Event times.** Events are stored as a single moment in time, so everyone sees the start in their own computer's time zone.
- **Collecting drops.** The addon reads the game's own "receives loot" messages, so it works in any language. If the game hides chat from addons (it can inside instances), nothing is collected; record the loot by hand instead. Loot from more than a year ago is cleared out.
- **Recipe names.** Recipes are shared as ID numbers, and each player's game turns them into names in their own language. A recipe the game doesn't know yet may show as a number until it's been seen.
- **Exporting.** The copy box opens with the text selected: press Ctrl+C to copy, then Esc to close. **For a spreadsheet** pastes into Excel or Google Sheets as columns; **For Discord** gives one line per row.
- **Keep reports factual.** Everyone in the guild can read them.
