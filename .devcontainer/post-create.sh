#!/usr/bin/env bash
set -euo pipefail

# Named volumes mount root-owned the first time.
sudo chown -R vscode:vscode /home/vscode/.claude /home/vscode/.android

# --- Claude Code -------------------------------------------------------------
# Native install, no Node.js: the launcher at ~/.local/bin/claude symlinks into
# ~/.local/share/claude/versions/. Claude Code then checks for updates at startup
# and periodically while running, installing in the background — so this only has
# to establish a current baseline after a rebuild.
#
# The channel passed here becomes the default for those auto-updates:
#   latest — every release as it ships (default)
#   stable — roughly a week behind, skips releases with major regressions
if command -v claude >/dev/null 2>&1; then
    claude update || true
else
    curl -fsSL https://claude.ai/install.sh | bash -s "${CLAUDE_CHANNEL:-latest}"
fi
claude --version || true

# --- Android SDK -------------------------------------------------------------
echo ">> Android SDK: $ANDROID_HOME"
printf '     %s\n' "$ANDROID_HOME"/build-tools/* "$ANDROID_HOME"/platforms/*
adb version | head -n 1

cat <<'EOF'
>> Next:
     make debug                          # luxtheme-debug.apk, no key needed
     make build                          # luxtheme-unsigned.apk, signed on the host
     make test                           # debounce logic, plain JVM
     make connect DEVICE_IP=<device ip>  # adb over the network, once per session
     make run-debug                      # install the debug APK and open the app

   Then: claude   (browser OAuth, once per devcontainer)
EOF
