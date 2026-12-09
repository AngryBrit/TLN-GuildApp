## The Lord Nelson guild addon {{VERSION}}

Release date: {{DATE}}

### Highlights

{{HIGHLIGHTS}}

### Fixes

{{FIXES}}

### Breaking changes

{{BREAKING}}

### Install or upgrade

1. **Download** `TheLordNelson-{{VERSION}}.zip` from the assets below.
2. **Check the download** against the attached checksum, if you like:
   ```powershell
   (Get-FileHash .\TheLordNelson-{{VERSION}}.zip -Algorithm SHA256).Hash
   ```
   Compare it with the value in `TheLordNelson-{{VERSION}}.zip.sha256`.
3. **Delete** any old `Interface\AddOns\TheLordNelson` folder. Your data is kept: it lives in the
   game's saved variables, not in the addon folder.
4. **Extract** the zip into `Interface\AddOns`, so you end up with
   `Interface\AddOns\TheLordNelson\TheLordNelson.toc`.
5. **Restart the game**, or type `/reload` if it's running. Check **The Lord Nelson** is ticked in
   **AddOns** on the character select screen.

Everyone in the guild should update. Officers especially, since their addons answer most catch-up
requests.

### Validation

{{VALIDATION}}

- Checked in the browser demo for layout and behaviour.

### Notes

- `VERSION`, the TOC and the version in **Settings** match for this release.
- Full change history lives in `CHANGELOG.md`.
- Report a suspected vulnerability privately rather than in a public issue: see `SECURITY.md`.
