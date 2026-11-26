#!/usr/bin/env bash
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.47.1}"
API_BASE_URL="${API_BASE_URL:-http://127.0.0.1:8000}"
FLUTTER_HOME="$HOME/flutter-sdk"

if [ ! -x "$FLUTTER_HOME/bin/flutter" ]; then
  curl -fsSL -o /tmp/flutter.tar.xz \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  tar -xf /tmp/flutter.tar.xz -C "$HOME"
  mv "$HOME/flutter" "$FLUTTER_HOME"
fi

export PATH="$FLUTTER_HOME/bin:$PATH"
git config --global --add safe.directory "$FLUTTER_HOME" || true

flutter --version
flutter config --enable-web
flutter pub get
flutter build web --release --dart-define=API_BASE_URL="${API_BASE_URL}"
