#!/bin/sh
# patchcat - decode / rebuild+zipalign+sign an Android APK, with an auto-created keystore.
# by @pqzin_sec · https://pqzin.com
#
#   patchcat.sh decode <app.apk> [out_dir]     # disassemble to edit smali
#   patchcat.sh build  <decoded_dir> [out.apk] # build + zipalign + sign
#   patchcat.sh config                         # show saved config (.env next to the script)
#
# Tools (apktool, zipalign, apksigner) are resolved from $PATH or the Android SDK. If one is
# missing you are asked for its path (on a terminal), shown how to install it, and the answer
# is saved to .env so you don't set it again.
#
# Config (env vars, or persisted in <script_dir>/.env):
#   $APKTOOL            apktool command, or path to apktool.jar
#   $ANDROID_HOME / $ANDROID_SDK_ROOT   Android SDK (for zipalign/apksigner)
#   $PATCHCAT_KEYSTORE        keystore file  (default: ./patchcat.keystore in the current dir)
#   $PATCHCAT_KEYSTORE_PASS   store/key password            (default: android)
#   $PATCHCAT_KEYSTORE_ALIAS  key alias                     (default: patchcat)
set -eu

src="$0"
while [ -h "$src" ]; do
  d=$(cd -P "$(dirname "$src")" && pwd); src=$(readlink "$src")
  case "$src" in /*) ;; *) src="$d/$src" ;; esac
done
SCRIPT_DIR=$(cd -P "$(dirname "$src")" && pwd)
ENVFILE="$SCRIPT_DIR/.env"
[ -f "$ENVFILE" ] && . "$ENVFILE"

KS="${PATCHCAT_KEYSTORE:-patchcat.keystore}"
KS_PASS="${PATCHCAT_KEYSTORE_PASS:-android}"
KS_ALIAS="${PATCHCAT_KEYSTORE_ALIAS:-patchcat}"

die() { echo "patchcat: $*" >&2; exit 1; }

persist() {
  tmp="$(mktemp)"
  [ -f "$ENVFILE" ] && grep -v "\${$1:=" "$ENVFILE" > "$tmp" 2>/dev/null || true
  printf ': "${%s:=%s}"\n' "$1" "$2" >> "$tmp"
  mv "$tmp" "$ENVFILE"
  echo "patchcat: saved $1 to $ENVFILE"
}

ask() {
  [ -t 0 ] && [ -t 2 ] || return 0
  printf '%s' "$1" >&2
  read -r a || a=""
  printf '%s' "$a"
}

resolve_apktool() {
  [ -n "${APKTOOL:-}" ] && return 0
  if command -v apktool >/dev/null 2>&1; then APKTOOL=apktool; return 0; fi
  a=$(ask 'apktool not found. Path to apktool/apktool.jar (Enter for install help): ')
  if [ -n "$a" ]; then
    [ -e "$a" ] || die "not found: $a"
    APKTOOL="$a"; persist APKTOOL "$a"; return 0
  fi
  cat >&2 <<'EOF'
patchcat: apktool is required. Install it with one of:
  brew install apktool              # macOS / Linuxbrew
  sudo apt install apktool          # Debian/Ubuntu
  # or the official wrapper + jar: https://apktool.org/docs/install
Then re-run, or set  APKTOOL=/path/to/apktool.jar
EOF
  exit 1
}

run_apktool() {
  case "$APKTOOL" in
    *.jar) command -v java >/dev/null 2>&1 || die "java not found (needed for apktool.jar)"
           java -jar "$APKTOOL" "$@" ;;
    *)     "$APKTOOL" "$@" ;;
  esac
}

find_buildtool() {
  t="$1"
  if command -v "$t" >/dev/null 2>&1; then command -v "$t"; return 0; fi
  for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [ -n "$sdk" ] && [ -d "$sdk/build-tools" ] || continue
    bt=$(ls -1 "$sdk/build-tools" 2>/dev/null | sort -V | tail -1)
    [ -n "$bt" ] && [ -x "$sdk/build-tools/$bt/$t" ] && { echo "$sdk/build-tools/$bt/$t"; return 0; }
  done
  return 1
}

resolve_buildtool() {
  t="$1"
  p=$(find_buildtool "$t") && { echo "$p"; return 0; }
  a=$(ask "$t not found. Path to your Android SDK (or to $t itself; Enter for install help): ")
  if [ -n "$a" ]; then
    if [ -d "$a/build-tools" ]; then
      ANDROID_HOME="$a"; persist ANDROID_HOME "$a"
      p=$(find_buildtool "$t") && { echo "$p"; return 0; }
    fi
    [ -x "$a" ] && { echo "$a"; return 0; }
    die "could not find $t via: $a"
  fi
  cat >&2 <<EOF
patchcat: $t is part of the Android SDK build-tools. Install with:
  sdkmanager "build-tools;34.0.0"               # needs Android cmdline-tools
  brew install --cask android-commandlinetools  # macOS
Then set  ANDROID_HOME=/path/to/Android/sdk  and re-run.
EOF
  exit 1
}

ensure_keystore() {
  [ -f "$KS" ] && return 0
  command -v keytool >/dev/null 2>&1 || die "keytool not found (ships with the JDK)"
  mkdir -p "$(dirname "$KS")"
  echo "patchcat: creating debug keystore at $KS"
  keytool -genkeypair -v -keystore "$KS" -alias "$KS_ALIAS" \
    -storepass "$KS_PASS" -keypass "$KS_PASS" \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=patchcat" >/dev/null 2>&1 \
    || die "failed to create keystore"
}

cmd_decode() {
  [ $# -ge 1 ] || die "usage: patchcat.sh decode <app.apk> [out_dir]"
  [ -f "$1" ] || die "apk not found: $1"
  resolve_apktool
  out="${2:-${1%.apk}}"
  run_apktool d -f "$1" -o "$out"
  echo "patchcat: decoded to $out  (edit smali, then: patchcat.sh build \"$out\")"
}

cmd_build() {
  [ $# -ge 1 ] || die "usage: patchcat.sh build <decoded_dir> [out.apk]"
  [ -d "$1" ] || die "decoded dir not found: $1"
  resolve_apktool
  ZIPALIGN=$(resolve_buildtool zipalign)
  APKSIGNER=$(resolve_buildtool apksigner)
  ensure_keystore
  dir="${1%/}"
  out="${2:-${dir}-patched.apk}"
  raw="$(mktemp -u)-raw.apk"; aln="$(mktemp -u)-aln.apk"
  trap 'rm -f "$raw" "$aln"' EXIT

  echo "patchcat: build..."   ; run_apktool b "$dir" -o "$raw"
  echo "patchcat: zipalign..."; "$ZIPALIGN" -f -p 4 "$raw" "$aln"
  echo "patchcat: sign..."    ; "$APKSIGNER" sign --ks "$KS" --ks-pass "pass:$KS_PASS" --key-pass "pass:$KS_PASS" --out "$out" "$aln" 2>/dev/null
  rm -f "$out.idsig"
  "$APKSIGNER" verify "$out" >/dev/null 2>&1 || die "verification failed for $out (build/sign broke)"
  echo "patchcat: done -> $out"
}

cmd_config() {
  echo "config file: $ENVFILE"
  if [ -f "$ENVFILE" ]; then echo "---"; cat "$ENVFILE"
  else echo "(none yet - it is created when you point patchcat at a tool)"; fi
}

[ $# -ge 1 ] || { sed -n '2,18p' "$0"; exit 1; }
sub="$1"; shift
case "$sub" in
  d|decode)       cmd_decode "$@" ;;
  b|build)        cmd_build  "$@" ;;
  config)         cmd_config ;;
  -h|--help|help) sed -n '2,18p' "$0" ;;
  *) die "unknown command: $sub (use decode|build|config)" ;;
esac
