# Makes the downloads. Nothing in them is packed into an exe: every file lies in the zip as it is.
#   .\one-click\build.ps1 -Manager <AbyssalLapidaryModsManager.exe> [-OutDir <folder>], default ..\dist
# The manager has to be 2.3.0 or newer, in the folder it was unpacked to: https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases
#   SmartAutoSort-FacetPlanner-with-UE4SS.zip   both mods and UE4SS, to be unpacked into the game folder; no exe
#   SmartAutoSort-FacetPlanner.zip              both mods, for players who have UE4SS already
#   SortAnimation.zip                           the sort animation alone, likewise; Smart Auto-Sort has it built in
#   *-OneClick.zip                              the manager, UE4SS and the mod or mods in one folder: unpack it, open the manager and click Play
# For a new version of a mod, raise "version" in its mod.json: the manager then updates older versions without asking.
# built-in.txt lists the versions from before there was a mod.json. unpack-me.txt goes into the zip without an exe.
# ASCII only on purpose: Windows PowerShell reads scripts without BOM in the system code page.
param([Parameter(Mandatory = $true)][string]$Manager, [string]$OutDir)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$root = Split-Path $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'dist' }
$Manager = (Resolve-Path -LiteralPath $Manager).ProviderPath
$OutDir = (New-Item -ItemType Directory -Force $OutDir).FullName
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lapidary-mods-' + [Guid]::NewGuid().ToString('N'))

function Copy-Mod([string]$id, [string]$to) {
  New-Item -ItemType Directory $to -Force | Out-Null
  Copy-Item -LiteralPath "$root\$id" -Destination $to -Recurse
  Copy-Item -LiteralPath "$root\LICENSE" -Destination "$to\$id\LICENSE.txt"
}
function New-Zip([string]$from, [string]$zip) {
  if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
  $z = [IO.Compression.ZipFile]::Open($zip, 'Create') # with '/' in the names, which .NET Framework does not do by itself
  Get-ChildItem -LiteralPath $from -Recurse -File | ForEach-Object { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $_.FullName, $_.FullName.Substring($from.Length + 1).Replace('\', '/'), 'Optimal') }
  $z.Dispose()
}

try {
  $both = 'StorageArranger', 'FacetPlanner'

  # with UE4SS, laid out like the game folder
  $win = "$tmp\full\GCMC\Binaries\Win64"
  New-Item -ItemType Directory $win | Out-Null
  Copy-Item -Path "$(Split-Path $Manager)\UE4SS\*" -Destination $win -Recurse
  foreach ($id in $both) { Copy-Mod $id "$win\ue4ss\Mods" }
  $text = [IO.File]::ReadAllText("$PSScriptRoot\unpack-me.txt").Replace("`r`n", "`n").Replace("`n", "`r`n")
  [IO.File]::WriteAllText("$tmp\full\SmartAutoSort-FacetPlanner-README.txt", $text, (New-Object Text.UTF8Encoding $true))
  New-Zip "$tmp\full" "$OutDir\SmartAutoSort-FacetPlanner-with-UE4SS.zip"

  # the mods alone
  foreach ($id in $both) { Copy-Mod $id "$tmp\mods\ue4ss\Mods" }
  New-Zip "$tmp\mods" "$OutDir\SmartAutoSort-FacetPlanner.zip"
  Copy-Mod 'SortAnimation' "$tmp\animation\ue4ss\Mods"
  New-Zip "$tmp\animation" "$OutDir\SortAnimation.zip"

  # with the manager
  foreach ($e in @('SmartAutoSort', 'StorageArranger'), @('FacetPlanner', 'FacetPlanner'), @('SortAnimation', 'SortAnimation'), @('SmartAutoSort-FacetPlanner', 'StorageArranger', 'FacetPlanner')) {
    $name, $mods = $e
    $stage = "$tmp\$name"
    foreach ($id in $mods) { Copy-Mod $id "$stage\ue4ss\Mods" }
    Copy-Item -LiteralPath "$PSScriptRoot\built-in.txt" -Destination $stage
    $said = & $Manager /pack $stage "$OutDir\$name-OneClick.zip" /one-click | Out-String
    if ($LASTEXITCODE -ne 0) { throw "the manager says: $said" }
  }
  Get-ChildItem -LiteralPath $OutDir -Filter *.zip | Select-Object Name, Length, @{ n = 'SHA256'; e = { (Get-FileHash -LiteralPath $_.FullName).Hash.ToLower() } } | Format-List
}
finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force } }
