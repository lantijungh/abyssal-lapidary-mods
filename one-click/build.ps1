# Makes the one-click versions: copies of the Mods Manager with these mods built in. The player opens the exe and clicks Play.
#   .\one-click\build.ps1 -Manager <AbyssalLapidaryModsManager.exe> [-OutDir <folder>], default ..\dist
# The manager has to be 2.1.0 or newer: https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases
# It also makes the zip for players who have UE4SS already.
# For a new version of a mod, raise "version" in its mod.json: the exe then updates older versions without asking.
# built-in.txt lists the versions from before there was a mod.json.
# ASCII only on purpose: Windows PowerShell reads scripts without BOM in the system code page.
param([Parameter(Mandatory = $true)][string]$Manager, [string]$OutDir)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$root = Split-Path $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'dist' }
$Manager = (Resolve-Path -LiteralPath $Manager).ProviderPath
$OutDir = (New-Item -ItemType Directory -Force $OutDir).FullName
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('lapidary-mods-' + [Guid]::NewGuid().ToString('N'))
try {
  $made = foreach ($e in @('SmartAutoSort', 'StorageArranger'), @('FacetPlanner', 'FacetPlanner'), @('SmartAutoSort-FacetPlanner', 'StorageArranger', 'FacetPlanner')) {
    $name, $mods = $e
    $stage = "$tmp\$name"
    foreach ($id in $mods) {
      New-Item -ItemType Directory "$stage\ue4ss\Mods" -Force | Out-Null
      Copy-Item -LiteralPath "$root\$id" -Destination "$stage\ue4ss\Mods" -Recurse
      Copy-Item -LiteralPath "$root\LICENSE" -Destination "$stage\ue4ss\Mods\$id\LICENSE.txt"
    }
    if ($e.Count -eq 3) {
      $zip = "$OutDir\$name.zip"
      if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
      $z = [IO.Compression.ZipFile]::Open($zip, 'Create') # with '/' in the names, which .NET Framework does not do by itself
      Get-ChildItem -LiteralPath $stage -Recurse -File | ForEach-Object { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $_.FullName, $_.FullName.Substring($stage.Length + 1).Replace('\', '/'), 'Optimal') }
      $z.Dispose()
      Get-Item -LiteralPath $zip
    }
    Copy-Item -LiteralPath "$PSScriptRoot\built-in.txt" -Destination $stage
    $said = & $Manager /pack $stage "$OutDir\$name.exe" /one-click | Out-String
    if ($LASTEXITCODE -ne 0) { throw "the manager says: $said" }
    Get-Item -LiteralPath "$OutDir\$name.exe"
  }
  $made | Select-Object Name, Length, @{ n = 'SHA256'; e = { (Get-FileHash -LiteralPath $_.FullName).Hash.ToLower() } } | Format-List
}
finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force } }
