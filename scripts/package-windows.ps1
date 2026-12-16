param([string]$Stage = 'build/windows/stage',
      [string]$OutputDirectory = 'build/windows')
$ErrorActionPreference = 'Stop'
$version = (Get-Content (Join-Path $PSScriptRoot '../VERSION') -Raw).Trim()
$base = "$version-windows-amd64"
$folder = Join-Path $OutputDirectory $base
New-Item -Force -ItemType Directory "$folder/bin" | Out-Null
Copy-Item "$Stage/bin/*" "$folder/bin/" -Exclude cclsh-user-path.exe
Copy-Item -Recurse "$Stage/licenses" $folder -Force
# Include only repository files, never a developer's sandbox or results.
$root = Split-Path $PSScriptRoot -Parent
$files = @(git -C $root ls-files -- Lean demanding)
if ($LASTEXITCODE -ne 0 -or $files.Count -eq 0) {
  throw 'Could not enumerate the bundled Lean and demanding folders'
}
foreach ($relative in $files) {
  $destination = Join-Path $folder $relative
  New-Item -Force -ItemType Directory (Split-Path $destination -Parent) | Out-Null
  Copy-Item -LiteralPath (Join-Path $root $relative) -Destination $destination -Force
}

Set-Content -Encoding ascii -LiteralPath "$folder/CCLSH.cmd" -Value @(
  '@echo off', '"%~dp0bin\cclsh.exe" %*', 'exit /b %errorlevel%'
)
$text = @"
CCLSH $version - Windows x86-64 portable

1. Extract the whole ZIP into a folder you want to keep, such as
   Documents/CCLSH. Never run CCLSH from inside the ZIP.
2. Open the extracted folder, then bin, and double-click cclsh.exe.
3. To create a desktop icon, right-click that cclsh.exe and choose
   Show more options > Send to > Desktop (create shortcut).
   Windows creates the icon immediately, without asking for a name.
4. From now on, use that desktop icon. Keep the extracted folder in place.

If Windows warns about a downloaded file, open that file's Properties
and select Unblock if shown. No administrator access is needed.

The Lean folder contains proofs and examples; demanding contains the
human tests. Each folder has a README.md with its instructions.
Lean itself is installed separately. SBCL and basic Windows file
utilities are already included.

For updates, close CCLSH, extract the new version, and create a new icon
from its bin/cclsh.exe. Old icons may still open an older installation.
Your ~/.cclshrc stays in your home folder, outside the application folder.

Wine on Linux: extract under your Linux home, open a terminal in the
folder containing CCLSH.cmd and run: wine cmd /c CCLSH.cmd
Wine basic mode has prompt colours but no live completion.

Native Windows TAB completion supports relative and absolute paths,
spaces, hidden folders and completion after cd. Prefer forward slashes
in shell paths. Windows Terminal tab commands are (tab), (ptab),
(ntab), (xtab); wt.exe must be on PATH.

To identify the running build, enter:
(list cclsh:*cclsh-version* cclsh:*cclsh-build-commit*)
The version must be $version.

Source: https://github.com/FemtoEmacs/cclsh
"@
Set-Content -LiteralPath "$folder/README.txt" -Encoding utf8 -Value $text
$zip = Join-Path $OutputDirectory "$base-portable.zip"
Compress-Archive -Path $folder -DestinationPath $zip -Force
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
Set-Content -Encoding ascii -LiteralPath "$OutputDirectory/$base-portable.sha256" `
  -Value "$hash  $base-portable.zip"
Write-Host "Packaged $zip"
