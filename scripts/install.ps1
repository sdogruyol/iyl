# Installs an iyl release on Windows:
#
#   irm https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.ps1 | iex
#
# One exe, no runtime, no admin rights: it lands in
# %LOCALAPPDATA%\Programs\iyl\bin, and that folder is added to your user PATH.
#
#   -Version X.Y.Z   $env:IYL_VERSION      a release to pin; default is the latest
#   -InstallDir DIR  $env:IYL_INSTALL_DIR  where to put it
#   -NoPathUpdate                          leave the user PATH alone
#                    $env:IYL_RELEASE_URL  where the release's files are, default
#                                          the GitHub release; an https:// URL or a
#                                          local directory (how CI installs a build
#                                          before it is released)
#
# Pinned, from a pipe:
#   $env:IYL_VERSION = "1.0.0"; irm https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.ps1 | iex
#
# The latest release is found by following GitHub's /releases/latest redirect,
# not the API: no token, no rate limit. The exe is checked against the
# SHA256SUMS the release publishes beside it before it is put anywhere, and a
# SHA256SUMS that cannot be fetched stops the install.

#Requires -Version 5.1
param(
    [string] $Version = "",
    [string] $InstallDir = "",
    [switch] $NoPathUpdate
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # Invoke-WebRequest is many times slower with its progress bar
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$repo = "sdogruyol/iyl"
if (-not $Version -and $env:IYL_VERSION) { $Version = $env:IYL_VERSION }
if (-not $InstallDir -and $env:IYL_INSTALL_DIR) { $InstallDir = $env:IYL_INSTALL_DIR }
if (-not $InstallDir) { $InstallDir = Join-Path $env:LOCALAPPDATA "Programs\iyl\bin" }

if (-not [Environment]::Is64BitOperatingSystem) {
    throw "install.ps1: releases ship a 64-bit Windows binary only"
}

if (-not $Version) {
    $request = [Net.WebRequest]::Create("https://github.com/$repo/releases/latest")
    $request.Method = "HEAD"
    $response = $request.GetResponse()
    try { $final = $response.ResponseUri.AbsoluteUri } finally { $response.Close() }
    if ($final -notmatch '/tag/v(.+)$') {
        throw "install.ps1: unexpected redirect for the latest release: $final (does $repo have a release yet?)"
    }
    $Version = $Matches[1]
}
$Version = $Version.TrimStart("v")

$asset = "iyl-windows-x86_64.exe"
$base = if ($env:IYL_RELEASE_URL) { $env:IYL_RELEASE_URL } else { "https://github.com/$repo/releases/download/v$Version" }
$local = $false
if ($base -match '^file:///?(.*)$') { $base = $Matches[1]; $local = $true }
elseif ($base -notmatch '^https://') {
    if (Test-Path -LiteralPath $base -PathType Container) { $local = $true }
    else { throw "install.ps1: IYL_RELEASE_URL is $base; it has to be an https:// URL or a directory" }
}

function Get-ReleaseFile([string] $Name, [string] $Out) {
    if ($local) { Copy-Item -LiteralPath (Join-Path $base $Name) -Destination $Out }
    else { Invoke-WebRequest -Uri "$base/$Name" -OutFile $Out -UseBasicParsing }
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("iyl-install-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host "iyl $Version for $asset"
    try { Get-ReleaseFile $asset (Join-Path $tmp $asset) }
    catch { throw "install.ps1: download failed: $base/$asset" }
    try { Get-ReleaseFile "SHA256SUMS" (Join-Path $tmp "SHA256SUMS") }
    catch { throw "install.ps1: could not fetch $base/SHA256SUMS, and an unverified binary is not installed. Nothing was installed." }

    $expected = $null
    foreach ($line in Get-Content (Join-Path $tmp "SHA256SUMS")) {
        $parts = $line.Trim() -split '\s+', 2
        if ($parts.Count -eq 2 -and $parts[1].TrimStart("*") -eq $asset) { $expected = $parts[0].ToLower(); break }
    }
    if (-not $expected) { throw "install.ps1: the release's SHA256SUMS has no line for $asset" }
    $actual = (Get-FileHash -Algorithm SHA256 (Join-Path $tmp $asset)).Hash.ToLower()
    if ($actual -ne $expected) {
        throw "install.ps1: $asset does not match the release's SHA256SUMS: expected $expected, got $actual. Nothing was installed."
    }
    Write-Host "verified: sha256 $actual"

    & (Join-Path $tmp $asset) --version *> $null
    if ($LASTEXITCODE -ne 0) { throw "install.ps1: the downloaded binary does not start on this machine" }

    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    $dest = Join-Path $InstallDir "iyl.exe"
    # A running iyl.exe cannot be overwritten, but it can be renamed away.
    if (Test-Path -LiteralPath $dest) {
        $old = "$dest.old"
        Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
        Move-Item -LiteralPath $dest -Destination $old -Force
    }
    Move-Item -LiteralPath (Join-Path $tmp $asset) -Destination $dest -Force
    Remove-Item -LiteralPath "$dest.old" -Force -ErrorAction SilentlyContinue

    Write-Host "installed $dest ($(& $dest --version))"

    if ($env:GITHUB_PATH) {
        Add-Content -LiteralPath $env:GITHUB_PATH -Value $InstallDir
        Write-Host "added $InstallDir to GITHUB_PATH"
    }
    $onPath = ($env:Path -split ';') -contains $InstallDir
    if (-not $onPath) {
        if (-not $NoPathUpdate) {
            $user = [Environment]::GetEnvironmentVariable("Path", "User")
            if (-not (($user -split ';') -contains $InstallDir)) {
                [Environment]::SetEnvironmentVariable("Path", ($InstallDir + ";" + $user).TrimEnd(";"), "User")
            }
            $env:Path = "$InstallDir;$env:Path"
            Write-Host "added $InstallDir to your user PATH (new terminals pick it up)"
        } else {
            Write-Host "note: add $InstallDir to PATH"
        }
    }
    Write-Host "try: iyl http://localhost:3000 -d 10s"
}
finally {
    Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
}
