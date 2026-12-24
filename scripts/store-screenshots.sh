#!/bin/zsh
# The pictures of the App Store's page: StoreScreenshots in the simulator, in each
# language, into build/store/<name>/<language>. Build the scenarios first
# (xcodebuild build-for-testing, docs/release.md).
#   scripts/store-screenshots.sh <simulator's UDID> <name> [language…]
set -u
cd "${0:A:h}/.."
udid=$1 name=$2; shift 2; languages=("$@"); (( $# )) || languages=(en-US ru)
out=build/store/$name; mkdir -p $out
xcrun simctl boot $udid 2>/dev/null; xcrun simctl bootstatus $udid -b >/dev/null
xcrun simctl status_bar $udid override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularMode active --cellularBars 4 --wifiBars 3 --dataNetwork wifi

run() { # <language> <test>
  local bundle=$out/$1-$2.xcresult; rm -rf $bundle
  TEST_RUNNER_ORCINUS_STORE_LANGUAGE=$1 xcodebuild test-without-building -project Orcinus.xcodeproj -scheme Orcinus \
    -destination "id=$udid" -derivedDataPath build/DerivedData -onlyUsePackageVersionsFromResolvedFile \
    -collect-test-diagnostics never -resultBundlePath $bundle -only-testing:OrcinusUITests/StoreScreenshots/$2 > $out/$1-$2.log 2>&1
  local code=$?; grep -E "error: |^Test Case.*(passed|failed)" $out/$1-$2.log | cut -c1-300; return $code
}
[[ -e $out/ready ]] || { run en test1SetUp && touch $out/ready || exit 1; }
for language in $languages; do
  run ${language%%-*} test2Pictures; code=$?
  dir=$out/$language; rm -rf $dir $out/export; mkdir -p $dir
  xcrun xcresulttool export attachments --path $out/${language%%-*}-test2Pictures.xcresult --output-path $out/export >/dev/null
  /usr/bin/python3 -I - $out/export $dir <<'PY'
import json, os, re, shutil, sys
source, target = sys.argv[1:]
for test in json.load(open(os.path.join(source, "manifest.json"))):
    for item in test["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}", "", item["suggestedHumanReadableName"])
        if re.match(r"\d-|failure", name): shutil.copy(os.path.join(source, item["exportedFileName"]), os.path.join(target, name))
PY
  # A tablet's pictures lie on their side with an EXIF note to turn them, which App Store
  # Connect need not read: turned for good by a format without EXIF.
  for picture in $dir/*.png; do
    [[ $(sips -g pixelWidth $picture | awk 'END { print $2 }') == 2064 ]] || continue
    sips -s format bmp $picture --out $out/turn.bmp >/dev/null
    sips -s format png $out/turn.bmp --out $picture >/dev/null; rm $out/turn.bmp
  done
  ls $dir; (( code )) && exit $code
done
exit 0
