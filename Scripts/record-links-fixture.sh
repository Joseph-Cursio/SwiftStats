#!/bin/sh
#
#  record-links-fixture.sh
#  SwiftStats
#
#  Regenerates Tests/Fixtures/Links/Recorded/index: the index store the
#  coverage build of the Links fixture writes (issue 57), built the way the
#  coverage collector builds (`CoverageSession`), and the package as
#  `swift package describe` gives it. The fixture is built in a copy in the
#  work directory, never in Tests/Fixtures.
#
#  Usage: Scripts/record-links-fixture.sh <new work directory outside the repository>
#
#  Recorded files, in Tests/Fixtures/Links/Recorded/index/:
#    describe.json    the describe
#    reader.json      `index-check.py dump` of the build's store
#  In them the package root becomes @ROOT@, its scratch path @BUILD@ and the
#  toolchain (the folder holding usr/bin/swift) @TOOLCHAIN@;
#  RecordedIndexSource puts them back. A dump's `modified` dates are the unit
#  files' own, so a re-recorded dump differs there even when nothing else did.
#

set -eu

repository="$(cd "$(dirname "$0")/.." && pwd -P)"

if [ $# -ne 1 ]; then
    echo "usage: $0 <new work directory outside the repository>" >&2
    exit 64
fi
if [ -e "$1" ] && [ -n "$(ls -A "$1")" ]; then
    echo "error: $1 isn't empty; record into a new folder" >&2
    exit 64
fi
mkdir -p "$1"
work="$(cd "$1" && pwd -P)"
case "$work/" in
    "$repository/"*)
        echo "error: $work is inside the repository; build the fixture elsewhere" >&2
        exit 64
        ;;
esac

fixture="$repository/Tests/Fixtures/Links"
recorded="$fixture/Recorded/index"
links="$work/Links"
build="$links/.swiftstats/coverage-build"
mkdir -p "$build"
cp -R "$fixture/Package.swift" "$fixture/Sources" "$fixture/Tests" "$links/"
cd "$links"

resources="$(swift -print-target-info | plutil -extract paths.runtimeResourcePath raw -o - -)"
toolchain="$(cd "$resources/../../.." && pwd -P)"
swift="$toolchain/usr/bin/swift"
library="$(cd "$resources/.." && pwd -P)/libIndexStore.dylib"

"$swift" package --scratch-path "$build" describe --type json > "$work/describe.json"
"$swift" build --build-tests --build-system swiftbuild --enable-code-coverage --scratch-path "$build" < /dev/null
python3 -I -B "$repository/Scripts/index-check.py" dump "$build/out" "$library" "$work/describe.json" "$links" \
    --output "$work/reader.json"

# `$1` escaped for a sed regular expression.
pattern() {
    printf '%s' "$1" | sed 's/[][\.*^$#+?(){}|]/\\&/g'
}

rm -rf "$recorded"
mkdir -p "$recorded"
for file in describe.json reader.json; do
    sed -E \
        -e "s#$(pattern "$build")#@BUILD@#g" \
        -e "s#$(pattern "$links")([^A-Za-z0-9_.-]|\$)#@ROOT@\\1#g" \
        -e "s#$(pattern "$toolchain")#@TOOLCHAIN@#g" \
        "$work/$file" > "$recorded/$file"
done

# Nothing recorded may name this machine's paths or its user.
if grep -r -l -F -e "$work" -e "$HOME" -e "$(basename "$HOME")" -e '/Users/' -e '/private/' -e '/tmp/' \
    -e '/var/folders/' -e '/Applications/' -e '\/' "$recorded"; then
    echo "error: the files above hold paths of this machine" >&2
    exit 1
fi
echo "recorded $(ls "$recorded" | wc -l | tr -d ' ') files in $recorded"
