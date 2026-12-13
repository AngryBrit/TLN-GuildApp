# Building and releasing

You don't need to build anything to use or change the addon. The game loads the Lua as it is. The
only thing built is the zip players download, and a release does that for you.

## What you need

- **Node.js** (LTS) for the tests. They use two small packages, `luaparse` and `fengari`, installed
  with `npm ci`.
- **PowerShell**: Windows PowerShell 5.1 (it comes with Windows) or PowerShell 7, for the scripts.
- **git**, and the **GitHub CLI** (`gh`) signed in, for releases.
- **WoW Forever**, to try a change for real. Nothing else can run the UI.

## Day to day

```powershell
.\dev.ps1                       # open the browser demo
.\dev.ps1 -Tab professions      # open the demo on one tab
.\dev.ps1 -Test                 # run the test suite (installs dependencies the first time)
.\dev.ps1 -Build                # package dist\TheLordNelson-<version>.zip
.\dev.ps1 -Install -AddOnsPath 'D:\Games\WoW Forever\_retail_\Interface\AddOns'
```

Set `$env:TLN_ADDONS` to your AddOns folder once, and `.\dev.ps1 -Install` needs no path. After
installing, type `/reload` in game.

## The tests

`npm test` runs [tests/run.cjs](../tests/run.cjs), which:

1. **Syntax-checks** every `.lua` file in `TheLordNelson` against the Lua 5.1 grammar.
2. **Checks the TOC** lists every Lua file, and that every file it lists exists. A file the TOC
   misses never loads in game, silently.
3. **Checks the version** is the same in `VERSION`, the TOC, the fallback in `Core/Init.lua` and the
   demo's Settings text.
4. **Runs the logic tests.** Each `tests/test_*.lua` gets a fresh Lua VM (fengari), loads
   [tests/stubs.lua](../tests/stubs.lua), which fakes the parts of the WoW API the addon uses, and
   then loads every non-UI file from the TOC in order.

The logic tests cover the codec, the store's write rules and merging, sync (chunking, stand-down,
catch-up, officer scope), and each module: blacklist, profiles, events and attendance, loot, the
group finder, professions and recruitment. The stubs let a test pretend to be a different guild
member, send and receive addon messages, and run timers.

**The UI isn't tested here.** Frames don't exist outside the game. Check UI changes in the browser
demo, then in game.

**A trap when writing tests:** call `RunTimers()` before `ClearSent()` when you want a clean slate.
Messages queued on a timer are otherwise sent after you cleared the list, and the next assertion sees
them.

## The browser demo

[demo/index.html](../demo/index.html) is the place to check layout and flows before going in game. It
has no build step. After changing it, a quick check that it still runs is to open it with `#` and a
tab name for each tab, and to watch the browser console for errors. When a module or tab changes, the
matching JavaScript in the demo should change with it.

## Packaging

```powershell
.\build.ps1
```

[build.ps1](../build.ps1):

1. Reads [VERSION](../VERSION) and stops if the TOC disagrees.
2. Zips the `TheLordNelson` folder, with the folder at the top of the zip, so extracting into
   `Interface\AddOns` gives the right layout. Paths in the zip always use forward slashes.
3. Writes these to `dist\`:
   - `TheLordNelson-<version>.zip`
   - `TheLordNelson-<version>.zip.sha256`

`dist\` is ignored by git.

## CI

[.github/workflows/ci.yml](../.github/workflows/ci.yml) runs on every push and pull request to
`main`. It installs the test dependencies, runs `npm test`, builds the zip, and keeps it as a build
artefact for 14 days.

## Cutting a release

Releases are cut with [release.ps1](../release.ps1) from a clean working tree on `main`:

```powershell
.\release.ps1 -Version 2.4.0 -DryRun     # rehearse: writes, builds and publishes nothing
.\release.ps1 -Version 2.4.0             # cut it
```

In order, it:

1. Checks git, npm and gh are available and the working tree is clean.
2. Runs the tests. Any failure stops the release.
3. Writes the new version to `VERSION`, and stamps it into the TOC, the fallback in `Core/Init.lua`
   and the demo.
4. Promotes `[Unreleased]` in [CHANGELOG.md](../CHANGELOG.md) to the new version and today's date,
   and updates the compare links.
5. Runs the tests again (they check the version matches everywhere), then builds the zip.
6. Fills [RELEASE_NOTES_TEMPLATE.md](../RELEASE_NOTES_TEMPLATE.md) from the changelog section.
7. Commits "Release X.Y.Z", tags `vX.Y.Z`, pushes both, and creates the GitHub release with the zip
   and its checksum attached.
8. Hands over to GitHub. Publishing the release starts the **Publish** workflow
   ([publish.yml](../.github/workflows/publish.yml)), which uploads the release's zip to CurseForge
   for WoW Forever and then posts the changelog to the guild Discord's `#addon-updates` channel. It
   runs on GitHub, so a network that blocks CurseForge or Discord doesn't matter.

Useful switches:

