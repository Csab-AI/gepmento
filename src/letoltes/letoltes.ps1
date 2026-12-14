# Gépmentő – letöltő a pendrive-ra (Windows PowerShell 5.1 és újabb)
# A pendrive gyökeréből indul a LETOLTES.cmd-n keresztül. Letölti a rendszereket és az AI-modelleket
# a letoltesek.json szerint, a hivatalos forrásokból, megszakítás után folytatja, és mindent SHA-256-tal ellenőriz.
# Szabad szoftver (GPL-3.0): https://github.com/Csab-AI/gepmento
param(
  [string]$Gyoker = $PSScriptRoot,
  [string]$Lista = (Join-Path $PSScriptRoot 'letoltesek.json'),
  [switch]$Mind,          # nem kérdez, mindent letölt (teszteléshez)
  [switch]$NincsVentoyEll, # nem ellenőrzi, hogy Ventoy-pendrive-on fut (teszteléshez)
  [switch]$HttpTeszt      # helyi tesztszerverhez http-t is elfogad (csak a tesztekhez)
)
$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor 12288 } catch { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 }
try { $Host.UI.RawUI.WindowTitle = 'Gépmentő – letöltés a pendrive-ra' } catch {}
$naploFajl = Join-Path $Gyoker 'GEPMENTO_LETOLTES.txt'
$naplo = New-Object System.Collections.Generic.List[string]

function Ir([string]$s, [string]$szin = 'Gray') { Write-Host $s -ForegroundColor $szin; $naplo.Add(('{0:HH:mm:ss}  {1}' -f (Get-Date), $s)) }
function Lepes([string]$s) { Write-Host ''; Ir ('=== ' + $s + ' ===') 'Cyan' }
function GB([double]$b) { '{0:0.0} GB' -f ($b / 1GB) }
function Ido([double]$mp) { if ($mp -lt 0 -or [double]::IsInfinity($mp)) { return '?' }; $t = [TimeSpan]::FromSeconds([math]::Round($mp)); if ($t.TotalHours -ge 1) { '{0} óra {1} perc' -f [int][math]::Floor($t.TotalHours), $t.Minutes } else { '{0} perc {1} mp' -f $t.Minutes, $t.Seconds } }
function NaploMent { try { [IO.File]::WriteAllLines($naploFajl, $naplo, (New-Object Text.UTF8Encoding $true)) } catch {} }
function Helyi([string]$f) { $f -replace '/', [string][IO.Path]::DirectorySeparatorChar }
function Gyok([string]$p) { New-Object IO.DriveInfo ([IO.Path]::GetPathRoot((Resolve-Path -LiteralPath $p).Path)) }
function Hex([byte[]]$b) { ($b | ForEach-Object { $_.ToString('x2') }) -join '' }

function FajlHash([string]$ut, [string]$cim) {
  $sha = [Security.Cryptography.SHA256]::Create(); $fs = [IO.File]::OpenRead($ut)
  try {
    $buf = New-Object byte[] (4MB); $ossz = $fs.Length; $kesz = 0; $ora = [Diagnostics.Stopwatch]::StartNew(); $utolso = 0
    while (($n = $fs.Read($buf, 0, $buf.Length)) -gt 0) {
      [void]$sha.TransformBlock($buf, 0, $n, $null, 0); $kesz += $n
      if ($ora.ElapsedMilliseconds - $utolso -ge 500) { $utolso = $ora.ElapsedMilliseconds
        $p = if ($ossz) { [int](100 * $kesz / $ossz) } else { 100 }
        Write-Progress -Activity $cim -Status ('Ellenőrzés (visszaolvasás): {0} / {1}' -f (GB $kesz), (GB $ossz)) -PercentComplete $p }
    }
    [void]$sha.TransformFinalBlock($buf, 0, 0); Write-Progress -Activity $cim -Completed
    return (Hex $sha.Hash)
  } finally { $fs.Dispose(); $sha.Dispose() }
}

