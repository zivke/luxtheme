#!/bin/sh
# Builds Lux Theme without Gradle or Android Studio.
#
#   ./build.sh           luxtheme-unsigned.apk, the release build. It's signed elsewhere (README.md, Signing).
#   ./build.sh --debug   luxtheme-debug.apk, signed with a throwaway key. Its package is app.luxtheme.debug, so it
#                        installs next to the release instead of over it.
#
# The tools come from one of:
#   ANDROID_HOME=/path/to/sdk   Android SDK with platform android-30 and build-tools 35 or newer
#   TOOLS=/path/to/dir          loose files: aapt2, android-30.jar, d8.jar, d8deps/*.jar, apksig.jar
#
# STRICT=1 turns compiler warnings into errors (`make check`).
set -eu
cd "$(dirname "$0")"

case "${1:-}" in
    "") DEBUG="" ;;
    --debug) DEBUG=1 ;;
    *)
        echo "usage: ./build.sh [--debug]" >&2; exit 1
        ;;
esac

if [ -n "${TOOLS:-}" ]; then
    AAPT2="$TOOLS/aapt2"
    ANDROID_JAR="$TOOLS/android-30.jar"
    D8_CP="$TOOLS/d8.jar"
    for jar in "$TOOLS"/d8deps/*.jar; do
        if [ -f "$jar" ]; then D8_CP="$D8_CP:$jar"; fi
    done
    APKSIG_JAR="$TOOLS/apksig.jar"
else
    SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
    if [ -z "$SDK" ]; then
        echo "Set ANDROID_HOME to an Android SDK, or TOOLS (see README.md)." >&2
        exit 1
    fi
    # Newest installed build-tools unless BUILD_TOOLS names a directory.
    BUILD_TOOLS="${BUILD_TOOLS:-$(printf '%s\n' "$SDK"/build-tools/*/ | sort -V | tail -n 1)}"
    BUILD_TOOLS="${BUILD_TOOLS%/}"
    AAPT2="$BUILD_TOOLS/aapt2"
    ANDROID_JAR="$SDK/platforms/android-30/android.jar"
    D8_CP="$BUILD_TOOLS/lib/d8.jar"
    APKSIG_JAR="$BUILD_TOOLS/lib/apksigner.jar"
fi
for f in "$AAPT2" "$ANDROID_JAR" "${D8_CP%%:*}" "$APKSIG_JAR"; do
    if [ ! -f "$f" ]; then
        echo "Missing: $f" >&2
        exit 1
    fi
done

rm -rf build && mkdir -p build/gen build/classes build/dex build/tools

"$AAPT2" compile --dir res -o build/res.zip
"$AAPT2" link -o build/base.apk -I "$ANDROID_JAR" ${DEBUG:+--rename-manifest-package app.luxtheme.debug} \
    --manifest AndroidManifest.xml --java build/gen build/res.zip

find src build/gen -name '*.java' >build/sources.txt
# --release 8 supplies the lambda bootstrap classes that android.jar leaves out.
javac -Xlint:all,-options ${STRICT:+-Werror} --release 8 -classpath "$ANDROID_JAR" \
    -d build/classes @build/sources.txt

find build/classes -name '*.class' >build/classes.txt
java -cp "$D8_CP" com.android.tools.r8.D8 --release --min-api 29 \
    --lib "$ANDROID_JAR" --output build/dex @build/classes.txt

python3 tools/package.py build/base.apk build/dex/classes.dex build/unsigned.apk

if [ -z "$DEBUG" ]; then
    cp build/unsigned.apk luxtheme-unsigned.apk
    ls -l luxtheme-unsigned.apk
    exit 0
fi

# Android's usual debug key: worth nothing, so it may live in the container.
DEBUG_KEY="$HOME/.android/debug.keystore"
if [ ! -f "$DEBUG_KEY" ]; then
    mkdir -p "$HOME/.android"
    keytool -genkeypair -keystore "$DEBUG_KEY" -storepass android -keypass android -alias androiddebugkey \
        -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
fi
javac -Xlint:all ${STRICT:+-Werror} -cp "$APKSIG_JAR" -d build/tools tools/Sign.java
java -cp "$APKSIG_JAR:build/tools" Sign "$DEBUG_KEY" androiddebugkey android build/unsigned.apk luxtheme-debug.apk
ls -l luxtheme-debug.apk
