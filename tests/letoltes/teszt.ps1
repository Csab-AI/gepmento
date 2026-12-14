# A letoltes.ps1 tesztje helyi tesztszerverrel (tests/pendrive-iro/szerver.py). Használat: teszt.ps1 <munkamappa> <port>
param([string]$M, [int]$Port)
$ErrorActionPreference = 'Stop'
$gy = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$ps = Join-Path $gy 'src/letoltes/letoltes.ps1'
$U = "http://127.0.0.1:$Port/"
$script:ok = 0; $script:hiba = 0
function Ell($f, $nev) { if ($f) { $script:ok++; Write-Host "  OK   $nev" } else { $script:hiba++; Write-Host "  HIBA $nev" } }
function Sha($f) { (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower() }
$srv = Join-Path $M 'srv'; New-Item -ItemType Directory -Force $srv | Out-Null
$rnd = New-Object Random 7
$a = New-Object byte[] (3MB + 17); $rnd.NextBytes($a); [IO.File]::WriteAllBytes((Join-Path $srv 'a.iso'), $a)
$b = New-Object byte[] (2MB + 5); $rnd.NextBytes($b); [IO.File]::WriteAllBytes((Join-Path $srv 'b.gguf'), $b)
$ha = Sha (Join-Path $srv 'a.iso'); $hb = Sha (Join-Path $srv 'b.gguf')
# a szerver http-t ad, a lista viszont csak https-t fogad el: a teszthez a listát http-re írjuk,
# és a szkript ellenőrzését egy környezeti változó nélkül nem lazítjuk, ezért a https-ellenőrzést külön teszteljük.
function Lista($ut, $aUrls, $bUrls) {
  $o = @{ version = 1; items = @(
    @{ id='a'; title='A rendszer'; file='a.iso'; size=$a.Length; sha256=$ha; urls=$aUrls },
    @{ id='b'; title='B modell'; file='AI/b.gguf'; size=$b.Length; sha256=$hb; urls=$bUrls }) }
  [IO.File]::WriteAllText($ut, ($o | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
}
function Fut($pd, $lista) {
  $p = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$ps,'-Gyoker',$pd,'-Lista',$lista,'-Mind','-NincsVentoyEll','-HttpTeszt') -Wait -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $M 'ki.txt')
  return $p.ExitCode
}
$pd = Join-Path $M 'pendrive'; New-Item -ItemType Directory -Force $pd | Out-Null
$l = Join-Path $M 'lista.json'

Write-Host '1) friss letöltés (alkönyvtárral)'
Lista $l @("${U}jo/a.iso") @("${U}jo/b.gguf")
Ell ((Fut $pd $l) -eq 0) 'kilépési kód 0'
Ell ((Sha (Join-Path $pd 'a.iso')) -eq $ha -and (Sha (Join-Path $pd 'AI/b.gguf')) -eq $hb) 'mindkét fájl helyes'
Ell (-not (Test-Path (Join-Path $pd 'a.iso.part'))) 'nem marad .part fájl'
Ell ((Get-Content -Raw (Join-Path $pd 'GEPMENTO_LETOLTES.txt')) -match 'KÉSZ') 'napló: KÉSZ'

Write-Host '2) újraindítás: semmit nem tölt le, csak ellenőriz'
$elotte = (Invoke-RestMethod "${U}lista").Count
Ell ((Fut $pd $l) -eq 0) 'kilépési kód 0'
Ell ((Invoke-RestMethod "${U}lista").Count -eq $elotte) 'nem volt új letöltés'

Write-Host '3) sérült meglévő fájl'
$x = [IO.File]::ReadAllBytes((Join-Path $pd 'a.iso')); $x[1000] = $x[1000] -bxor 255; [IO.File]::WriteAllBytes((Join-Path $pd 'a.iso'), $x)
Ell ((Fut $pd $l) -eq 0) 'kilépési kód 0'
Ell ((Sha (Join-Path $pd 'a.iso')) -eq $ha) 'a sérült fájl kicserélve'

Write-Host '4) félkész fájl folytatása'
Remove-Item (Join-Path $pd 'a.iso'); [IO.File]::WriteAllBytes((Join-Path $pd 'a.iso.part'), $a[0..(1MB-1)])
Ell ((Fut $pd $l) -eq 0) 'kilépési kód 0'
$utolso = (Invoke-RestMethod "${U}lista") | Select-Object -Last 1
Ell ($utolso.range -eq 'bytes=1048576-') 'Range-kéréssel folytatta'
Ell ((Sha (Join-Path $pd 'a.iso')) -eq $ha) 'helyes eredmény'

Write-Host '5) rossz tükör, majd jó; megszakadó kapcsolat'
Remove-Item (Join-Path $pd 'a.iso'), (Join-Path $pd 'AI/b.gguf')
Lista $l @("${U}rossz/a.iso", "${U}jo/a.iso") @("${U}szakad/b.gguf")
Ell ((Fut $pd $l) -eq 0) 'kilépési kód 0'
Ell ((Sha (Join-Path $pd 'a.iso')) -eq $ha -and (Sha (Join-Path $pd 'AI/b.gguf')) -eq $hb) 'mindkettő helyes'

Write-Host '6) csak rossz forrás: hiba, nincs hamis siker'
Remove-Item (Join-Path $pd 'a.iso')
Lista $l @("${U}rossz/a.iso") @("${U}jo/b.gguf")
Ell ((Fut $pd $l) -eq 1) 'kilépési kód 1'
Ell (-not (Test-Path (Join-Path $pd 'a.iso'))) 'hibás adat nem került a helyére'
Ell ((Get-Content -Raw (Join-Path $pd 'GEPMENTO_LETOLTES.txt')) -match 'Nem sikerült') 'napló: hiba jelezve'

Write-Host '7) sérült lista: http cím és ".." útvonal'
Lista $l @("${U}jo/a.iso") @("${U}jo/b.gguf")
$t = (Get-Content -Raw $l) -replace '"AI/b.gguf"', '"../b.gguf"'; [IO.File]::WriteAllText($l, $t)
Ell ((Fut $pd $l) -eq 2) '".." elutasítva'
$p = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile','-File',$ps,'-Gyoker',$pd,'-Lista',$l,'-Mind','-NincsVentoyEll') -Wait -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $M 'ki2.txt')
Lista $l @("${U}jo/a.iso") @("${U}jo/b.gguf")
$p = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile','-File',$ps,'-Gyoker',$pd,'-Lista',$l,'-Mind','-NincsVentoyEll') -Wait -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $M 'ki3.txt')
Ell ($p.ExitCode -eq 2) 'http cím elutasítva (éles módban csak https)'

if ($env:OS -eq 'Windows_NT') {
  Write-Host '8) Windows: pendrive-gyökér ellenőrzése (subst meghajtóval)'
  $vd = Join-Path $M 'vd'; New-Item -ItemType Directory -Force (Join-Path $vd 'ventoy'), (Join-Path $vd 'almappa\ventoy') | Out-Null
  '{}' | Set-Content (Join-Path $vd 'ventoy\ventoy.json'); '{}' | Set-Content (Join-Path $vd 'almappa\ventoy\ventoy.json')
  Lista $l @("${U}jo/a.iso") @("${U}jo/b.gguf")
  subst V: $vd | Out-Null
  try {
    $p = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$ps,'-Gyoker','V:\','-Lista',$l,'-Mind','-HttpTeszt') -Wait -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $M 'ki4.txt')
    Ell ($p.ExitCode -eq 0 -and (Test-Path 'V:\AI\b.gguf')) 'gyökérből indítva: letölt'
    $p = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$ps,'-Gyoker','V:\almappa','-Lista',$l,'-Mind','-HttpTeszt') -Wait -PassThru -NoNewWindow -RedirectStandardOutput (Join-Path $M 'ki5.txt')
    Ell ($p.ExitCode -eq 2) 'mappából indítva: hibát jelez'
    Ell ((Get-Content -Raw -Encoding UTF8 'V:\almappa\GEPMENTO_LETOLTES.txt') -match 'nem a pendrive gyökerében') 'érthető hibaüzenet'
  } finally { subst V: /D | Out-Null }
}

Write-Host ''
Write-Host "$($script:ok) rendben, $($script:hiba) hiba"
exit ([int]($script:hiba -ne 0))