# Egy letöltési kísérlet egy címről: a .part fájlt folytatja (Range), ha a szerver engedi.
function EgyLetoltes([string]$url, [string]$part, [long]$meret, [string]$cim) {
  $van = 0L; if (Test-Path -LiteralPath $part) { $van = (Get-Item -LiteralPath $part).Length }
  if ($van -gt $meret) { Remove-Item -LiteralPath $part -Force; $van = 0 }
  if ($van -eq $meret) { return }
  $req = [Net.HttpWebRequest]::Create($url); $req.UserAgent = 'Gepmento-letolto/1.0'; $req.Timeout = 30000; $req.ReadWriteTimeout = 60000; $req.AllowAutoRedirect = $true
  if ($van -gt 0) { $req.AddRange($van) }
  $resp = $req.GetResponse()
  try {
    if ($van -gt 0 -and [int]$resp.StatusCode -ne 206) { Ir ('   A szerver nem tud folytatni, elölről kezdi.') 'DarkYellow'; $van = 0 }
    $mod = if ($van -gt 0) { [IO.FileMode]::Append } else { [IO.FileMode]::Create }
    $ki = New-Object IO.FileStream($part, $mod, [IO.FileAccess]::Write, [IO.FileShare]::None, 1MB)
    $be = $resp.GetResponseStream()
    try {
      $buf = New-Object byte[] (1MB); $kesz = $van; $ora = [Diagnostics.Stopwatch]::StartNew(); $utolso = 0; $kezd = $van
      while (($n = $be.Read($buf, 0, $buf.Length)) -gt 0) {
        $ki.Write($buf, 0, $n); $kesz += $n
        if ($kesz -gt $meret) { throw 'A szerver több adatot küldött a vártnál.' }
        if ($ora.ElapsedMilliseconds - $utolso -ge 700) { $utolso = $ora.ElapsedMilliseconds
          $seb = ($kesz - $kezd) / [math]::Max(0.001, $ora.Elapsed.TotalSeconds)
          Write-Progress -Activity $cim -Status ('Letöltés: {0} / {1}   {2:0.0} MB/s   hátra kb. {3}' -f (GB $kesz), (GB $meret), ($seb / 1MB), (Ido (($meret - $kesz) / [math]::Max(1, $seb)))) -PercentComplete ([int](100 * $kesz / $meret)) }
      }
    } finally { $ki.Dispose(); $be.Dispose(); Write-Progress -Activity $cim -Completed }
  } finally { $resp.Close() }
}

function Letolt($e) {
  $cel = Join-Path $Gyoker (Helyi $e.file); $part = $cel + '.part'
  $mappa = Split-Path $cel -Parent; if (-not (Test-Path -LiteralPath $mappa)) { New-Item -ItemType Directory -Path $mappa | Out-Null }
  foreach ($url in $e.urls) {
    $host_ = ([Uri]$url).Host
    for ($proba = 1; $proba -le 3; $proba++) {
      try {
        Ir ('   Letöltés innen: {0} ({1}. próba)' -f $host_, $proba)
        EgyLetoltes $url $part ([long]$e.size) $e.title
        $h = FajlHash $part $e.title
        if ($h -eq $e.sha256) {
          if (Test-Path -LiteralPath $cel) { Remove-Item -LiteralPath $cel -Force }
          Move-Item -LiteralPath $part -Destination $cel
          Ir ('   RENDBEN: letöltve és ellenőrizve.') 'Green'; return $true
        }
        Ir ('   A letöltött fájl hibás (eltér az ellenőrzőösszeg). Törlöm, és újra letöltöm.') 'Yellow'
        Remove-Item -LiteralPath $part -Force
        if ($proba -ge 2) { break }
      } catch [System.IO.IOException] {
        $m = $_.Exception.Message
        if ($m -match 'space|hely|lemez') { Ir ('   HIBA: betelt a pendrive. ' + $m) 'Red'; throw }
        Ir ('   Megszakadt a kapcsolat: ' + $m + ' – folytatom.') 'DarkYellow'; Start-Sleep -Seconds 3
      } catch {
        Ir ('   Nem sikerült: ' + $_.Exception.Message) 'DarkYellow'; Start-Sleep -Seconds 3
      }
    }
    Ir ('   Ezzel a letöltési hellyel nem ment, megpróbálom a következőt.') 'DarkYellow'
  }
  return $false
}

