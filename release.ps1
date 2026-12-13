<#
.SYNOPSIS
    Cuts a release of The Lord Nelson guild addon: checks, version, changelog, zip, tag, GitHub release,
    CurseForge upload.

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
      8. Uploads the zip to CurseForge for WoW Forever, with the release notes as its changelog.
         Needs CURSEFORGE_API_TOKEN (an environment variable, or a line in .env) and
         "## X-Curse-Project-ID:" in the TOC; without them this step is skipped with a warning.
      9. Posts the version's changelog to the guild Discord's #addon-updates channel through a
         webhook. Needs DISCORD_WEBHOOK_URL (an environment variable, or a line in .env); without it
         this step is skipped with a warning. Prerelease versions are never posted, and the post
         never pings anyone.

.EXAMPLE
    .\release.ps1 -Version 2.4.0 -DryRun
    Rehearses everything and writes nothing.

.EXAMPLE
    .\release.ps1 -Version 2.4.0
    Cuts the release for real.

.EXAMPLE
    .\release.ps1 -Version 2.4.0 -ReleaseNotesOnly
    Regenerates and republishes the notes for an existing release.

.EXAMPLE
    .\release.ps1 -Version 2.4.0 -CurseForgeOnly
    Uploads an existing release's zip from dist\ to CurseForge, for when that step failed.

.EXAMPLE
    .\release.ps1 -Version 2.4.0 -DiscordOnly
    Posts an existing release to the guild Discord, for when that step failed.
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
    [switch]$NoCurseForge,
    [switch]$CurseForgeOnly,
    [string]$CurseGameVersion = "",
    [switch]$NoDiscord,
    [switch]$DiscordOnly,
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

# --- CurseForge -------------------------------------------------------------------------
# The token comes from the CURSEFORGE_API_TOKEN environment variable, or failing that from .env
# (which git ignores; see .env.example), and is never printed. The project id comes from the TOC's
# "## X-Curse-Project-ID:" line.

$CurseApi = "https://wow.curseforge.com/api"

function Get-DotEnvValue {
    # Reads NAME=value from .env. Blank lines and # comments are skipped, and quotes around the
    # value are dropped. Returns "" if there's no file or no such line.
    param([string]$Name)
    if (-not (Test-Path ".env")) { return "" }
    foreach ($line in (Read-FileUtf8 ".env") -split "`r?`n") {
        if ($line -match "^\s*$([regex]::Escape($Name))\s*=\s*(.*?)\s*$") {
            return ($matches[1] -replace '^"(.*)"$', '$1' -replace "^'(.*)'$", '$1')
        }
    }
    return ""
}

function Get-CurseProjectId {
    $toc = Read-FileUtf8 "TheLordNelson/TheLordNelson.toc"
    if ($toc -match '(?m)^## X-Curse-Project-ID:\s*(\d+)') { return $matches[1] }
    return ""
}

function Get-CurseGameVersion {
    # Finds the WoW Forever game version on CurseForge: the one named -CurseGameVersion if given,
    # otherwise the newest. Returns an object with id and name.
    param([string]$Token, [string]$WantName)
    $headers = @{ "X-Api-Token" = $Token }
    # Invoke-RestMethod passes a JSON list down the pipeline as one object, so store each response
    # before filtering it.
    $types = Invoke-RestMethod -Uri "$CurseApi/game/version-types" -Headers $headers -ErrorAction Stop
    $types = @($types)
    $forever = @($types | Where-Object { "$($_.name) $($_.slug)" -match 'forever' })
    if ($forever.Count -ne 1) {
        throw "Couldn't pick out WoW Forever from CurseForge's game version types ($($types.name -join ', '))."
    }
    $all = Invoke-RestMethod -Uri "$CurseApi/game/versions" -Headers $headers -ErrorAction Stop
    $versions = @(@($all) | Where-Object { $_.gameVersionTypeID -eq $forever[0].id })
    if ($WantName) {
        $pick = @($versions | Where-Object { $_.name -eq $WantName })
        if ($pick.Count -eq 0) { throw "CurseForge has no WoW Forever version called $WantName ($($versions.name -join ', '))." }
        return $pick[0]
    }
    if ($versions.Count -eq 0) { throw "CurseForge lists no WoW Forever game versions." }
    # newest first: by version number where the name parses, then by id
    return $versions | Sort-Object -Descending -Property @(
        @{ Expression = { $v = $null; if ([version]::TryParse($_.name, [ref]$v)) { $v } else { [version]"0.0" } } },
        @{ Expression = { [int]$_.id } }) | Select-Object -First 1
}

