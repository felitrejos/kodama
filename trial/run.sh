#!/bin/zsh
mkdir -p out; O=$PWD/out
shot() { screencapture -x -t jpg $O/$1.jpg || echo "no screenshot $1"; }
swiftc -O trial/drive.swift -o drive; swiftc -O trial/tap.swift -o tap
sw_vers; system_profiler SPDisplaysDataType | grep -i resol
App=$PWD/Kodama.app; $App/Contents/MacOS/Kodama --list-devices
shot 00-desktop
open $App; sleep 3; P=$(pgrep -x Kodama); echo "pid $P"
for i in 1 2 3 4 5 6; do shot 01-first-$i; sleep 1.5; done
./drive $P | head -60
for t in "Not Now" "Later" "Skip"; do ./drive $P press "$t" && break; done
for i in {1..12}; do shot 02-opening-$i; sleep 1.5; done
./drive $P | head -60
echo "alive: $(pgrep -x Kodama)"; kill $P; sleep 2
defaults read com.felipetrejos.kodo | cut -c1-300 | head -30

echo "=== second launch, opening already seen"
defaults write com.felipetrejos.kodo "settings" -data 7b226861735365656e4f70656e696e67223a747275657d
open $App; sleep 4; P=$(pgrep -x Kodama); echo "pid $P"
for t in "Not Now"; do ./drive $P press "$t"; done
sleep 1; ./tap $P icon; sleep 1; shot 10-panel; ./drive $P | head -70
sleep 2; shot 11-panel-later
./tap $P icon; sleep 1; shot 12-panel-closed
./tap $P icon right; sleep 1; shot 13-icon-menu
./tap $P 30,500; sleep 1
./tap $P icon; sleep 1; ./tap $P 30,500; sleep 1; shot 14-clicked-away
open $App; sleep 2; shot 20-settings; ./drive $P | head -80
for p in Speakers "In Sync" Updates About; do ./drive $P press "$p" && sleep 1.5 && shot 21-settings-${p// /-}; done
echo "cpu and wakeups with Settings open"; top -l 2 -s 3 -pid $P -stats pid,cpu,idlew,mem | tail -1
echo "alive: $(pgrep -x Kodama)"; kill $P; sleep 1
log show --last 5m --style compact --predicate 'process == "Kodama" AND (messageType == error OR messageType == fault)' | cut -c1-220 | tail -40 > out/errors.txt
cp ~/Library/Logs/DiagnosticReports/Kodama* out/ 2>/dev/null; ls out
