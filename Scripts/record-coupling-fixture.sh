#!/bin/sh
#
#  record-coupling-fixture.sh
#  SwiftStats
#
#  Regenerates Tests/Fixtures/Coupling/Recorded/index: what the T1 build and
#  the index store give for the Coupling fixture (M7b, design §9.1
#  "Recordings"), run the way the build and index collectors run them (M7
#  design §1.3 and §1.4). It follows record-index-fixture.sh's steps 1–3
#  and 9; the Coupling fixture has no dependency, no outskirts run and no
#  stale, failing or Diff case.
#  The fixture is built in a copy in the work directory, never in
#  Tests/Fixtures. The copy is of the fixture's files as
#  `git ls-files --cached --others --exclude-standard` lists them, so an
#  uncommitted fixture edit is recorded and ignored junk isn't; `Recorded/`
#  and any `.build`, `.swiftstats` or `.swiftpm` folder are left out too.
#
#  Usage: Scripts/record-coupling-fixture.sh <new work directory outside the repository>
#  The work directory must be new or empty: SwiftPM caches compiled
#  manifests by their path, and a build whose manifests come from the cache
#  prints none of the manifest-command lines the recording should hold.
#
#  Steps, in the work directory:
#    1. copies Coupling;
#    2. the T1 describe (`swift package --scratch-path <build> describe
#       --type json`, the scratch path first) and M7 design §1.4's build,
#       with <build> the real path of Coupling/.swiftstats/index-build and
#       `swift` the toolchain's own (found from `swift -print-target-info`,
#       as the build session finds it);
#    3. `python3 -I -B Scripts/index-check.py dump` of the store.
#
#  Recorded files, in Tests/Fixtures/Coupling/Recorded/index/:
#    build.stdout, build.stderr   the build's standard output (the -v task
#                                 log) and standard error (timings and
#                                 diagnostics)
#    describe.json                the T1 describe
#    reader.json                  the dump of the build's store
#    toolchain.txt                `toolchain: <the first line of swift
#                                 --version>` and `.swift-version: <text>`
#                                 or `absent`, as the build's options say
#  In the recorded text the package root becomes @ROOT@, its scratch path
#  @BUILD@ and the toolchain (the folder holding usr/bin/swift)
#  @TOOLCHAIN@; the fakes and RecordedIndexSource put them back. Three more
#  appear only in the build's output: @PARENT@, the root's parent folder
#  (Swift Build runs its tasks there), @TMP@, the temporary folder ($TMPDIR,
#  where SwiftPM compiles manifests), and @DEVELOPER@, the real path of
#  `xcode-select -p`, replaced after the toolchain, which is usually inside
#  it. Each is also replaced as spelled without /private. A dump's
#  `modified` dates are the unit files' own, so a re-recorded dump differs
#  there even when nothing else did, as do the timings, the manifests'
#  temporary folder names and the build description's signature in the
#  build's output.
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
tmp="$(cd "${TMPDIR:-/tmp}" && pwd -P)"

recorded="$repository/Tests/Fixtures/Coupling/Recorded/index"
checker="$repository/Scripts/index-check.py"