function Publish-CurseForge {
    # Uploads the zip with this version's CHANGELOG section as its changelog. (The GitHub notes talk
    # about checksums and assets, which don't apply there.) In a dry run it shows what it would send.
    # Throws on failure.
    param([string]$Token, [string]$ProjectId, [string]$TargetVersion, [string]$ChangelogText)
    $zip = "dist/TheLordNelson-$TargetVersion.zip"
    if (-not $DryRun -and -not (Test-Path $zip)) { throw "Expected build output not found: $zip" }
    $gameVersion = Get-CurseGameVersion -Token $Token -WantName $CurseGameVersion
    Write-Note "Project $ProjectId, game version WoW Forever $($gameVersion.name) (id $($gameVersion.id))."

    $section = (Get-ChangelogVersionSectionLines -Text $ChangelogText -TargetVersion $TargetVersion) -join "`n"
    $changelog = "## The Lord Nelson $TargetVersion`n`n$($section.Trim())`n`n" +
        "Full history: https://github.com/$resolvedRepoSlug/blob/main/CHANGELOG.md"
    $metadata = [ordered]@{
        changelog     = $changelog
        changelogType = "markdown"
        displayName   = "The Lord Nelson $TargetVersion"
        gameVersions  = @([int]$gameVersion.id)
        releaseType   = if ($TargetVersion -match '-') { "beta" } else { "release" }
    }
    if ($DryRun) {
        Write-Host "[dry-run] Would upload $zip to CurseForge as '$($metadata.displayName)' ($($metadata.releaseType)), with this changelog:" -ForegroundColor Yellow
        ($changelog -split "`n") | ForEach-Object { Write-Note $_ }
        return
    }

    # The metadata goes through a file so its quotes survive the trip to curl on any PowerShell.
    $metaPath = Join-Path ([System.IO.Path]::GetTempPath()) "tln_curseforge_$TargetVersion.json"
    [System.IO.File]::WriteAllText($metaPath, ($metadata | ConvertTo-Json -Compress -Depth 4), [System.Text.UTF8Encoding]::new($false))
    $ErrorActionPreference = 'Continue'
    $response = & curl.exe -sS --fail-with-body -H "X-Api-Token: $Token" `
        -F "metadata=<$metaPath" -F "file=@$zip" "$CurseApi/projects/$ProjectId/upload-file" 2>&1
    $code = $LASTEXITCODE
    Remove-Item $metaPath -ErrorAction SilentlyContinue
    if ($code -ne 0) { throw "CurseForge upload failed: $response" }
    $fileId = try { ($response | Out-String | ConvertFrom-Json).id } catch { $null }
    Write-Note "Uploaded to CurseForge$(if ($fileId) { " as file $fileId" }). It shows once CurseForge has processed it."
}

# --- Discord ----------------------------------------------------------------------------
# The webhook URL comes from DISCORD_WEBHOOK_URL (an environment variable, or a line in .env). Anyone
# with it can post to the channel, so it's never printed. This file stays ASCII (Windows PowerShell
# reads it as ANSI), so the ellipsis and middle dot are built from their code points.

$CurseProjectUrl = "https://www.curseforge.com/wow/addons/the-lord-nelson"
$DiscordLimit = 4096   # the most an embed's description can hold

function Test-DiscordWebhook {
    param([string]$Url)
    return [bool]($Url -match '^https://(?:[a-z]+\.)?discord(?:app)?\.com/api/webhooks/\d+/[\w-]+/?$')
}

function Format-DiscordNotes {
    # Turns a CHANGELOG section into an embed description. "### Added" headings become bold, blank lines
    # go, wrapped lines join their bullet, and relative links (broken outside the repo) become plain
    # text. It ends with where to get the release, and is cut at a line to fit Discord's limit.
    param([string[]]$SectionLines, [string]$ReleaseUrl, [bool]$HaveCurse)
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $SectionLines) {
        if (-not $line.Trim()) { continue }
        $line = [regex]::Replace($line, '\[([^\]]+)\]\((?!https?://)[^)\s]*\)', '$1')
        if ($line -match '^###\s+(.+)$') {
            if ($lines.Count -gt 0) { $lines.Add("") }
            $lines.Add("**$($matches[1].Trim())**"); continue
        }
        if ($line -match '^\s+\S' -and $line -notmatch '^\s+[-*]\s' -and $lines.Count -gt 0 -and $lines[$lines.Count - 1]) {
            $lines[$lines.Count - 1] += " " + $line.Trim(); continue
        }
        $lines.Add($line.TrimEnd())
    }

    $dot = [char]0x00B7
    $footer = if ($HaveCurse) { "`n`n**Get it:** [CurseForge]($CurseProjectUrl) $dot [GitHub]($ReleaseUrl)" }
              else { "`n`n**Get it:** [GitHub]($ReleaseUrl)" }
    $body = ($lines -join "`n").Trim()
    if ($body.Length + $footer.Length -gt $DiscordLimit) {
        $more = "`n`n$([char]0x2026)and more in the [full notes]($ReleaseUrl)."
        while ($lines.Count -gt 0 -and (($lines -join "`n").Trim().Length + $more.Length + $footer.Length) -gt $DiscordLimit) {
            $lines.RemoveAt($lines.Count - 1)
        }
        $body = ($lines -join "`n").Trim() + $more
    }
    return $body + $footer
}

