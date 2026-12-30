# Makes the Microsoft Store package from a Windows build. The Store signs it.
#   windows/store/pack.ps1 -Build build/windows/x64/runner/Release -Package scholion.msix
param(
  [Parameter(Mandatory)] [string] $Build,
  [Parameter(Mandatory)] [string] $Package
)
$ErrorActionPreference = "Stop"

$identity = Get-Content "$PSScriptRoot/identity.json" -Raw | ConvertFrom-Json
# The Store wants 1 or more in front and 0 at the end. The number after the plus
# sign goes up with every release.
$number = (Select-String -Path "$PSScriptRoot/../../pubspec.yaml" -Pattern '^version: .+\+(\d+)$').Matches[0].Groups[1].Value
$version = "1.0.$number.0"

$folder = Join-Path ([IO.Path]::GetTempPath()) "scholion-store-$PID"
New-Item $folder -ItemType Directory | Out-Null
Copy-Item "$Build/*" $folder -Recurse
# It is about the ZIP.
Remove-Item "$folder/READ ME FIRST.txt" -ErrorAction SilentlyContinue
Copy-Item "$PSScriptRoot/images" $folder -Recurse

$manifest = Get-Content "$PSScriptRoot/AppxManifest.xml" -Raw
foreach ($word in @{
    Name = $identity.name
    Publisher = $identity.publisher
    PublisherDisplayName = $identity.publisherDisplayName
    Version = $version
  }.GetEnumerator()) {
  $manifest = $manifest.Replace("{$($word.Key)}", [Security.SecurityElement]::Escape($word.Value))
}
Set-Content "$folder/AppxManifest.xml" $manifest -Encoding utf8

$kits = "${env:ProgramFiles(x86)}/Windows Kits/10/bin"
$tools = Get-ChildItem $kits -Directory -Filter "10.*" | Sort-Object { [version] $_.Name } -Descending |
  ForEach-Object { "$($_.FullName)/x64" } | Where-Object { Test-Path "$_/makeappx.exe" } | Select-Object -First 1
if (-not $tools) { throw "The Windows SDK is missing" }

# An index of the images, so that Windows finds each one's other sizes.
$settings = "$folder.xml"
& "$tools/makepri.exe" createconfig /cf $settings /dq en-US /pv 10.0.0 /o | Out-Null
if ($LASTEXITCODE) { throw "makepri createconfig failed" }
# One index for all sizes, not a package for each.
[xml] $xml = Get-Content $settings
$packaging = $xml.SelectSingleNode("//packaging")
if ($packaging) { $packaging.ParentNode.RemoveChild($packaging) | Out-Null }
$xml.Save($settings)
& "$tools/makepri.exe" new /pr $folder /cf $settings /mn "$folder/AppxManifest.xml" /of "$folder/resources.pri" /o | Out-Null
if ($LASTEXITCODE) { throw "makepri new failed" }

& "$tools/makeappx.exe" pack /d $folder /p $Package /o | Select-Object -Last 3
if ($LASTEXITCODE) { throw "makeappx failed" }
Remove-Item $folder, $settings -Recurse
"Packed $($identity.name) $version"