| Switch | What it does |
|--------|--------------|
| `-DryRun` | Shows every step and changes nothing. |
| `-ReleaseNotesOnly` | Regenerates and republishes the notes for an existing release. |
| `-NoPush` | Commits and tags locally only. |
| `-NoGitHub` | Pushes the tag but doesn't create a GitHub release. |
| `-CurseForgeOnly` | Uploads an existing release's zip from `dist\` to CurseForge from this PC, and does nothing else. |
| `-DiscordOnly` | Posts an existing release to Discord from this PC, and does nothing else. |
| `-CurseGameVersion 1.60.1` | Tags the CurseForge file for this WoW Forever version instead of the newest one. |
| `-SkipTests` | Skips the tests. Only for emergencies; it's recorded in the notes. |
| `-AllowDirty` | Releases with uncommitted changes. Avoid. |

### CurseForge

The addon is published on [CurseForge](https://www.curseforge.com/wow/addons/the-lord-nelson) for **WoW Forever** only, since
it only switches on in the guild. The project page text is in [curseforge.md](curseforge.md).

The Publish workflow uploads to CurseForge once both of these are in place:

- **The project id** in the TOC, as `## X-Curse-Project-ID: 123456`. It's shown on the project's
  CurseForge page.
- **An API token**, created under API tokens in your CurseForge account, saved as the repository
  secret `CURSEFORGE_API_TOKEN` (see [Publishing from GitHub](#publishing-from-github)).

To upload from your own PC with `-CurseForgeOnly`, the script also needs the token. Put it in either
place:
  - **A `.env` file** in the repo folder. Copy [.env.example](../.env.example) to `.env` and fill in
    `CURSEFORGE_API_TOKEN=`. Git ignores `.env`, and the zip only holds the addon folder, so it isn't
    published.
  - **An environment variable** for your Windows user. Then open a new terminal:

    ```powershell
    [Environment]::SetEnvironmentVariable('CURSEFORGE_API_TOKEN', '<token>', 'User')
    ```

  If both are set, the environment variable wins. Never commit the token: anyone with it can publish
  files to the project. If it leaks, delete it on CurseForge and make a new one.

The script asks CurseForge for its WoW Forever game versions and tags the file for the newest. A
version with a suffix, such as `2.8.0-rc1`, goes up as a beta. `-DryRun` shows the version it picked
and the changelog it would send, and uploads nothing. CurseForge takes a few minutes to process a
file before the app offers it.

### Discord

Each release is announced in the guild Discord's `#addon-updates` channel. The post has the
version's changelog section and links to CurseForge and the GitHub release. Setting it up takes one
visit to Discord, by someone with the **Manage Webhooks** permission:

1. Create the `#addon-updates` channel. Deny **Send Messages** to @everyone so it only holds release
   posts.
2. Under **Server Settings → Integrations → Webhooks**, make a new webhook called "The Lord Nelson" for
   that channel. Give it [anchor-64.png](images/anchor-64.png) as its avatar, then copy its URL.
3. Save the URL as the repository secret `DISCORD_WEBHOOK_URL` (see below). To post from your own
   PC with `-DiscordOnly`, also put it in `.env` as `DISCORD_WEBHOOK_URL=`, or in a user environment
   variable of that name, the same way as the CurseForge token. Anyone with the URL can post to the
   channel, so never commit it. If it leaks, delete the webhook and make a new one.

The post goes after CurseForge, so the guild only hears about a version they can get: if the upload
fails, the workflow stops before posting. Prerelease versions (`2.8.0-rc1`) are never posted, and the
post never pings anyone. A release's `-DryRun` shows the text it would post.

### Publishing from GitHub

The **Publish** workflow ([publish.yml](../.github/workflows/publish.yml)) starts when a release is
published and needs two repository secrets, added once under **Settings → Secrets and variables →
Actions** on GitHub, or from the repo folder (each asks you to paste the value):

```powershell
gh secret set CURSEFORGE_API_TOKEN
gh secret set DISCORD_WEBHOOK_URL
```

A missing secret skips its step with a warning rather than failing. To retry, or to publish a version
released before the workflow existed, open **Actions → Publish → Run workflow** on GitHub, or:

```powershell
gh workflow run publish.yml -f version=2.13.0                     # CurseForge, then Discord
gh workflow run publish.yml -f version=2.13.0 -f curseforge=false   # Discord only
```

It uses the default branch's `release.ps1` and changelog with the release's own zip, so older
versions work too. A release made by editing one that already existed doesn't start it by itself;
`release.ps1` says so.

**Choosing the version.** Follow [semantic versioning](https://semver.org/). The addon's contract is
its **sync protocol** (the `TLN` prefix, message kinds, collection wire codes and record fields) and
its **saved variable** (`TLN_DB`). A change that stops older versions syncing with newer ones, or
loses players' saved data, is a major bump. New features are minor, and fixes are patches. See the
preface of [CHANGELOG.md](../CHANGELOG.md).

**After a release**, make sure the guild has heard: the Discord post covers it once it's set up.
Everyone should update, and officers especially, since their addons answer most catch-up requests.
