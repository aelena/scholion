# Runs the Windows App Certification Kit, which the Store also runs, on a package.
# What the kit itself calls optional is shown and does not count.
param([Parameter(Mandatory)] [string] $Package)
$ErrorActionPreference = "Stop"

$kit = "${env:ProgramFiles(x86)}/Windows Kits/10/App Certification Kit/appcert.exe"
$report = Join-Path ([IO.Path]::GetTempPath()) "scholion-certification-$PID.xml"
& $kit reset | Out-Null
& $kit test -appxpackagepath (Resolve-Path $Package).Path -reportoutputpath $report | Out-Null
if (-not (Test-Path $report)) { throw "The kit left no report" }

$failed = 0
foreach ($test in ([xml] (Get-Content $report)).SelectNodes("//TEST")) {
  $result = $test.SelectSingleNode("RESULT").InnerText.Trim()
  $isOptional = $test.GetAttribute("OPTIONAL") -eq "TRUE"
  "$result$(if ($isOptional) { ' (optional)' }) $($test.GetAttribute('NAME'))"
  if ($result -eq "PASS") { continue }
  $test.SelectNodes(".//MESSAGE") | Select-Object -First 5 | ForEach-Object { "    $($_.GetAttribute('TEXT'))" }
  if ($result -eq "FAIL" -and -not $isOptional) { $failed++ }
}
if ($failed) { throw "$failed tests of the certification kit failed" }
