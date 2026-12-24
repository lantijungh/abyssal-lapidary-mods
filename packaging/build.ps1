# Makes the downloads: plain zips without any exe.
#   .\packaging\build.ps1 -UE4SS <folder> [-OutDir <folder>], default ..\dist
# UE4SS is the folder of that name beside AbyssalLapidaryModsManager.exe, from https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases
#   SmartAutoSort.zip, FacetPlanner.zip, OreMarks.zip, JewelryLock.zip, Gramophone.zip, SortAnimation.zip   one mod each, for the manager or for players who have UE4SS already
#   SmartAutoSort-FacetPlanner.zip                                         two mods in one, likewise; SortAnimation is not in it, StorageArranger has that built in
#   SmartAutoSort-FacetPlanner-with-UE4SS.zip                              the same two and UE4SS, to be unpacked into the game folder
# For a new version of a mod, raise "version" in its mod.json: the manager then updates older versions without asking.
# unpack-me.txt goes into the zip with UE4SS.
# ASCII only on purpose: Windows PowerShell reads scripts without BOM in the system code page.
param([Parameter(Mandatory = $true)][string]$UE4SS, [string]$OutDir)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$root = Split-Path $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'dist' }
$UE4SS = (Resolve-Path -LiteralPath $UE4SS).ProviderPath
if (-not (Test-Path -LiteralPath "$UE4SS\dwmapi.dll")) { throw "dwmapi.dll is not in $UE4SS" }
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
  Copy-Item -Path "$UE4SS\*" -Destination $win -Recurse
  foreach ($id in $both) { Copy-Mod $id "$win\ue4ss\Mods" }
  $text = [IO.File]::ReadAllText("$PSScriptRoot\unpack-me.txt").Replace("`r`n", "`n").Replace("`n", "`r`n")
  [IO.File]::WriteAllText("$tmp\full\SmartAutoSort-FacetPlanner-README.txt", $text, (New-Object Text.UTF8Encoding $true))
  New-Zip "$tmp\full" "$OutDir\SmartAutoSort-FacetPlanner-with-UE4SS.zip"

  # the mods alone
  foreach ($e in @('SmartAutoSort', 'StorageArranger'), @('FacetPlanner', 'FacetPlanner'), @('OreMarks', 'OreMarks'), @('JewelryLock', 'JewelryLock'), @('Gramophone', 'Gramophone'), @('SortAnimation', 'SortAnimation'), @('SmartAutoSort-FacetPlanner', 'StorageArranger', 'FacetPlanner')) {
    $name, $mods = $e
    foreach ($id in $mods) { Copy-Mod $id "$tmp\$name\ue4ss\Mods" }
    New-Zip "$tmp\$name" "$OutDir\$name.zip"
  }
  Get-ChildItem -LiteralPath $OutDir -Filter *.zip | Select-Object Name, Length, @{ n = 'SHA256'; e = { (Get-FileHash -LiteralPath $_.FullName).Hash.ToLower() } } | Format-List
}
finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force } }
