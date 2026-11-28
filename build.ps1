# Build Nebula Kart with Kick Assembler.
#   -Run     start the game in VICE (x64sc)
#   -Disk    also write build\nebula-kart.d64 (needs c1541 from VICE)
#   -Timing  red border = CPU time used per frame
# Tools: set KICKASS_JAR and VICE_DIR, or keep them at ..\..\kick and ..\..\vice.
# Packing (build\nebula-kart.prg, about half the size): Python, cc65 and the packer of
# Commodore64_Gameserver (GAMESERVER_DIR, or ..\..\Commodore64_Gameserver). Without them
# the disk gets the unpacked build\race.prg.
param([switch]$Run, [switch]$Disk, [switch]$Timing)

$root  = $PSScriptRoot
$out   = "$root\build"
$base  = Resolve-Path "$root\..\.." -ErrorAction SilentlyContinue
$kick  = if ($env:KICKASS_JAR) { $env:KICKASS_JAR } else { "$base\kick\KickAss.jar" }
$vice  = if ($env:VICE_DIR) { $env:VICE_DIR } else { "$base\vice\bin" }
$gs    = if ($env:GAMESERVER_DIR) { $env:GAMESERVER_DIR } else { "$base\Commodore64_Gameserver" }
$packer = "$gs\framework\c64\packer"

# pick up Java even in a terminal that was open before Java was installed
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')

$kaArgs = @('-jar', $kick, "$root\src\race.asm", '-odir', $out, '-vicesymbols', '-showmem')
if ($Timing) { $kaArgs += @('-define', 'TIMING') }
& java @kaArgs
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# the packed program
$prg = "$out\race.prg"
if ((Test-Path "$packer\pack.py") -and (Get-Command python -ErrorAction SilentlyContinue)) {
    & python "$root\tools\pack.py" $packer
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $prg = "$out\nebula-kart.prg"
} else {
    Write-Host "No packer ($packer) or no Python: the disk gets the unpacked race.prg"
}

if ($Disk) {
    $d64 = "$out\nebula-kart.d64"
    Remove-Item $d64 -ErrorAction SilentlyContinue
    & "$vice\c1541.exe" -format "nebula kart,nk" d64 $d64 -write $prg "nebula kart" | Out-Null
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "Disk image: $d64"
}

if ($Run) {
    Start-Process -FilePath "$vice\x64sc.exe" -ArgumentList '-autostartprgmode','1','-moncommands',"`"$out\race.vs`"",'-autostart',"`"$prg`""
}