function Publish-Discord {
    # Posts one embed with this version's CHANGELOG section. allowed_mentions is empty, so nothing in
    # a changelog can ping anyone. In a dry run it shows what it would post. Throws on failure.
    param([string]$Url, [string]$TargetVersion, [string]$ChangelogText, [bool]$HaveCurse)
    $releaseUrl = "https://github.com/$resolvedRepoSlug/releases/tag/v$TargetVersion"
    $section = Get-ChangelogVersionSectionLines -Text $ChangelogText -TargetVersion $TargetVersion
    $embed = [ordered]@{
        title       = "The Lord Nelson $TargetVersion"
        url         = $releaseUrl
        color       = 0x32A0B1
        description = Format-DiscordNotes -SectionLines $section -ReleaseUrl $releaseUrl -HaveCurse $HaveCurse
    }
    $payload = [ordered]@{
        username         = "The Lord Nelson"
        allowed_mentions = @{ parse = @() }
        embeds           = @($embed)
    }
    if ($DryRun) {
        Write-Host "[dry-run] Would post '$($embed.title)' to Discord ($($embed.description.Length) of $DiscordLimit characters):" -ForegroundColor Yellow
        ($embed.description -split "`n") | ForEach-Object { Write-Note $_ }
        return
    }

    # Sent as UTF-8 bytes: Windows PowerShell would otherwise mangle anything outside ASCII.
    $bytes = [System.Text.Encoding]::UTF8.GetBytes(($payload | ConvertTo-Json -Depth 6 -Compress))
    try {
        $null = Invoke-RestMethod -Method Post -Uri "$($Url.TrimEnd('/'))?wait=true" -Body $bytes `
            -ContentType "application/json; charset=utf-8" -ErrorAction Stop
    } catch {
        # Discord explains a refusal in JSON. Anything else (a web filter's block page, say) is
        # summed up in one line rather than dumped whole.
        $status = try { [int]$_.Exception.Response.StatusCode } catch { 0 }
        $body = if ($_.ErrorDetails -and $_.ErrorDetails.Message) { "$($_.ErrorDetails.Message)" } else { "" }
        $json = try { $body | ConvertFrom-Json -ErrorAction Stop } catch { $null }
        $why = if ($json -and $json.message) { "Discord said: $($json.message)" }
               elseif ($body) { "something on this network answered instead of Discord$(if ($status) { " (HTTP $status)" }), probably a web filter. Try another network" }
               else { $_.Exception.Message }
        throw "Discord post failed: $($why.Replace($Url, '<webhook>'))."
    }
    Write-Note "Posted to Discord."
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

$curseToken = "$env:CURSEFORGE_API_TOKEN".Trim()
if (-not $curseToken) { $curseToken = (Get-DotEnvValue "CURSEFORGE_API_TOKEN").Trim() }
$curseProject = Get-CurseProjectId
$curseMissing = @()
if (-not $curseToken) { $curseMissing += "CURSEFORGE_API_TOKEN (an environment variable or a line in .env)" }
if (-not $curseProject) { $curseMissing += "'## X-Curse-Project-ID:' in the TOC" }

$discordUrl = "$env:DISCORD_WEBHOOK_URL".Trim()
if (-not $discordUrl) { $discordUrl = (Get-DotEnvValue "DISCORD_WEBHOOK_URL").Trim() }
$discordProblem = if (-not $discordUrl) { "it needs DISCORD_WEBHOOK_URL (an environment variable or a line in .env)" }
    elseif (-not (Test-DiscordWebhook $discordUrl)) { "DISCORD_WEBHOOK_URL doesn't look like a Discord webhook URL" }
    else { "" }
$isPrerelease = $targetVersion -match '-'

if ($DiscordOnly) {
    # Post an existing release to Discord, nothing else: for when that step failed.
    if ($isPrerelease) { throw "$targetVersion is a prerelease, and those aren't posted to Discord." }
    if ($discordProblem) {
        if (-not $DryRun) { throw "Can't post to Discord: $discordProblem." }
        Write-Warn "A real run would stop here: $discordProblem."
    }
    if (-not (Invoke-Quiet { git tag --list $tag })) { Write-Warn "There's no $tag tag here, so the post's release link may not work." }
    Invoke-Step "Posting to Discord"
    Publish-Discord -Url $discordUrl -TargetVersion $targetVersion -ChangelogText (Read-FileUtf8 "CHANGELOG.md") `
        -HaveCurse ([bool]$curseProject)
    Write-Host ""
    if ($DryRun) { Write-Host "Dry run complete for $tag - nothing was posted." -ForegroundColor Green }
    else { Write-Host "Posted $tag to Discord." -ForegroundColor Green }
    exit 0
}

if ($CurseForgeOnly) {
    # Upload an existing release's zip, nothing else: for when the CurseForge step failed.
    if ($curseMissing.Count -gt 0) { throw "Can't upload to CurseForge without $($curseMissing -join ' and ')." }
    if (-not (Invoke-Quiet { git tag --list $tag })) { Write-Warn "There's no $tag tag here. Uploading the zip anyway." }
    Invoke-Step "Uploading to CurseForge"
    Publish-CurseForge -Token $curseToken -ProjectId $curseProject -TargetVersion $targetVersion `
        -ChangelogText (Read-FileUtf8 "CHANGELOG.md")
    Write-Host ""; Write-Host "CurseForge upload done for $tag." -ForegroundColor Green
    exit 0
}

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

if ($NoCurseForge) {
    Write-Warn "CurseForge upload skipped (-NoCurseForge)."
} elseif ($curseMissing.Count -gt 0) {
    Write-Warn "CurseForge upload skipped: it needs $($curseMissing -join ' and '). See docs\building.md."
} else {
    Invoke-Step "Uploading to CurseForge"
    try {
        Publish-CurseForge -Token $curseToken -ProjectId $curseProject -TargetVersion $targetVersion `
            -ChangelogText $newChangelogText
    } catch {
        Write-Warn "$($_.Exception.Message)"
        if ($DryRun) { Write-Warn "The real release would stop here, after GitHub." }
        else {
            Write-Warn "Everything else is released. Retry with: .\release.ps1 -Version $targetVersion -CurseForgeOnly"
            if (-not $NoDiscord -and -not $isPrerelease) { Write-Warn "then announce it with: .\release.ps1 -Version $targetVersion -DiscordOnly" }
        }
        exit 1
    }
}

# Last, so the guild only hears about a version once CurseForge has it.
if ($NoDiscord) {
    Write-Warn "Discord post skipped (-NoDiscord)."
} elseif ($isPrerelease) {
    Write-Note "Discord post skipped for a prerelease."
} elseif ($discordProblem) {
    Write-Warn "Discord post skipped: $discordProblem. See docs\building.md."
} else {
    Invoke-Step "Posting to Discord"
    try {
        Publish-Discord -Url $discordUrl -TargetVersion $targetVersion -ChangelogText $newChangelogText `
            -HaveCurse ([bool]$curseProject)
    } catch {
        Write-Warn "$($_.Exception.Message)"
        if (-not $DryRun) { Write-Warn "Everything else is released. Retry with: .\release.ps1 -Version $targetVersion -DiscordOnly" }
        exit 1
    }
}

Write-Host ""
if ($DryRun) { Write-Host "Dry run complete for $tag - nothing was written, built, committed or published." -ForegroundColor Green }
else { Write-Host "Release complete: $tag" -ForegroundColor Green }

exit 0
