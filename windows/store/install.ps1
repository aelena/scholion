# Signs a package with a certificate made on the spot and installs it, to test it
# before the Store has signed it. For a throwaway machine: it makes that machine
# trust the certificate.
param([Parameter(Mandatory)] [string] $Package)
$ErrorActionPreference = "Stop"

$publisher = (Get-Content "$PSScriptRoot/identity.json" -Raw | ConvertFrom-Json).publisher
$certificate = New-SelfSignedCertificate -Type Custom -Subject $publisher -KeyUsage DigitalSignature `
  -CertStoreLocation "Cert:/CurrentUser/My" -NotAfter (Get-Date).AddDays(2) `
  -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}")
$file = Join-Path ([IO.Path]::GetTempPath()) "scholion-test.cer"
Export-Certificate -Cert $certificate -FilePath $file | Out-Null
Import-Certificate -FilePath $file -CertStoreLocation "Cert:/LocalMachine/TrustedPeople" | Out-Null

$signed = Join-Path ([IO.Path]::GetTempPath()) "scholion-signed.msix"
Copy-Item $Package $signed -Force
$tool = Get-ChildItem "${env:ProgramFiles(x86)}/Windows Kits/10/bin/10.*/x64/signtool.exe" |
  Sort-Object { [version] $_.Directory.Parent.Name } | Select-Object -Last 1
& $tool.FullName sign /fd SHA256 /sha1 $certificate.Thumbprint $signed | Out-Null
if ($LASTEXITCODE) { throw "signtool failed" }
Add-AppxPackage $signed