# ---------------------------------------------------------------------------
Write-Host ''
Write-Host '  GÉPMENTŐ – letöltés a pendrive-ra' -ForegroundColor White
Write-Host '  Ez az ablak letölti a régi gépek telepítéséhez szükséges rendszereket és AI-modelleket.' -ForegroundColor Gray
Write-Host '  Ne húzd ki a pendrive-ot, amíg az ablak dolgozik. Ha mégis megszakad, indítsd újra: onnan folytatja.' -ForegroundColor Gray
$naplo.Add(('Gépmentő letöltés – {0:yyyy-MM-dd HH:mm}' -f (Get-Date)))

Lepes '1. lépés: a pendrive ellenőrzése'
if (-not (Test-Path -LiteralPath $Lista)) { Ir ('HIBA: nem találom a letöltési listát: ' + $Lista) 'Red'; Ir 'A Gépmentő-csomagot (gepmento-pendrive.zip) teljesen ki kell csomagolni a pendrive-ra.' 'Red'; NaploMent; exit 2 }
$adat = [IO.File]::ReadAllText($Lista, [Text.Encoding]::UTF8) | ConvertFrom-Json
$elemek = @($adat.items)
foreach ($e in $elemek) {
  if ($e.file -match '\.\.' -or $e.file -match '^[\\/]' -or $e.file -match ':' -or $e.sha256 -notmatch '^[0-9a-f]{64}$' -or @($e.urls | Where-Object { $_ -notmatch $(if ($HttpTeszt) { '^https?://127\.0\.0\.1:|^https://' } else { '^https://' }) }).Count) { Ir ('HIBA: a letöltési lista sérült (' + $e.file + ').') 'Red'; NaploMent; exit 2 }
}
if (-not $NincsVentoyEll) {
  $teljes = (Resolve-Path -LiteralPath $Gyoker).Path.TrimEnd('\') + '\'
  if ($teljes -ne [IO.Path]::GetPathRoot($teljes)) {
    Ir ('HIBA: a fájlok nem a pendrive gyökerében vannak, hanem egy mappában: ' + $teljes) 'Red'
    Ir 'Így a pendrive menüje nem fog működni. Helyezd át a mappa teljes tartalmát közvetlenül a pendrive-ra (pl. E:\), a mappát töröld, és onnan indítsd a LETOLTES.cmd-t.' 'Red'; NaploMent; exit 2
  }
  if (-not (Test-Path -LiteralPath (Join-Path (Join-Path $Gyoker 'ventoy') 'ventoy.json'))) {
    Ir 'HIBA: ez nem a Gépmentő pendrive gyökere (nincs ventoy\ventoy.json).' 'Red'
    Ir 'A LETOLTES.cmd-t a pendrive-ról indítsd, miután a gepmento-pendrive.zip tartalmát a pendrive gyökerébe csomagoltad.' 'Red'; NaploMent; exit 2
  }
  $cimke = $null; try { $cimke = (Gyok $Gyoker).VolumeLabel } catch {}
  if ($cimke -and $cimke -ne 'Ventoy') {
    Ir ('FIGYELEM: a meghajtó neve "' + $cimke + '", nem "Ventoy". Lehet, hogy a pendrive-ra még nincs telepítve a Ventoy (1. lépés a kézikönyvben).') 'Yellow'
    if (-not $Mind) { $v = Read-Host 'Folytatod mégis? (i/n)'; if ($v -notmatch '^[iIyY]') { NaploMent; exit 3 } }
  } elseif ($cimke) { Ir 'A pendrive-on van Ventoy, és a Gépmentő fájljai is rajta vannak. Rendben.' 'Green' }
}

Lepes '2. lépés: mi kerüljön a pendrive-ra?'
for ($i = 0; $i -lt $elemek.Count; $i++) {
  $e = $elemek[$i]; $ut = Join-Path $Gyoker (Helyi $e.file)
  $all = if ((Test-Path -LiteralPath $ut) -and (Get-Item -LiteralPath $ut).Length -eq [long]$e.size) { '  (már rajta van)' } else { '' }
  Write-Host ('  {0}. {1}  ({2}){3}' -f ($i + 1), $e.title, (GB $e.size), $all)
}
$kell = $elemek
if (-not $Mind) {
  Write-Host ''
  Write-Host '  Ha mindent kérsz (ez ajánlott), csak nyomj Entert.' -ForegroundColor White
  Write-Host '  Ha valamit kihagynál, írd be a számát (több esetén vesszővel, pl. 2,3), majd Enter.' -ForegroundColor White
  $v = Read-Host '  Kihagyás'
  $ki = @($v -split '[,; ]+' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ - 1 })
  $kell = @(for ($i = 0; $i -lt $elemek.Count; $i++) { if ($ki -notcontains $i) { $elemek[$i] } })
  if ($ki.Count) { Ir ('Kihagyva: ' + (($ki | ForEach-Object { $elemek[$_].title }) -join '; ')) }
}

