#!/usr/bin/env bash
set -euo pipefail

# Ensure ~/.bashrc exists and is sourced in non-interactive shells
touch "$HOME/.bashrc"
sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true

# 1. OpenJDK 25 JRE (required by the Google Cloud Firestore emulator)
JAVA25_HOME="/usr/lib/jvm/java-25-openjdk-$(dpkg --print-architecture)"
if [ ! -x "$JAVA25_HOME/bin/java" ]; then
  sudo DEBIAN_FRONTEND=noninteractive apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openjdk-25-jre-headless
fi
grep -qxF "export JAVA_HOME=\"$JAVA25_HOME\"" "$HOME/.bashrc" || echo "export JAVA_HOME=\"$JAVA25_HOME\"" >> "$HOME/.bashrc"
grep -qxF 'export PATH="$JAVA_HOME/bin:$PATH"' "$HOME/.bashrc" || echo 'export PATH="$JAVA_HOME/bin:$PATH"' >> "$HOME/.bashrc"
export JAVA_HOME="$JAVA25_HOME"
export PATH="$JAVA_HOME/bin:$PATH"

# 2. Google Cloud CLI + Cloud Firestore emulator
if [ ! -x "$HOME/google-cloud-sdk/bin/gcloud" ]; then
  ARCH="$(uname -m)"
  if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
    GCLOUD_TAR="google-cloud-cli-linux-arm.tar.gz"
  else
    GCLOUD_TAR="google-cloud-cli-linux-x86_64.tar.gz"
  fi
  TMP_TAR="$(mktemp /tmp/google-cloud-cli.XXXXXX.tar.gz)"
  trap 'rm -f "$TMP_TAR"' EXIT
  curl -fsSL "https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/${GCLOUD_TAR}" -o "$TMP_TAR"
  tar -xzf "$TMP_TAR" -C "$HOME"
  rm -f "$TMP_TAR"
  trap - EXIT
  "$HOME/google-cloud-sdk/install.sh" --quiet --usage-reporting=false --path-update=false --command-completion=false
fi
grep -qxF 'export PATH="$HOME/google-cloud-sdk/bin:$PATH"' "$HOME/.bashrc" || echo 'export PATH="$HOME/google-cloud-sdk/bin:$PATH"' >> "$HOME/.bashrc"
export PATH="$HOME/google-cloud-sdk/bin:$PATH"

MISSING_COMPONENTS=()
for comp in cloud-firestore-emulator beta; do
  if ! gcloud components list --only-local-state --filter="id=$comp" --format="value(id)" 2>/dev/null | grep -qx "$comp"; then
    MISSING_COMPONENTS+=("$comp")
  fi
done
if [ "${#MISSING_COMPONENTS[@]}" -gt 0 ]; then
  gcloud components install --quiet "${MISSING_COMPONENTS[@]}"
fi

# 3. TypeScript global tooling
if ! command -v tsc >/dev/null 2>&1 || ! command -v tsx >/dev/null 2>&1; then
  npm install -g --no-fund --no-audit typescript tsx
fi

# 4. Python API / lint tools (ruff, pytest)
for pytool in ruff pytest; do
  if ! command -v "$pytool" >/dev/null 2>&1; then
    if command -v pipx >/dev/null 2>&1; then
      pipx install "$pytool"
    else
      python3 -m pip install --user --quiet "$pytool"
    fi
  fi
done
