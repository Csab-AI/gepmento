# Gépmentő – MSIX-csomag összeállítása (Windows, Windows SDK makeappx).
# Használat: build_msix.ps1 -Exe <GepmentoPendrive.exe> -VentoyZip <...zip> -GmZip <gepmento-pendrive.zip> -Verzio 1.3.0.0 -Ki <kimenet.msix>
param([string]$Exe, [string]$VentoyZip, [string]$GmZip, [string]$Verzio, [string]$Ki)
$ErrorActionPreference = 'Stop'
$itt = $PSScriptRoot
$id = Get-Content -Raw -Encoding UTF8 (Join-Path $itt 'identity.json') | ConvertFrom-Json
$st = Join-Path ([IO.Path]::GetTempPath()) ('msix_' + [guid]::NewGuid())
New-Item -ItemType Directory -Force (Join-Path $st 'csomag'), (Join-Path $st 'Assets') | Out-Null
Copy-Item $Exe (Join-Path $st 'GepmentoPendrive.exe')
Copy-Item $VentoyZip (Join-Path $st 'csomag')
Copy-Item $GmZip (Join-Path $st 'csomag\gepmento-pendrive.zip')
Copy-Item (Join-Path $itt 'Assets\*') (Join-Path $st 'Assets')
foreach ($f in 'LICENSE', 'THIRD_PARTY.md') { Copy-Item (Join-Path $itt "..\..\..\$f") $st }
$m = Get-Content -Raw -Encoding UTF8 (Join-Path $itt 'AppxManifest.template.xml')
$m = $m.Replace('@NAME@', $id.name).Replace('@PUBLISHER@', [Security.SecurityElement]::Escape($id.publisher)).Replace('@PUBDISP@', [Security.SecurityElement]::Escape($id.publisherDisplayName)).Replace('@VERSION@', $Verzio)
[IO.File]::WriteAllText((Join-Path $st 'AppxManifest.xml'), $m, (New-Object Text.UTF8Encoding $false))
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\makeappx.exe" | Sort-Object FullName -Descending | Select-Object -First 1
& $sdk.FullName pack /o /d $st /p $Ki
if ($LASTEXITCODE -ne 0) { throw 'makeappx hiba' }
Remove-Item -Recurse -Force $st
Write-Host "Kész: $Ki"
