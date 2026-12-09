# Security policy

## Reporting a vulnerability

Report it privately through GitHub: on this repository's **Security** tab, choose **Report a
vulnerability**. Don't open a public issue, and don't put working exploit details in a commit
message or pull request description.

Please include what you were able to do, the steps to reproduce it, and the version (`VERSION` at
the repo root, or the version shown in the addon's **Settings**). We'll confirm we've received it and
agree a fix and disclosure timeline with you.

Fixed issues are recorded in [CHANGELOG.md](CHANGELOG.md) once a fix is available, not before.

## Supported versions

Only the current release gets fixes. Guild members should update to the latest release.

| Version | Supported |
|---------|-----------|
| 2.3.x   | Yes       |
| < 2.3   | No        |

## What the addon is, and what actually protects the guild's data

The addon runs inside the game's addon sandbox. It can't read or write files outside its own saved
variable, can't reach the internet, and can only send hidden addon messages through the game. Every
copy trusts nothing it receives until it has checked it. The surfaces worth thinking about:

- **Anyone in the guild can send messages.** Every guild member's addon can broadcast records. The
  defence is that each receiver checks every record against its own guild roster and the
  collection's write rule: officer-only changes from someone its roster says isn't an officer are
  refused, owner-only records can't be changed by anyone else, and a live change must come from the
  player named as its author. A way to make another player's addon accept a change that its own
  roster and rules should refuse is a serious finding.

- **Officer-only data must stay with officers.** Recruitment records and votes are sent only on the
  officer channel or by whisper to officers, ignored by members' addons, and wiped from an addon
  whose character stops being an officer. A way for a non-officer to receive or keep that data is a
  serious finding.

- **Received text is untrusted.** Every incoming record is sanitised: types checked, lengths
  clamped, and the codec escapes pipes so a record can't carry chat escape codes or fake links. A way
  to get a crafted record to run code, break another player's UI, or show misleading links is a
  finding.

- **Floods.** Record sizes, chunk counts and the decoder's depth and token counts are capped, and
  sending is paced. A message pattern that freezes or disconnects other players' clients is a
  finding.

- **Officer rank is a shared setting.** Which ranks count as officers comes from each player's
  `/tln officerrank`. Someone who sets theirs higher only changes what their own addon accepts; it
  doesn't let them make changes others accept. Guilds should keep everyone on the same value.

- **Content is people's words about people.** Blacklist reports and recruitment notes are written by
  guild members about other players. Keep them factual. This repository contains only made-up names,
  in the demo and tests; real guild data never belongs in it.

## Scope

This policy covers the code in this repository. Issues in the game client or its addon API belong
with the game's developers. Please tell us anyway if this addon's use of them makes an issue
materially worse.