# Copies the fixture folder `$1` (relative to the repository) to `$2`, as
# `git ls-files --cached --others --exclude-standard` lists its files, but
# Recorded/ and build folders.
copy_fixture() {
    source="$1"
    destination="$2"
    rm -rf "$destination"
    mkdir -p "$destination"
    git -C "$repository" -c core.quotePath=false ls-files --cached --others --exclude-standard -- "$source" |
        while IFS= read -r file; do
            relative="${file#"$source"/}"
            case "$relative" in
                Recorded/* | .build/* | */.build/* | .swiftstats/* | */.swiftstats/* | .swiftpm/* | */.swiftpm/*)
                    continue
                    ;;
            esac
            [ -f "$repository/$file" ] || continue
            mkdir -p "$destination/$(dirname "$relative")"
            cp "$repository/$file" "$destination/$relative"
        done
}

# The real path of `$1`, which must exist.
real_path() {
    python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

# `$1` escaped for a sed regular expression.
pattern() {
    printf '%s' "$1" | sed 's/[][\.*^$#+?(){}|]/\\&/g'
}

# `$1` without a leading /private, as a path through /tmp is spelled.
unprivate() {
    printf '%s' "${1#/private}"
}

# Standard input with the case's paths redacted: `$1` the package root, `$2`
# its scratch, the root's parent, the temporary folder, the toolchain and
# the developer folder; each but the last two also as spelled without
# /private. The scratch goes first (it is inside the root), then the root
# and its parent, each only where its last component ends; the toolchain
# goes before the developer folder, which usually holds it.
redact() {
    set -- "$1" "$2" "$(dirname "$1")"
    sed -E \
        -e "s#$(pattern "$2")#@BUILD@#g" \
        -e "s#$(pattern "$(unprivate "$2")")#@BUILD@#g" \
        -e "s#$(pattern "$1")([^A-Za-z0-9_.-]|\$)#@ROOT@\\1#g" \
        -e "s#$(pattern "$(unprivate "$1")")([^A-Za-z0-9_.-]|\$)#@ROOT@\\1#g" \
        -e "s#$(pattern "$3")([^A-Za-z0-9_.-]|\$)#@PARENT@\\1#g" \
        -e "s#$(pattern "$(unprivate "$3")")([^A-Za-z0-9_.-]|\$)#@PARENT@\\1#g" \
        -e "s#$(pattern "$tmp")#@TMP@#g" \
        -e "s#$(pattern "$(unprivate "$tmp")")#@TMP@#g" \
        -e "s#$(pattern "$toolchain")#@TOOLCHAIN@#g" \
        -e "s#$(pattern "$developer")([^A-Za-z0-9_.-]|\$)#@DEVELOPER@\\1#g"
}

# 1. The copy.
coupling="$work/Coupling"
copy_fixture Tests/Fixtures/Coupling "$coupling"
mkdir -p "$coupling/.swiftstats/index-build"
build="$(real_path "$coupling/.swiftstats/index-build")"
cd "$coupling"

# The toolchain, found as the build session finds it: the swift on PATH,
# asked in the package root (where swiftly reads .swift-version), names its
# runtime resources, beside which sit the library and the toolchain's own
# swift.
resources="$(swift -print-target-info | plutil -extract paths.runtimeResourcePath raw -o - -)"
toolchain="$(cd "$resources/../../.." && pwd -P)"
swift="$toolchain/usr/bin/swift"
library="$(cd "$resources/.." && pwd -P)/libIndexStore.dylib"
if [ ! -x "$swift" ] || [ ! -f "$library" ]; then
    echo "error: no swift or libIndexStore.dylib in $toolchain" >&2
    exit 1
fi
# The developer folder the build's SDK and plugin servers come from.
developer="$(real_path "$(xcode-select -p)")"
version="$("$swift" --version 2>/dev/null | sed -n '/./{p;q;}')"
if [ -f "$coupling/.swift-version" ]; then
    pin="$(tr -d '\n' < "$coupling/.swift-version")"
else
    pin=absent
fi

# 2. The describe and M7 design §1.4's build.
"$swift" package --scratch-path "$build" describe --type json > "$build/swiftstats-describe.json"
cp "$build/swiftstats-describe.json" "$work/describe.json"
code=0
"$swift" build --build-tests --build-system swiftbuild -c debug -v --no-color-diagnostics --manifest-cache none \
    --scratch-path "$build" \
    -Xswiftc -index-include-locals \
    -Xswiftc -Xfrontend -Xswiftc -debug-time-function-bodies \
    -Xswiftc -Xfrontend -Xswiftc -debug-time-expression-type-checking \
    -Xswiftc -Xfrontend -Xswiftc -debug-diagnostic-names \
    < /dev/null > "$work/build.stdout" 2> "$work/build.stderr" || code=$?
if [ "$code" -ne 0 ]; then
    tail -n 20 "$work/build.stderr" >&2
    echo "error: the Coupling fixture's build failed" >&2
    exit 1
fi

# 3. The dump.
python3 -I -B "$checker" dump "$build/out" "$library" "$build/swiftstats-describe.json" "$coupling" \
    --output "$work/reader.json"

# 9. The recorded files, redacted.
rm -rf "$recorded"
mkdir -p "$recorded"
for file in build.stdout build.stderr describe.json reader.json; do
    redact "$coupling" "$build" < "$work/$file" > "$recorded/$file"
done
printf 'toolchain: %s\n.swift-version: %s\n' "$version" "$pin" > "$recorded/toolchain.txt"

# Nothing recorded may name this machine's paths or its user.
if grep -r -l -F -e "$work" -e "$(unprivate "$work")" -e "$HOME" -e "$(basename "$HOME")" -e '/Users/' \
    -e '/private/' -e '/tmp/' -e '/var/folders/' -e '/Applications/' -e '\/' "$recorded"; then
    echo "error: the files above hold paths of this machine" >&2
    exit 1
fi
echo "recorded $(ls "$recorded" | wc -l | tr -d ' ') files in $recorded"
