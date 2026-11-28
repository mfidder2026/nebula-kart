# Build Nebula Kart with Kick Assembler.
#   -Run     start the game in VICE (x64sc)
#   -Disk    also write build\nebula-kart.d64 (needs c1541 from VICE)
#   -Timing  red border = CPU time used per frame
# Tools: set KICKASS_JAR and VICE_DIR, or keep them at ..\..\kick and ..\..\vice.
param([switch]$Run, [switch]$Disk, [switch]$Timing)

$root  = $PSScriptRoot
$out   = "$root\build"
$base  = Resolve-Path "$root\..\.." -ErrorAction SilentlyContinue
$kick  = if ($env:KICKASS_JAR) { $env:KICKASS_JAR } else { "$base\kick\KickAss.jar" }
$vice  = if ($env:VICE_DIR) { $env:VICE_DIR } else { "$base\vice\bin" }

# pick up Java even in a terminal that was open before Java was installed
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')

$kaArgs = @('-jar', $kick, "$root\src\race.asm", '-odir', $out, '-vicesymbols', '-showmem')
if ($Timing) { $kaArgs += @('-define', 'TIMING') }
& java @kaArgs
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($Disk) {
    $d64 = "$out\nebula-kart.d64"
    Remove-Item $d64 -ErrorAction SilentlyContinue
    & "$vice\c1541.exe" -format "nebula kart,nk" d64 $d64 -write "$out\race.prg" "nebula kart" | Out-Null
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "Disk image: $d64"
}

if ($Run) {
    Start-Process -FilePath "$vice\x64sc.exe" -ArgumentList '-autostartprgmode','1','-moncommands',"`"$out\race.vs`"",'-autostart',"`"$out\race.prg`""
}
