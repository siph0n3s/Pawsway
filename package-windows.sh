#!/bin/bash
set -eu
cd "$(dirname "$0")/Windows"
# Explicit paths keep custom skins and local settings out of the release.
files=(Start.cmd Pawsway.cs Behavior.cs Appearance.cs SystemEvents.cs EventArt.png Desktop.cs Pawsway.manifest Reactions.bin README.txt)
for skin in Mint Peach Lilac Frost FemmeSoule; do
    for action in Idle Run Sleep Sit Dance Drink Grabbed Carry Dangle; do
        files+=("Skins/$skin/$action.png")
    done
done
files+=(Skins/FemmeSoule/{ExtraA,ExtraB,Climb,Jump,Fall,Land,Stretch,Wave,SitDown,Rise,Startle,Sulk,Listen}.png)
archive=../Pawsway-Windows11.zip
zip -q -FS -MM "$archive" "${files[@]}"
unzip -tq "$archive"
