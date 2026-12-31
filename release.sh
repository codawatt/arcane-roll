#!/usr/bin/env bash
# Exports Arcane Roll for Android and signs it with your release key.
#   ./release.sh                       key: ~/keys/arcane-roll-release-2.keystore
#   ./release.sh --plain               only the plain dice, for GitHub. Its own app name and ID,
#                                      so that it can be installed beside the full one
#   ./release.sh /path/to/my.keystore  another key (alias: KEY_ALIAS=name)
#
# Android's own signing tool asks for the password. This script never sees or stores it, and
# it does not go through Godot, which breaks on passwords with " $ ` or \ in them.
# Works on a private copy: project, Godot settings and key stay as they are.
set -euo pipefail
project="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
edition=""
if [ "${1:-}" = "--plain" ]; then
	edition="plain"
	shift
fi
key="${1:-$HOME/keys/arcane-roll-release-2.keystore}"
alias="${KEY_ALIAS:-arcaneroll}"
godot="${GODOT:-$project/../../toolchain/godot/4.8.stable/godot}"
sdk="${ANDROID_HOME:-$HOME/Android/Sdk}"
stop() { echo "STOPPED: $*" >&2; exit 1; }

[ -f "$key" ] || stop "no key at $key. README.md, \"Export\", says how to make one"
command -v "$godot" >/dev/null || stop "Godot not found: $godot (set GODOT)"
tools="$(ls -d "$sdk"/build-tools/*/ 2>/dev/null | sort -V | tail -1)"
[ -x "${tools}apksigner" ] || stop "no Android build tools in $sdk (set ANDROID_HOME)"
[ -d "$sdk/temurin-17" ] && export JAVA_HOME="${JAVA_HOME:-$sdk/temurin-17}"
java="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
export JAVA_HOME="$java" PATH="$java/bin:$PATH"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/project" "$work/tmp" "$work/config/godot" "$work/templates"
tar -C "$project" --exclude=./.git --exclude=./builds --exclude=./.godot/export_credentials.cfg \
	-cf - . | tar -C "$work/project" -xf -
if [ "$edition" = "plain" ]; then
	rm -rf "$work/project/assets/dice"
	sed -i -e 's/^\(package\/unique_name=".*\)"$/\1.plain"/' \
		-e 's/^package\/name=.*/package\/name="Arcane Roll Plain"/' "$work/project/export_presets.cfg"
	grep -q '^package/unique_name=".*\.plain"' "$work/project/export_presets.cfg" ||
		stop "could not give the plain version its own ID"
else
	# A plain die is only needed where its carved one is missing.
	for plain in "$work/project/assets/dice_plain"/*/; do
		name="$(basename "$plain")"
		if [ -f "$project/assets/dice/$name/$name.tres" ]; then rm -r "$plain"; fi
	done
fi
version="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$project/project.godot")"

# Export templates: our own without Jolt Physics, then the installed ones, then those in the
# archive of GameFactory. TEMPLATE=/path/to/android_release.apk takes another one.
release="$("$godot" --version | cut -d. -f1-3)"
case "$release" in *.stable) ;; *) release="$("$godot" --version | cut -d. -f1-4)" ;; esac
factory="$project/../../toolchain"
template="${TEMPLATE:-$factory/godot-templates/$release.gamefactory.android.1/android_release.apk}"
if [ ! -f "$template" ]; then
	[ -z "${TEMPLATE:-}" ] || stop "no template at $template"
	template="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$release/android_release.apk"
fi
if [ ! -f "$template" ]; then
	archive="$factory/archives/Godot_v${release/.stable/-stable}_export_templates.tpz"
	[ -f "$archive" ] || stop "no Android export template for Godot $release"
	unzip -q -j "$archive" templates/android_release.apk -d "$work/templates"
	template="$work/templates/android_release.apk"
fi
preset="$work/project/export_presets.cfg"
sed -i -e 's/^package\/signed=.*/package\/signed=false/' \
	-e "s#^custom_template/release=.*#custom_template/release=\"$template\"#" \
	-e "s#^custom_template/debug=.*#custom_template/debug=\"$template\"#" "$preset"
grep -q '^package/signed=false' "$preset" || stop "export_presets.cfg has no package/signed"
# Godot insists on some debug key, even though nothing is signed with it.
keytool -genkeypair -keystore "$work/debug.keystore" -storepass android -alias androiddebugkey \
	-keyalg RSA -dname CN=debug >/dev/null 2>&1
cat >"$work/config/godot/editor_settings-${release%.stable}.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$java"
export/android/android_sdk_path = "$sdk"
export/android/debug_keystore = "$work/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
export/android/shutdown_adb_on_exit = false
SETTINGS

echo "Exporting Arcane Roll $version with Godot $release ..."
run() {
	TMPDIR="$work/tmp" XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" \
		XDG_CACHE_HOME="$work/cache" timeout 600 "$godot" --headless --path "$work/project" "$@"
}
run --import >"$work/import.log" 2>&1 || true
if ! run --export-release Android "$work/unsigned.apk" >"$work/export.log" 2>&1 ||
	[ ! -f "$work/unsigned.apk" ] || grep -q '^ERROR' "$work/export.log"; then
	grep -A3 -E 'ERROR|WARNING' "$work/export.log" >&2 || tail -5 "$work/export.log" >&2
	stop "the export failed"
fi
unzip -l "$work/unsigned.apk" >"$work/contents"
plain="$(sed -n 's#.*assets/dice_plain/\([a-z0-9_]*\)/.*#\1#p' "$work/contents" | sort -u | tr '\n' ' ')"
if [ "$edition" = "plain" ]; then
	if grep -q 'assets/dice/' "$work/contents"; then stop "carved dice in the plain version"; fi
	echo "Dice inside: only the plain ones, as asked."
elif [ -z "$plain" ]; then
	echo "Dice inside: all carved."
else
	echo "NOTE: these dice are only the plain ones, because assets/dice lacks them: $plain"
fi

# Jolt Physics holds two functions of unclear origin, and this app needs no physics.
unzip -q -o "$work/unsigned.apk" 'lib/*' -d "$work/libraries"
if grep -rq JoltPhysicsServer3D "$work/libraries"; then
	echo "NOTE: the engine contains Jolt Physics. Fine for your own phone, not cleared for publishing."
else
	echo "Engine: our own, without Jolt Physics."
fi

echo "Signing with $key"
mkdir -p "$project/builds/android"
result="$project/builds/android/arcane-roll-${edition:+$edition-}$version-$(date +%Y%m%d-%H%M%S).apk"
"${tools}apksigner" sign --ks "$key" --ks-key-alias "$alias" --v4-signing-enabled false \
	--out "$work/signed.apk" "$work/unsigned.apk" || stop "signing failed, nothing was published"
certificate="$("${tools}apksigner" verify --print-certs "$work/signed.apk" |
	sed -n 's/^Signer #1 certificate SHA-256 digest: //p')"
[ -n "$certificate" ] || stop "the signature is not valid"

# Android only accepts an update that has the same certificate as the installed app.
known="$project/builds/android/certificate.sha256"
if [ -f "$known" ] && [ "$(cat "$known")" != "$certificate" ]; then
	stop "this is another key than last time. For a new key on purpose, move $known away"
fi
echo "$certificate" >"$known"
mv "$work/signed.apk" "$result"
echo "DONE, signed and verified: $result"
echo "On a phone connected by USB: $sdk/platform-tools/adb install -r \"$result\""
