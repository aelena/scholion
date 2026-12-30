# Installs the Store package on a throwaway Windows and tries it.
#   windows/store/test.ps1 -Build <the app> -Package <its package>
#   windows/store/test.ps1 -TestPackage <integration_test/store_package.dart, packed> -Report <file>
param([string] $Build, [string] $Package, [string] $TestPackage, [string] $Report)
$ErrorActionPreference = "Stop"

$name = (Get-Content "$PSScriptRoot/identity.json" -Raw | ConvertFrom-Json).name
$visible = "$env:USERPROFILE/Scholion/library/library.db"
$hidden = "$env:LOCALAPPDATA/io.github.aelena.scholion/library/library.db"

function Check([bool] $isTrue, [string] $what) {
  if (-not $isTrue) { throw "Not true: $what" }
  "ok: $what"
}

function Wait-For([scriptblock] $isTrue, [int] $seconds = 30) {
  for ($i = 0; $i -lt $seconds; $i++) {
    if (& $isTrue) { return $true }
    Start-Sleep 1
  }
  return $false
}

function Open-App {
  $family = (Get-AppxPackage -Name $name).PackageFamilyName
  explorer.exe "shell:AppsFolder\$family!Scholion"
}

function Close-App {
  Get-Process scholion -ErrorAction SilentlyContinue | Stop-Process
  Start-Sleep 2
}

function Remove-App {
  Get-AppxPackage -Name $name | Remove-AppxPackage
  Start-Sleep 2
}

if ($TestPackage) {
  & "$PSScriptRoot/install.ps1" -Package $TestPackage
  Open-App
  $isDone = Wait-For { Test-Path $Report } 480
  Close-App
  Remove-App
  if (-not $isDone) { throw "The tests did not finish" }
  $lines = @(Get-Content $Report)
  $lines
  if ($lines -match "^FAILED") { throw "Tests failed in the package" }
  # Seven with e-books and one with handwriting, or something was left out.
  Check ([int] ("$($lines -match '^passed')" -replace "\D") -ge 8) "all the tests ran"
  exit
}

foreach ($file in $visible, $hidden) {
  $folder = Split-Path (Split-Path $file)
  if (Test-Path $folder) { throw "$folder exists already. Only run this on a throwaway Windows" }
}

# On a PC without a library.
& "$PSScriptRoot/install.ps1" -Package $Package
Open-App
Check (Wait-For { Test-Path $visible }) "a new library is made where people can find it"
Start-Sleep 3
Start-Process "scholion://open?book=bk_aaaaaaaaaaaaaaaaaaaaaaaaaa"
Start-Sleep 5
$running = @(Get-Process scholion -ErrorAction SilentlyContinue)
Check ($running.Count -eq 1) "a link goes to the open window"
Check ($running[0].Path -like "*WindowsApps*") "it is the installed app that runs"
Close-App
Remove-App
Check (Test-Path $visible) "the library is still there when the app is removed"
Start-Process (Get-Item "$Build/scholion.exe").FullName
Start-Sleep 8
Check (-not (Test-Path $hidden)) "the download finds the library of the Store app"
Close-App
Remove-Item "$env:USERPROFILE/Scholion" -Recurse

# On a PC with the library of the download.
Start-Process (Get-Item "$Build/scholion.exe").FullName
Check (Wait-For { Test-Path $hidden }) "the download makes its own library"
Start-Sleep 3
Close-App
& "$PSScriptRoot/install.ps1" -Package $Package
$family = (Get-AppxPackage -Name $name).PackageFamilyName
Open-App
Start-Sleep 10
Check (@(Get-Process scholion).Count -eq 1) "the Store app opens"
Check (-not (Test-Path $visible)) "it finds the library of the download"
Check (-not (Test-Path "$env:LOCALAPPDATA/Packages/$family/LocalCache/Local/io.github.aelena.scholion")) "it writes there, not into a copy"
Close-App
# What importing a book does: a new folder and a new file beside the database.
$books = Join-Path (Split-Path $hidden) "books/test"
Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId Scholion -Command "cmd.exe" -Args "/c mkdir `"$books`" & echo x> `"$books\book.txt`""
Check (Wait-For { Test-Path "$books/book.txt" }) "new books go there too"
Remove-App
Check ((Test-Path $hidden) -and (Test-Path "$books/book.txt")) "all of it is still there when the app is removed"
