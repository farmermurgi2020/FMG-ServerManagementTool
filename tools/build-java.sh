#!/usr/bin/env bash
# FMG Server Management - Discord add-on (RM-2): compile java/src into
# FMGServerManagementDiscord/42/media/java/FMGServerManagementDiscord.jar, then draw the sample posters for the Workbench.
#   tools/build-java.sh            build + draw previews (tools/workbench/java-previews, git-ignored)
#   tools/build-java.sh --no-draw  build only
# JDK 25 (same major as the game's jre64). No game JAR needed: the add-on reaches the game by reflection only.
# Bundled in the JAR: java/res/fonts (4 OFL fonts), the RNGesus gem layers (tools/workbench/gems) and the FMG brand
# art for the Default theme (java/res/art: the FMG badge and the three Fates; owner, 2026-12-12: fine for the public repo).
# File dates are pinned (jar --date), so the same source gives the same JAR hash: ZombieBuddy asks players to
# approve an unsigned JAR once per new hash.
set -u
cd "$(dirname "$0")/.." || exit 1
JDK="${JDK:-$USERPROFILE/tools/jdk25}"
OUTJAR="${OUTJAR:-FMGServerManagementDiscord/42/media/java/FMGServerManagementDiscord.jar}"   # OUTJAR=... builds elsewhere (e.g. while a test run has the JAR open)
BUILD="${TEMP:-/tmp}/fmg_smdiscord_java"
[ -f "$JDK/bin/javac.exe" ] || { echo "  missing: $JDK/bin/javac.exe"; exit 1; }

# Main.VERSION = add-on version of the last Java change; may be older than mod.info modversion, never newer.
jv=$(grep -o 'VERSION = "[^"]*"' java/src/fmg/smdiscord/Main.java | cut -d'"' -f2)
mv=$(grep -o '^modversion=[^[:space:]]*' FMGServerManagementDiscord/42/mod.info | cut -d= -f2)
newest=$(printf '%s\n%s\n' "$jv" "$mv" | sort -V | tail -1)
[ "$newest" = "$mv" ] || { echo "  Main.VERSION $jv is newer than mod.info modversion $mv"; exit 1; }

rm -rf "$BUILD"; mkdir -p "$BUILD/classes/fonts" "$BUILD/classes/gems" "$(dirname "$OUTJAR")"
cp java/res/fonts/*.ttf java/res/fonts/OFL-*.txt "$BUILD/classes/fonts/"
cp tools/workbench/gems/aura_*.png "$BUILD/classes/gems/"
mkdir -p "$BUILD/classes/art" && cp java/res/art/* "$BUILD/classes/art/"
mapfile -t SRC < <(find java/src -name '*.java' | sort)
"$JDK/bin/javac.exe" --release 25 -encoding UTF-8 -Xlint:-options -d "$(cygpath -w "$BUILD/classes")" "${SRC[@]}" \
    || { echo "  javac failed"; exit 1; }
before=$(md5sum "$OUTJAR" 2>/dev/null | cut -d' ' -f1)
"$JDK/bin/jar.exe" --create --file "$OUTJAR" --date=2026-01-01T00:00:00Z -C "$(cygpath -w "$BUILD/classes")" . \
    || { echo "  jar failed"; exit 1; }
after=$(md5sum "$OUTJAR" | cut -d' ' -f1)
size=$(( $(wc -c < "$OUTJAR") / 1024 ))
if [ "$before" = "$after" ]; then echo "  JAR unchanged (${size} KB)"; else echo "  JAR rebuilt (${size} KB, new hash: players approve it once)"; fi

[ "${1:-}" = "--no-draw" ] && exit 0
OUT="tools/workbench/java-previews"
"$JDK/bin/java.exe" -Djava.awt.headless=true -cp "$(cygpath -w "$OUTJAR")" fmg.smdiscord.LocalRun \
    --render "$(cygpath -w tools/poster-samples.json)" "$(cygpath -w "$OUT")" --art "$(cygpath -w tools/workbench/local-art/thunderdome.png)" \
    || { echo "  drawing the previews failed"; exit 1; }
