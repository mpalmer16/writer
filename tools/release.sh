#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: tools/release.sh [--commit "message"] [--skip-build] [--skip-deploy]

Builds the macOS release app and copies it to /Applications/Writer.app.
Optionally commits staged changes with the provided message.
EOF
}

commit_message=""
skip_build="false"
skip_deploy="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --commit)
      commit_message="${2:-}"
      shift 2
      ;;
    --skip-build)
      skip_build="true"
      shift
      ;;
    --skip-deploy)
      skip_deploy="true"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      usage
      exit 1
      ;;
  esac
done

if [[ -n "$commit_message" ]]; then
  git add -A
  git commit -m "$commit_message"
fi

if [[ "$skip_build" != "true" ]]; then
  flutter build macos --release
fi

if [[ "$skip_deploy" != "true" ]]; then
  rm -rf /Applications/Writer.app
  cp -R build/macos/Build/Products/Release/Writer.app /Applications/Writer.app
fi
