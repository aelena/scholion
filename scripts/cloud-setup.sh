#!/bin/bash
# Setup script for the Claude Code cloud environment (Ubuntu 24.04, root).
# Environment network access: Limited, "Allow package managers" on, plus dl.google.com
# under Allowed domains. Must finish in about 5 minutes to be cached.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
SDK=/opt/android-sdk
REL=https://storage.googleapis.com/flutter_infra_release/releases

apt-get update -q
apt-get install -y -q curl git unzip xz-utils jq openjdk-17-jdk-headless \
  clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libsqlite3-dev

( # Flutter: the version CI uses. Change it here and in .github/workflows/ci.yml together.
  curl -fsSL "$REL/stable/linux/flutter_linux_3.50.4-stable.tar.xz" | tar -xJ -C /opt
) & FLUTTER=$!

( # Android command-line tools
  curl -fsSL https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -o /tmp/clt.zip
  mkdir -p $SDK/cmdline-tools
  unzip -q /tmp/clt.zip -d $SDK/cmdline-tools
  mv $SDK/cmdline-tools/cmdline-tools $SDK/cmdline-tools/latest
  yes | $SDK/cmdline-tools/latest/bin/sdkmanager --sdk_root=$SDK --licenses >/dev/null || true
  $SDK/cmdline-tools/latest/bin/sdkmanager --sdk_root=$SDK "platform-tools" >/dev/null
) & ANDROID=$!

wait $FLUTTER
wait $ANDROID
git config --system --add safe.directory /opt/flutter
ln -sf /opt/flutter/bin/flutter /opt/flutter/bin/dart /usr/local/bin/
flutter config --no-analytics --android-sdk $SDK >/dev/null
flutter --version
