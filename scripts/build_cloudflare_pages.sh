#!/usr/bin/env bash
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  flutter_root="${FLUTTER_ROOT:-/tmp/flutter}"
  if [[ ! -x "$flutter_root/bin/flutter" ]]; then
    git clone --depth 1 --branch stable https://github.com/flutter/flutter.git "$flutter_root"
  fi
  export PATH="$flutter_root/bin:$PATH"
fi

flutter --version
cd frontend
flutter pub get
flutter build web --release --base-href=/workspace/
