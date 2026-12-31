#!/usr/bin/env bash
# Runs the automatic tests at the same time, without a window. Exit code 1 if one fails.
# They run on a private copy with their own user data: your settings are not touched.
#   tests/run_tests.sh            uses the Godot 4.8 editor of GameFactory
#   GODOT=/path tests/run_tests.sh
set -u
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
godot="${GODOT:-$project/../../toolchain/godot/4.8.stable/godot}"
command -v "$godot" >/dev/null || { echo "Godot not found: $godot (set GODOT)"; exit 2; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/project"
tar -C "$project" --exclude=./.git --exclude=./builds --exclude=./.godot/export_credentials.cfg \
	-cf - . | tar -C "$work/project" -xf -

# run NAME TEST [ARGUMENTS FOR THE TEST]
run() {
	local name="$1" test="$2"
	shift 2
	XDG_DATA_HOME="$work/$name" timeout 60 "$godot" --headless --fixed-fps 60 \
		--path "$work/project" "res://tests/$test.tscn" -- "$@" >"$work/$name.log" 2>&1
	echo $? >"$work/$name.code"
}
# Always: files may have changed since the project was last opened. Quick if none did.
timeout 110 "$godot" --headless --path "$work/project" --import >/dev/null 2>&1
names="faces fairness1 fairness2 menu rolls1 rolls2 rolls3 moments1 moments2 moments3"
run faces face_detection_test &
run fairness1 fairness_test D4 D6 D8 D10 &
run fairness2 fairness_test D12 D20 D100 &
run menu flow_test menu &
run rolls1 flow_test rolls D4 D6 &
run rolls2 flow_test rolls D8 D10 D12 &
run rolls3 flow_test rolls D20 D100 &
run moments1 flow_test moments D4 D6 &
run moments2 flow_test moments D20 &
run moments3 flow_test moments D100 &
wait

failed=0
for name in $names; do
	code="$(cat "$work/$name.code")"
	# A script error does not always change the exit code, so the log counts too.
	if [ "$code" != 0 ] || grep -qE 'ERROR|FAIL' "$work/$name.log" || ! grep -q PASS "$work/$name.log"; then
		failed=1
		echo "FAIL $name (exit code $code)"
		sed 's/^/    /' "$work/$name.log" | head -40
	else
		echo "ok   $name: $(grep -m1 PASS "$work/$name.log")"
	fi
done
exit $failed
