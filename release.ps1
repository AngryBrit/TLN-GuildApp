<#
.SYNOPSIS
    Cuts a release of The Lord Nelson guild addon: checks, version, changelog, zip, tag, GitHub release.

.DESCRIPTION
    Follows the same release shape as the other C:\dev projects.

    What it does, in order:
      1. Checks git and npm (and gh, for the GitHub release) are present and the working tree is
         clean.
      2. Runs the test suite (npm test). A failure stops the release.
      3. Writes the version to VERSION and stamps it into TheLordNelson.toc, the fallback in
         Core\Init.lua and the demo's Settings text, so all four agree.
      4. Renames the CHANGELOG's [Unreleased] section to the new version, starts a fresh
         [Unreleased], and fixes up the compare links at the bottom.
      5. Re-runs the tests (they check the four versions match), then builds the zip with
         build.ps1 (into dist\, which git ignores).
      6. Fills RELEASE_NOTES_TEMPLATE.md from the changelog section.
      7. Commits, tags vX.Y.Z, pushes, and creates or updates the GitHub release with the zip and
         its .sha256 checksum attached.

.EXAMPLE
    .\release.ps1 -Version 2.4.0 -DryRun
    Rehearses everything and writes nothing.

.EXAMPLE
    .\release.ps1 -Version 2.4.0
    Cuts the release for real.

.EXAMPLE
    .\release.ps1 -Version 2.4.0 -ReleaseNotesOnly
    Regenerates and republishes the notes for an existing release.
