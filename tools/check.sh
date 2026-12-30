#!/usr/bin/env bash
# Everything that can be checked without an Android SDK or a phone. Run before every push: bash tools/check.sh
#   1. core-tests on a plain JDK
#   2. all sources (and the emulator test) compiled against the Android framework classes, with a stub R class
#   3. calls newer than minSdk 29, for reading: each must sit behind an SDK_INT check (a warning, not a failure)
#   4. no lambdas or method references (CLAUDE.md)
# A JDK is downloaded when none is installed. Downloads (up to about 400 MB, once) go to $ANDROID_APP_TOOLS, default
# ~/.cache/android-app-tools, and serve every app. Not caught here: res/, the manifest and Gradle, only by a build.
set -uo pipefail
cd "$(dirname "$0")/.."
TOOLS=${ANDROID_APP_TOOLS:-$HOME/.cache/android-app-tools}
OUT=build/check
mkdir -p "$TOOLS"
bad=0

get() {  # $1 = file, then the addresses to try in order
  local f=$1 u; shift
  [ -s "$f" ] && return 0
  for u in "$@"; do
    if curl -sSfL --retry 2 -o "$f.part" "$u"; then mv "$f.part" "$f"; return 0; fi
    rm -f "$f.part"
  done
  return 1
}

if ! command -v javac >/dev/null; then
  if [ ! -x "$TOOLS/jdk/bin/javac" ]; then
    case $(uname -m) in aarch64|arm64) arch=aarch64 ;; *) arch=x64 ;; esac
    echo "no JDK here: downloading Temurin 21"
    get "$TOOLS/jdk.tgz" "https://api.adoptium.net/v3/binary/latest/21/ga/linux/$arch/jdk/hotspot/normal/eclipse" \
      || { echo "FAIL: cannot download a JDK"; exit 1; }
    mkdir -p "$TOOLS/jdk"
    tar xzf "$TOOLS/jdk.tgz" -C "$TOOLS/jdk" --strip-components=1 && rm "$TOOLS/jdk.tgz"
  fi
  export PATH="$TOOLS/jdk/bin:$PATH"
fi

echo "== core tests"
bash core-tests/run.sh || bad=1

ns=$(sed -n "s/.*namespace '\(.*\)'.*/\1/p" app/build.gradle)
rm -rf "$OUT"; mkdir -p "$OUT/stub"
src=(app/src/main/java)
[ -d app/src/androidTest/java ] && src+=(app/src/androidTest/java)
find "${src[@]}" -name '*.java' > "$OUT/files"
# R, from the way the code uses it
grep -rhoE '(^|[^.A-Za-z0-9_])R\.[a-z]+\.[A-Za-z0-9_]+' "${src[@]}" | sed 's/^[^R]//' | sort -u | awk -F. -v ns="$ns" '
  { f[$2] = f[$2] "    public static final int " $3 " = 0;\n" }
  END { print "package " ns ";\npublic final class R {"; for (k in f) printf "  public static final class %s {\n%s  }\n", k, f[k]; print "}" }' > "$OUT/stub/R.java"

compile() {  # $1 = framework jar, $2 = log
  rm -rf "$OUT/classes"; mkdir -p "$OUT/classes"
  javac -nowarn -Xlint:-options -Xmaxerrs 1000 -source 8 -target 8 -encoding UTF-8 -cp "$1:app/libs/*" -d "$OUT/classes" "$OUT/stub/R.java" "@$OUT/files" > "$2" 2>&1
}

GH=https://raw.githubusercontent.com/Sable/android-platforms/master
echo "== compile against Android 15"
if get "$TOOLS/android-35.jar" "$GH/android-35/android.jar" \
    https://repo1.maven.org/maven2/org/robolectric/android-all/15-robolectric-13954326/android-all-15-robolectric-13954326.jar; then
  if compile "$TOOLS/android-35.jar" "$OUT/35.log"; then echo "compile OK"; else cat "$OUT/35.log"; bad=1; fi
  if [ $bad = 0 ] && get "$TOOLS/android-29.jar" "$GH/android-29/android.jar"; then
    if ! compile "$TOOLS/android-29.jar" "$OUT/29.log"; then
      echo "== newer than Android 10: check that each is behind Build.VERSION.SDK_INT"
      grep -A1 'error:' "$OUT/29.log" | grep -v '^--'
    fi
  fi
else
  echo "SKIPPED: cannot download the framework classes; read the code carefully, Actions will compile it"
fi

echo "== no lambdas"
# comments and text in quotes are dropped first
if xargs -d '\n' perl -ne 's/"(\\.|[^"\\])*"//g; s{//.*}{}; next if /^\s*\*/ || m{^\s*/\*}; if (/->|::/) { print "$ARGV:$.: $_"; $n = 1 } close ARGV if eof; END { exit($n ? 1 : 0) }' < "$OUT/files"; then
  echo "none"
else
  echo "FAIL: use anonymous classes"; bad=1
fi

[ $bad = 0 ] && echo "CHECK OK" || echo "CHECK FAILED"
exit $bad
