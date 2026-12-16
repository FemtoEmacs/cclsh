param([string]$Stage = 'build/windows/stage')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$definition = Join-Path $root 'windows/coreutils'
$release = Get-Content "$definition/release.json" -Raw | ConvertFrom-Json
$cache = Join-Path $root 'build/coreutils-download'
New-Item -Force -ItemType Directory $cache | Out-Null
$zip = Join-Path $cache 'coreutils.zip'
Invoke-WebRequest -Uri $release.url -OutFile $zip -MaximumRetryCount 3
$actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
if ($actual -cne $release.sha256) { throw "Coreutils checksum mismatch: $actual" }
Expand-Archive -LiteralPath $zip -DestinationPath "$cache/unpacked" -Force
$core = Get-ChildItem "$cache/unpacked" -Recurse -Filter coreutils.exe | Select-Object -First 1
if (-not $core) { throw 'Official archive contains no coreutils.exe' }
Copy-Item $core.FullName "$Stage/bin/coreutils.exe"
gcc -O2 -Wall -Wextra "$definition/launcher.c" -o "$cache/launcher.exe" -lshell32
if ($LASTEXITCODE -ne 0) { throw 'Coreutils launcher compilation failed' }
$available = @(& "$Stage/bin/coreutils.exe" --list)
if ($LASTEXITCODE -ne 0) { throw 'Could not list the bundled utilities' }
foreach ($name in Get-Content "$definition/commands.txt") {
  $target = if ($name -eq 'dir') { 'ls' } else { $name }
  if ($available -notcontains $target) { throw "Upstream package lacks configured utility: $target" }
  Copy-Item "$cache/launcher.exe" "$Stage/bin/$name.exe"
}
New-Item -Force -ItemType Directory "$Stage/licenses/windows-coreutils" | Out-Null
Copy-Item "$definition/LICENSE", "$definition/NOTICE.md", "$definition/release.json", `
          "$definition/commands.txt" "$Stage/licenses/windows-coreutils/"
Write-Host "Bundled Microsoft coreutils $($release.version), SHA-256 $actual"
