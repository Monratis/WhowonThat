<#
.SYNOPSIS
    Builds the WhoWonThat addon into a .zip ready to install in World of Warcraft.
.DESCRIPTION
    Reads the version from WhoWonThat.toc, creates the correct WhoWonThat/ folder structure
    and packs it into dist/WhoWonThat-v<version>.zip and dist/WhoWonThat.zip.
#>

param(
    [string]$OutputDir = "dist",
    [switch]$Check,
    [switch]$Strict
)

$ErrorActionPreference = "Stop"

$scriptDir = $PSScriptRoot
if (-not $scriptDir) { $scriptDir = Get-Location }

if ($Check) {
    $checkScript = Join-Path $scriptDir "check.ps1"
    if (Test-Path $checkScript) {
        & $checkScript
        if ($LASTEXITCODE -ne 0) { throw "check.ps1 failed with exit code $LASTEXITCODE" }
    }
}

$tocPath = Join-Path $scriptDir "WhoWonThat.toc"
if (-not (Test-Path $tocPath)) { throw "Missing WhoWonThat.toc at $tocPath" }

$match = Select-String -Path $tocPath -Pattern '^## Version:\s*(.+)$' | Select-Object -First 1
if (-not ($match -and $match.Matches.Groups.Count -gt 1)) {
    throw "Missing '## Version:' in WhoWonThat.toc"
}
$version = $match.Matches.Groups[1].Value.Trim()

$changelogPath = Join-Path $scriptDir "CHANGELOG.md"
if (Test-Path $changelogPath) {
    $hasChangelogSection = Select-String -Path $changelogPath -Pattern ("^## " + [regex]::Escape($version) + "(\s|$)") -Quiet
    if (-not $hasChangelogSection) {
        if ($Strict) {
            throw "CHANGELOG.md is missing a '## $version' section matching WhoWonThat.toc"
        }
        Write-Warning "CHANGELOG.md does not yet have a '## $version' section."
    }
}

$addonName = "WhoWonThat"
$outDir = Join-Path $scriptDir $OutputDir
$stageDir = Join-Path $outDir $addonName
$versionZip = Join-Path $outDir "$addonName-v$version.zip"
$latestZip = Join-Path $outDir "$addonName.zip"

Write-Host "Building addon $addonName (version $version)..." -ForegroundColor Cyan

# Prepare the output folder
if (Test-Path $stageDir) {
    Remove-Item -Recurse -Force $stageDir
}
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null

# Copy the addon files
$filesToInclude = @(
    "WhoWonThat.toc",
    "README.md",
    "LICENSE",
    "CHANGELOG.md",
    "icon.tga",
    "emblem.tga"
)

foreach ($file in $filesToInclude) {
    $src = Join-Path $scriptDir $file
    if (Test-Path $src) {
        Copy-Item -Path $src -Destination $stageDir
        Write-Host "  + $file" -ForegroundColor Gray
    }
}

# Validate every non-comment entry listed in the .toc and copy .lua files
$tocEntries = Get-Content $tocPath |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ -ne "" -and -not $_.StartsWith("#") }

foreach ($entry in $tocEntries) {
    $src = Join-Path $scriptDir $entry
    if (-not (Test-Path $src)) { throw "Listed in WhoWonThat.toc but missing: $entry" }
    if ($entry -match '\.lua$') {
        $dest = Join-Path $stageDir $entry
        New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
        Copy-Item -Path $src -Destination $dest
        Write-Host "  + $entry" -ForegroundColor Gray
    }
}

# Embedded libraries (the .toc lists them through an .xml, so copy the whole folder)
$libsSrc = Join-Path $scriptDir "src\libs"
if (Test-Path $libsSrc) {
    Copy-Item -Path $libsSrc -Destination (Join-Path $stageDir "src") -Recurse -Force
    Write-Host "  + src\libs" -ForegroundColor Gray
}

# Pictures the addon ships itself (dungeons the game has no picture of)
$mediaSrc = Join-Path $scriptDir "media"
if (Test-Path $mediaSrc) {
    Copy-Item -Path $mediaSrc -Destination $stageDir -Recurse -Force
    Write-Host "  + media" -ForegroundColor Gray
}

# Remove old archives
if (Test-Path $versionZip) { Remove-Item -Force $versionZip }
if (Test-Path $latestZip) { Remove-Item -Force $latestZip }

# Create the ZIP with WhoWonThat/ as the root folder
Compress-Archive -Path $stageDir -DestinationPath $versionZip -CompressionLevel Optimal
Copy-Item -Path $versionZip -Destination $latestZip -Force

# Verify every .toc entry exists inside the resulting archive
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($versionZip)
try {
    $zipNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($z in $zip.Entries) {
        $null = $zipNames.Add(($z.FullName -replace '\\', '/'))
    }
    if (-not $zipNames.Contains("$addonName/WhoWonThat.toc")) {
        throw "Archive verification failed: missing $addonName/WhoWonThat.toc"
    }
    foreach ($entry in $tocEntries) {
        $expected = "$addonName/$($entry -replace '\\', '/')"
        if (-not $zipNames.Contains($expected)) {
            throw "Archive verification failed: missing $expected"
        }
    }
} finally {
    $zip.Dispose()
}

# Clean up the staging folder
Remove-Item -Recurse -Force $stageDir

Write-Host "`nDone! Created archives for WoW Forever ($($zipNames.Count) entries):" -ForegroundColor Green
Write-Host "  - $versionZip" -ForegroundColor Yellow
Write-Host "  - $latestZip" -ForegroundColor Yellow
Write-Host "`nTo install: extract the ZIP directly into:" -ForegroundColor Gray
Write-Host "  <WoW Forever folder>\Interface\AddOns\`n" -ForegroundColor Gray
