param([string]$Stage = 'build/windows/stage',
      [string]$OutputDirectory = 'build/windows')
$ErrorActionPreference = 'Stop'
$version = (Get-Content (Join-Path $PSScriptRoot '../VERSION') -Raw).Trim()
$base = "$version-windows-amd64"
$folder = Join-Path $OutputDirectory $base
New-Item -Force -ItemType Directory "$folder/bin" | Out-Null
Copy-Item "$Stage/bin/cclsh.exe", "$Stage/bin/libcolorlisp-tree-sitter.so" "$folder/bin/"
Copy-Item -Recurse "$Stage/licenses" $folder -Force
Set-Content -Encoding ascii -LiteralPath "$folder/CCLSH.cmd" -Value @(
  '@echo off', '"%~dp0bin\cclsh.exe" %*', 'exit /b %errorlevel%'
)
$text = @"
CCLSH $version - Windows x86-64 portable

In your Documents folder, create CCLSH. Right-click the ZIP, select
Extract All, and Browse to that folder. Open the extracted $base folder
and double-click CCLSH.cmd. Extract everything first; keep bin and
licenses together with the launcher. No installation or PATH change
is needed. SBCL and the syntax library are included.

For an update, close CCLSH and extract the new version into a new folder.
Your ~/.cclshrc remains outside the application folder.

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