#>
param(
    [string]$Version = "",
    [string]$TargetBranch = "",
    [string]$RepoSlug = "",
    [switch]$ReleaseNotesOnly,
    [switch]$AllowDirty,
    [switch]$SkipTests,
    [switch]$NoPush,
    [switch]$NoGitHub,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$ProductName = "The Lord Nelson guild addon"

# --- helpers ----------------------------------------------------------------------------

function Invoke-Step { param([string]$Message) Write-Host ""; Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-Note  { param([string]$Message) Write-Host "    $Message" -ForegroundColor DarkGray }
function Write-Warn  { param([string]$Message) Write-Host "    ! $Message" -ForegroundColor Yellow }

function Assert-Command {
    param([string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command not found on PATH: $Name"
    }
}

function Write-FileUtf8NoBom {
    param([string]$Path, [string]$Content)
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText((Resolve-Path $Path), $Content, $utf8NoBom)
}

function Read-FileUtf8 {
    param([string]$Path)
    return [System.IO.File]::ReadAllText((Resolve-Path $Path), [System.Text.UTF8Encoding]::new($false))
}

function Get-VersionFromFile {
    if (-not (Test-Path "VERSION")) { throw "Missing VERSION file at the repo root." }
    return (Read-FileUtf8 "VERSION").Trim()
}

function Test-SemVer {
    param([string]$Value)
    return [bool]([regex]::IsMatch($Value, '^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$'))
}

function Invoke-Quiet {
    # Runs a native command whose failure is expected (no tags yet, no release yet). Windows
    # PowerShell 5.1 turns native stderr into a terminating error under 'Stop', even with 2>$null.
    param([scriptblock]$Command)
    $ErrorActionPreference = 'Continue'
    $out = & $Command 2>$null
    $global:LASTEXITCODE = 0
    return $out
}

function Get-RepoSlugFromGit {
    $url = Invoke-Quiet { git remote get-url origin }
    if (-not $url) { return "" }
    $m = [regex]::Match($url.Trim(), '(?:github\.com[:/])(?<owner>[^/]+)/(?<repo>[^/.]+)')
    if (-not $m.Success) { return "" }
    return "$($m.Groups['owner'].Value)/$($m.Groups['repo'].Value)"
}

function Get-DefaultBranch {
    $current = Invoke-Quiet { git branch --show-current }
    if ($current) { return $current.Trim() }
    return "main"
}

function Get-DirtyFiles {
    $out = Invoke-Quiet { git status --porcelain }
    if (-not $out) { return @() }
    return @($out | Where-Object { $_ -and $_.Trim() })
}

function Get-LastTag {
    $tag = Invoke-Quiet { git describe --tags --abbrev=0 }
    if (-not $tag) { return "" }
    return $tag.Trim()
}

function Get-ReleaseAssets {
    param([string]$TargetVersion)
    $zip = "dist/TheLordNelson-$TargetVersion.zip"
    return @($zip, "$zip.sha256")
}

function Invoke-Tests {
    param([string]$When)
    if (-not (Test-Path "node_modules")) {
        & npm ci --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { throw "npm ci failed." }
    }
    & npm test
    if ($LASTEXITCODE -ne 0) { throw "Tests failed $When. Fix them before releasing." }
}

# --- version stamping -------------------------------------------------------------------

# Every place the version appears besides VERSION itself. tests/run.cjs checks they all agree.
$VersionStamps = @(
    @{ Path = "TheLordNelson/TheLordNelson.toc"; Pattern = '(?m)^(## Version:\s*)\S+'; Label = "TOC ## Version" },
    @{ Path = "TheLordNelson/Core/Init.lua"; Pattern = '(GetAddOnMetadata\(ADDON, "Version"\)\) or ")[^"]+'; Label = "Init.lua fallback" },
    @{ Path = "demo/index.html"; Pattern = '(Version )\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?=\.\s)'; Label = "demo Settings text" }
)

function Set-VersionStamps {
    param([string]$TargetVersion)
    foreach ($s in $VersionStamps) {
        $text = Read-FileUtf8 $s.Path
        if (-not [regex]::IsMatch($text, $s.Pattern)) { throw "Couldn't find the version in $($s.Path) ($($s.Label))." }
        $evaluator = [System.Text.RegularExpressions.MatchEvaluator] { param($m) $m.Groups[1].Value + $TargetVersion }
        $new = [regex]::new($s.Pattern).Replace($text, $evaluator, 1)
        if ($DryRun) { Write-Host "[dry-run] Would stamp $TargetVersion into $($s.Path) ($($s.Label))" -ForegroundColor Yellow }
        else { Write-FileUtf8NoBom -Path $s.Path -Content $new; Write-Note "Stamped $($s.Label)." }
    }
}

# --- changelog --------------------------------------------------------------------------

function ConvertTo-ReleasedChangelog {
    param([string]$Text, [string]$TargetVersion, [string]$ReleaseDate, [string]$ResolvedRepoSlug, [string]$PreviousVersion)

    if ($Text -match "(?m)^##\s+\[$([regex]::Escape($TargetVersion))\]") {
        throw "CHANGELOG.md already has a '## [$TargetVersion]' section. Pick another version, or remove it."
    }
    if ($Text -notmatch "(?m)^##\s+\[Unreleased\]\s*$") {
        throw "CHANGELOG.md has no '## [Unreleased]' heading to promote."
    }

    $replacement = "## [Unreleased]`n`nNothing yet.`n`n## [$TargetVersion] - $ReleaseDate"
    $updated = [regex]::Replace($Text, "(?m)^##\s+\[Unreleased\]\s*$", $replacement, 1)

    $base = "https://github.com/$ResolvedRepoSlug"
    $unreleasedRef = "[Unreleased]: $base/compare/v$TargetVersion...HEAD"
    $versionRef = if ($PreviousVersion) {
        "[$TargetVersion]: $base/compare/v$PreviousVersion...v$TargetVersion"
    } else {
        "[$TargetVersion]: $base/releases/tag/v$TargetVersion"
    }

    if ($updated -match "(?m)^\[Unreleased\]:.*$") {
        $updated = [regex]::Replace($updated, "(?m)^\[Unreleased\]:.*$", "$unreleasedRef`n$versionRef", 1)
    } else {
        $updated = $updated.TrimEnd() + "`n`n$unreleasedRef`n$versionRef`n"
    }

    if (-not $updated.EndsWith("`n")) { $updated += "`n" }
    return $updated
}

function Get-ChangelogVersionSectionLines {
    param([string]$Text, [string]$TargetVersion)
    $header = [regex]::new("^##\s+\[$([regex]::Escape($TargetVersion))\]")
    $anyVersion = [regex]::new("^##\s+\[.+\]")
    $collecting = $false
    $out = [System.Collections.Generic.List[string]]::new()
    foreach ($line in ($Text -split "`r?`n")) {
        if ($collecting) {
            if ($anyVersion.IsMatch($line)) { break }
            $out.Add($line); continue
        }
        if ($header.IsMatch($line)) { $collecting = $true }
    }
    if (-not $collecting) { throw "CHANGELOG.md has no section '## [$TargetVersion]'." }
    return $out.ToArray()
}

function Get-ChangelogSubsectionBullets {
    param([string[]]$SectionLines)
    $map = @{}
    $current = $null
    foreach ($line in $SectionLines) {
        if ($line -match "^###\s+(.+)$") {
            $current = $matches[1].Trim()
            if (-not $map.ContainsKey($current)) { $map[$current] = [System.Collections.Generic.List[string]]::new() }
            continue
        }
        if ($null -eq $current) { continue }
        if ($line -match "^-\s+(.*)$") { $map[$current].Add($matches[1].TrimEnd()); continue }
        if ($line -match "^\s+\S" -and $map[$current].Count -gt 0) {
            $last = $map[$current].Count - 1
            $map[$current][$last] = ($map[$current][$last] + " " + $line.Trim())
        }
    }
    return $map
}

function Format-BulletGroups {
    param([hashtable]$Map, [string[]]$GroupOrder)
    $sb = [System.Text.StringBuilder]::new()
    foreach ($name in $GroupOrder) {
        if (-not $Map.ContainsKey($name)) { continue }
        $list = $Map[$name]
        if ($list.Count -eq 0) { continue }
        [void]$sb.AppendLine("**$name**"); [void]$sb.AppendLine()
        foreach ($item in $list) { [void]$sb.AppendLine("- $item") }
        [void]$sb.AppendLine()
    }
    return ($sb.ToString().TrimEnd())
}

# --- release notes ----------------------------------------------------------------------

function New-ReleaseNotesFile {
    param([string]$ChangelogText, [string]$TargetVersion, [string]$ReleaseDate, [string]$Validation)

    $templatePath = "RELEASE_NOTES_TEMPLATE.md"
    if (-not (Test-Path $templatePath)) { throw "Missing template file: $templatePath" }

    $sectionLines = Get-ChangelogVersionSectionLines -Text $ChangelogText -TargetVersion $TargetVersion
    $map = Get-ChangelogSubsectionBullets -SectionLines $sectionLines

    $highlights = Format-BulletGroups -Map $map -GroupOrder @("Added", "Changed", "Deprecated", "Removed")
    if ([string]::IsNullOrWhiteSpace($highlights)) { $highlights = "- *No Added/Changed/Deprecated/Removed entries for this release.*" }

    $fixes = Format-BulletGroups -Map $map -GroupOrder @("Fixed", "Security")
    if ([string]::IsNullOrWhiteSpace($fixes)) { $fixes = "- *None.*" }

    $breaking = Format-BulletGroups -Map $map -GroupOrder @("Breaking changes", "Breaking")
    if ([string]::IsNullOrWhiteSpace($breaking)) { $breaking = "- None." }

    $template = Read-FileUtf8 $templatePath

    $known = @('{{VERSION}}', '{{DATE}}', '{{HIGHLIGHTS}}', '{{FIXES}}', '{{BREAKING}}', '{{VALIDATION}}')
    $unknown = @([regex]::Matches($template, '\{\{[A-Za-z_]+\}\}') |
        ForEach-Object { $_.Value } | Sort-Object -Unique | Where-Object { $known -notcontains $_ })
    if ($unknown.Count -gt 0) {
        throw "RELEASE_NOTES_TEMPLATE.md uses tokens this script does not substitute: $($unknown -join ', ')."
    }

    $values = @{
        'VERSION'    = $TargetVersion
        'DATE'       = $ReleaseDate
        'HIGHLIGHTS' = $highlights
        'FIXES'      = $fixes
        'BREAKING'   = $breaking
        'VALIDATION' = $Validation
    }
    $notes = [regex]::Replace($template, '\{\{(VERSION|DATE|HIGHLIGHTS|FIXES|BREAKING|VALIDATION)\}\}',
        { param($m) $values[$m.Groups[1].Value] })

    $notesPath = Join-Path ([System.IO.Path]::GetTempPath()) "tln_release_notes_$TargetVersion.md"
    [System.IO.File]::WriteAllText($notesPath, $notes, [System.Text.UTF8Encoding]::new($false))
    return $notesPath
}

function Invoke-CheckedNative {
    param([string]$Command, [string]$ErrorMessage)
    if ($DryRun) { Write-Host "[dry-run] $Command" -ForegroundColor Yellow; return }
    $ErrorActionPreference = 'Continue'   # git and gh write progress to stderr; the exit code decides
    Invoke-Expression $Command
    if ($LASTEXITCODE -ne 0) { throw $ErrorMessage }
}

# --- main ------------------------------------------------------------------------------

Assert-Command -Name git
if (-not $ReleaseNotesOnly -and -not $SkipTests) { Assert-Command -Name npm }
$haveGh = [bool](Get-Command gh -ErrorAction SilentlyContinue)
if (-not $haveGh -and -not $NoGitHub) {
    Write-Warn "gh not found - will tag and push but skip the GitHub release. Pass -NoGitHub to silence this."
    $NoGitHub = $true
}

$currentVersion = Get-VersionFromFile
$targetVersion = if ($Version) { $Version.Trim() } else { $currentVersion }
if (-not (Test-SemVer -Value $targetVersion)) {
    throw "Version must look like MAJOR.MINOR.PATCH with an optional prerelease suffix (for example 2.4.0 or 2.4.0-rc1)."
}

$resolvedRepoSlug = if ($RepoSlug) { $RepoSlug.Trim() } else { Get-RepoSlugFromGit }
if (-not $resolvedRepoSlug) { throw "Could not resolve the GitHub repo slug from origin. Pass -RepoSlug owner/repo." }
$resolvedBranch = if ($TargetBranch) { $TargetBranch.Trim() } else { Get-DefaultBranch }
$tag = "v$targetVersion"
$releaseDate = (Get-Date -Format "yyyy-MM-dd")
$title = "The Lord Nelson $tag"

Write-Host ""
Write-Host "$ProductName release" -ForegroundColor Green
Write-Note "repo     $resolvedRepoSlug (branch $resolvedBranch)"
Write-Note "version  $currentVersion -> $targetVersion  (tag $tag)"
if ($DryRun) { Write-Warn "dry run: nothing will be written, built, committed or published." }

if (-not $AllowDirty -and -not $ReleaseNotesOnly) {
    $dirty = Get-DirtyFiles
    if ($dirty.Count -gt 0) {
        throw "Working tree is dirty ($($dirty.Count) change(s)). Commit or stash first, or rerun with -AllowDirty."
    }
}

$validationLines = [System.Collections.Generic.List[string]]::new()
if (-not $ReleaseNotesOnly -and -not $SkipTests) {
    Invoke-Step "Running the tests"
    Invoke-Tests -When "before the version change"
} elseif ($SkipTests) {
    Write-Warn "Tests skipped (-SkipTests)."
    $validationLines.Add('- Tests were skipped for this release (`-SkipTests`).')
} else {
    $validationLines.Add('- Release notes refreshed only (`-ReleaseNotesOnly`).')
}

Invoke-Step "Checking what changed since the last release"
$lastTag = Get-LastTag
$previousVersion = if ($lastTag -match '^v(.+)$') { $matches[1] } else { "" }
if ($lastTag) { Write-Note "Comparing against $lastTag." }
else { Write-Warn "No tags found - this is the first release." }

Invoke-Step "Preparing version and changelog"
$changelogText = Read-FileUtf8 "CHANGELOG.md"

if ($ReleaseNotesOnly) {
    Write-Note "Release-notes-only: leaving VERSION and CHANGELOG.md alone."
    $newChangelogText = $changelogText
} else {
    $newChangelogText = ConvertTo-ReleasedChangelog -Text $changelogText -TargetVersion $targetVersion `
        -ReleaseDate $releaseDate -ResolvedRepoSlug $resolvedRepoSlug -PreviousVersion $previousVersion

    $sectionLines = Get-ChangelogVersionSectionLines -Text $newChangelogText -TargetVersion $targetVersion
    $bulletCount = @($sectionLines | Where-Object { $_ -match '^-\s+' }).Count
    if ($bulletCount -eq 0) { Write-Warn "The [Unreleased] section had no bullets - these release notes will be empty." }
    else { Write-Note "$bulletCount changelog bullet(s) promoted to $targetVersion." }

    if ($DryRun) {
        Write-Host "[dry-run] Would write VERSION = $targetVersion" -ForegroundColor Yellow
        Write-Host "[dry-run] Would promote CHANGELOG [Unreleased] -> [$targetVersion] - $releaseDate" -ForegroundColor Yellow
    } else {
        Write-FileUtf8NoBom -Path "VERSION" -Content "$targetVersion`n"
        Write-FileUtf8NoBom -Path "CHANGELOG.md" -Content $newChangelogText
        Write-Note "VERSION and CHANGELOG.md updated."
    }
    Set-VersionStamps -TargetVersion $targetVersion
}

$assets = Get-ReleaseAssets -TargetVersion $targetVersion
if (-not $ReleaseNotesOnly) {
    if ($DryRun) {
        Write-Host "[dry-run] npm test, then .\build.ps1 (would produce $($assets -join ', '))" -ForegroundColor Yellow
    } else {
        if (-not $SkipTests) {
            Invoke-Step "Re-running the tests with the new version"
            Invoke-Tests -When "after stamping the version"
            $validationLines.Add('- `npm test` passed: every Lua file parses, the TOC lists every file, the version matches everywhere, and the logic tests pass in a Lua VM with WoW API stubs.')
        }
        Invoke-Step "Building the zip"
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
        if ($LASTEXITCODE -ne 0) { throw "Build failed." }
        foreach ($asset in $assets) { if (-not (Test-Path $asset)) { throw "Expected build output not found: $asset" } }
        $validationLines.Add("- Zip built from the tagged source; SHA-256 checksum attached.")
    }
}

Invoke-Step "Generating release notes from CHANGELOG"
$notesPath = New-ReleaseNotesFile -ChangelogText $newChangelogText -TargetVersion $targetVersion `
    -ReleaseDate $releaseDate -Validation ($validationLines -join "`n")
Write-Host "Release notes: $notesPath"

if ($ReleaseNotesOnly) {
    if ($NoGitHub) { Write-Warn "-NoGitHub set; notes written to $notesPath but not published."; exit 0 }
    Invoke-Step "Updating release notes only"
    Invoke-CheckedNative -Command "gh release edit `"$tag`" --repo `"$resolvedRepoSlug`" --title `"$title`" --notes-file `"$notesPath`" --latest" -ErrorMessage "Failed to update GitHub release notes."
    Write-Host ""; Write-Host "Release notes updated for $tag." -ForegroundColor Green
    exit 0
}

Invoke-Step "Creating commit and tag"
# From here every native call checks its own exit code and throws, so stderr progress output from
# git and gh mustn't be treated as a failure (Windows PowerShell 5.1 would, under 'Stop').
$ErrorActionPreference = "Continue"
$existingTag = Invoke-Quiet { git tag --list $tag }
if ($existingTag) { throw "Tag already exists: $tag" }

Invoke-CheckedNative -Command "git add -A" -ErrorMessage "git add failed."
if ($DryRun) {
    Write-Host "[dry-run] Would commit: Release $targetVersion" -ForegroundColor Yellow
} else {
    git diff --cached --quiet
    if ($LASTEXITCODE -eq 0) { Write-Note "Nothing staged; releasing current HEAD." }
    else {
        git commit -m "Release $targetVersion"
        if ($LASTEXITCODE -ne 0) { throw "git commit failed." }
    }
}
Invoke-CheckedNative -Command "git tag -a $tag -m `"The Lord Nelson $targetVersion`"" -ErrorMessage "Failed to create tag."

if (-not $NoPush) {
    Invoke-Step "Pushing branch and tag"
    Invoke-CheckedNative -Command "git push origin HEAD" -ErrorMessage "Failed to push branch."
    Invoke-CheckedNative -Command "git push origin $tag" -ErrorMessage "Failed to push tag."
} else {
    Write-Warn "Push skipped (-NoPush). The tag exists locally only."
}

if (-not $NoGitHub) {
    Invoke-Step "Publishing GitHub release"
    $assetArgs = ($assets | ForEach-Object { "`"$_`"" }) -join ' '
    $existingRelease = Invoke-Quiet { gh release view $tag --repo $resolvedRepoSlug --json tagName --jq .tagName }
    if ("$existingRelease".Trim() -eq $tag) {
        Invoke-CheckedNative -Command "gh release upload `"$tag`" $assetArgs --repo `"$resolvedRepoSlug`" --clobber" -ErrorMessage "Failed to upload release assets."
        Invoke-CheckedNative -Command "gh release edit `"$tag`" --repo `"$resolvedRepoSlug`" --title `"$title`" --notes-file `"$notesPath`" --latest" -ErrorMessage "Failed to update existing GitHub release."
    } else {
        Invoke-CheckedNative -Command "gh release create `"$tag`" $assetArgs --repo `"$resolvedRepoSlug`" --title `"$title`" --notes-file `"$notesPath`" --target `"$resolvedBranch`" --latest" -ErrorMessage "Failed to create GitHub release."
    }
} else {
    Write-Warn "GitHub release skipped. The tag is pushed; attach the files in dist\ to a release by hand if you want one."
}

Write-Host ""
if ($DryRun) { Write-Host "Dry run complete for $tag - nothing was written, built, committed or published." -ForegroundColor Green }
else { Write-Host "Release complete: $tag" -ForegroundColor Green }

exit 0
