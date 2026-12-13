# Masodik rajt: az antiX 32 bites ISO atmasolasa a Ventoy pendrive-ra, ellenorzessel
$ErrorActionPreference = 'Stop'
$nev  = 'antiX-26.1_386-full.iso'
$hash = '6ec6f6522c69b4411d32f61e853709cdaf94df709c264b2a4d7de9724ce57fbc'
$forras = Join-Path $PSScriptRoot ('letoltes\' + $nev)
if (-not (Test-Path $forras)) { Write-Host "Nincs meg a forrasfajl: $forras" -ForegroundColor Red; exit 1 }
$vol = Get-Volume | Where-Object { $_.FileSystemLabel -eq 'Ventoy' -and $_.DriveLetter } | Select-Object -First 1
if (-not $vol) { Write-Host 'Nem talalom a Ventoy pendrive-ot. Dugd be, es futtasd ujra.' -ForegroundColor Red; exit 1 }
$cel = $vol.DriveLetter + ':\'
Write-Host "Pendrive: $cel  (szabad hely: $([math]::Round($vol.SizeRemaining/1GB,1)) GB)"
$meret = (Get-Item $forras).Length
if ($vol.SizeRemaining -lt ($meret + 100MB)) { Write-Host 'Nincs eleg szabad hely a pendrive-on (kb. 2,3 GB kell).' -ForegroundColor Red; exit 1 }
Write-Host 'A forras ellenorzese...'
if ((Get-FileHash $forras -Algorithm SHA256).Hash.ToLower() -ne $hash) { Write-Host 'A forrasfajl hash-e nem egyezik, nem masolom.' -ForegroundColor Red; exit 1 }
Write-Host 'Masolas (nehany perc)...'
Copy-Item $forras ($cel + $nev) -Force
Write-Host 'A masolat ellenorzese...'
if ((Get-FileHash ($cel + $nev) -Algorithm SHA256).Hash.ToLower() -eq $hash) {
  Write-Host 'KESZ: az antiX 32 bites rendszer a pendrive-on van, a hash egyezik.' -ForegroundColor Green
} else { Write-Host 'HIBA: a masolat hash-e elter. Futtasd ujra, vagy csereld a pendrive-ot.' -ForegroundColor Red; exit 1 }