Lepes '3. lépés: van-e elég hely?'
$hianyzo = 0L
foreach ($e in $kell) { $ut = Join-Path $Gyoker (Helyi $e.file); $van = 0L
  if (Test-Path -LiteralPath $ut) { if ((Get-Item -LiteralPath $ut).Length -eq [long]$e.size) { continue } }
  if (Test-Path -LiteralPath ($ut + '.part')) { $van = (Get-Item -LiteralPath ($ut + '.part')).Length }
  $hianyzo += [long]$e.size - $van }
$szabad = (Gyok $Gyoker).AvailableFreeSpace
Ir ('Még letöltendő: {0}, szabad hely a pendrive-on: {1}.' -f (GB $hianyzo), (GB $szabad))
if ($hianyzo + 200MB -gt $szabad) { Ir 'HIBA: nincs elég hely. Hagyj ki valamit (indítsd újra), vagy használj nagyobb pendrive-ot (legalább 32 GB).' 'Red'; NaploMent; exit 4 }

Lepes '4. lépés: letöltés és ellenőrzés'
Ir 'Minden fájlt a hivatalos helyről töltök le, majd visszaolvasom és ellenőrzöm az ellenőrzőösszegét.'
Ir 'A már meglévő fájlokat csak ellenőrzöm; ha hibásak, újra letöltöm őket.'
$hibak = @(); $db = 0
foreach ($e in $kell) {
  $db++; Write-Host ''; Ir ('[{0}/{1}] {2}' -f $db, $kell.Count, $e.title) 'White'
  $ut = Join-Path $Gyoker (Helyi $e.file)
  if ((Test-Path -LiteralPath $ut) -and (Get-Item -LiteralPath $ut).Length -eq [long]$e.size) {
    Ir '   Már a pendrive-on van, ellenőrzöm (ez a fájl méretétől függően 1–5 perc).'
    if ((FajlHash $ut $e.title) -eq $e.sha256) { Ir '   RENDBEN: ép, nem kell letölteni.' 'Green'; continue }
    Ir '   A meglévő fájl sérült, újra letöltöm.' 'Yellow'; Remove-Item -LiteralPath $ut -Force
  }
  try { if (-not (Letolt $e)) { $hibak += $e.title; Ir '   NEM SIKERÜLT. A többit folytatom; a végén újraindíthatod.' 'Red' } }
  catch { $hibak += $e.title; Ir ('   NEM SIKERÜLT: ' + $_.Exception.Message) 'Red'; if ($_.Exception.Message -match 'space|hely|lemez|betelt') { break } }
  NaploMent
}

Lepes 'Összegzés'
if ($hibak.Count -eq 0) {
  Ir 'KÉSZ. Minden fájl a pendrive-on van, és mindegyik ellenőrzőösszege rendben.' 'Green'
  Ir 'A pendrive-ot a tálcán a "Hardver biztonságos eltávolítása" ikonnal vedd ki.' 'Green'
  Ir 'A következő lépés a pendrive-on lévő START.html (a régi gép indítása a pendrive-ról).' 'Green'
  $kod = 0
} else {
  Ir ('Nem sikerült: ' + ($hibak -join '; ')) 'Red'
  Ir 'Indítsd újra a LETOLTES.cmd-t (ami már kész, azt nem tölti le újra). Ha többször sem megy, nézd meg az internetkapcsolatot, vagy a kézikönyv Hibaelhárítás részét.' 'Red'
  $kod = 1
}
Ir ('A teljes napló: ' + $naploFajl)
NaploMent
exit $kod
