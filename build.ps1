<#
.SYNOPSIS
    Packages the addon into dist\ as a zip that players extract into Interface\AddOns.

.DESCRIPTION
    Reads VERSION, checks the TOC says the same version, then writes:
      dist\TheLordNelson-<version>.zip          the TheLordNelson folder, ready to extract
      dist\TheLordNelson-<version>.zip.sha256   its SHA-256 checksum

    Zip entries always use forward slashes, so the zip extracts correctly everywhere (Windows
    PowerShell 5.1's Compress-Archive writes backslashes, which some tools mishandle).
    Runs in Windows PowerShell 5.1 and PowerShell 7, on Windows or Linux.
#>
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$version = ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'VERSION'))).Trim()
$addon = Join-Path $PSScriptRoot 'TheLordNelson'
$toc = [IO.File]::ReadAllText((Join-Path $addon 'TheLordNelson.toc'))
$m = [regex]::Match($toc, '(?m)^## Version:\s*(\S+)')
if (-not $m.Success) { throw 'TheLordNelson.toc has no "## Version:" line.' }
if ($m.Groups[1].Value -ne $version) {
    throw "VERSION says $version but TheLordNelson.toc says $($m.Groups[1].Value). Run release.ps1, or fix one of them."
}

$dist = Join-Path $PSScriptRoot 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$zipName = "TheLordNelson-$version.zip"
$zipPath = Join-Path $dist $zipName
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$files = Get-ChildItem -Path $addon -Recurse -File | Sort-Object FullName
$stream = [IO.File]::Open($zipPath, [IO.FileMode]::CreateNew)
try {
    $zip = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($addon.Length).TrimStart('\', '/') -replace '\\', '/'
            $entryName = "TheLordNelson/$rel"
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $entryName,
                [System.IO.Compression.CompressionLevel]::Optimal)
        }
    } finally { $zip.Dispose() }
} finally { $stream.Dispose() }

$hash = (Get-FileHash -Path $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$zipPath.sha256", "$hash  $zipName`n", [Text.UTF8Encoding]::new($false))

Write-Host "Built dist/$zipName ($($files.Count) files)" -ForegroundColor Green
Write-Host "SHA-256 $hash" -ForegroundColor DarkGray
