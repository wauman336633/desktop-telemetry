#!/usr/bin/env bash
set -euo pipefail

REPO="${REPO:-wauman336633/desktop-telemetry}"
APP_NAME="DesktopTelemetry"
REQUESTED_VERSION="${VERSION:-latest}"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: DesktopTelemetry は macOS 専用アプリです。" >&2
  exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" != "arm64" ]]; then
  echo "Error: Apple Silicon Mac (arm64) が必要です（検出: $ARCH）。" >&2
  exit 1
fi

MACOS_MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
if [[ "$MACOS_MAJOR" -lt 14 ]]; then
  echo "Error: macOS 14 (Sonoma) 以降が必要です（検出: $(sw_vers -productVersion)）。" >&2
  exit 1
fi

if [[ ! -w "$INSTALL_DIR" ]]; then
  FALLBACK_DIR="$HOME/Applications"
  mkdir -p "$FALLBACK_DIR"
  echo "==> $INSTALL_DIR への書き込み権限がないため $FALLBACK_DIR にインストールします。"
  INSTALL_DIR="$FALLBACK_DIR"
fi

if [[ "$REQUESTED_VERSION" == "latest" ]]; then
  API_URL="https://api.github.com/repos/${REPO}/releases/latest"
else
  TAG="$REQUESTED_VERSION"
  [[ "$TAG" == v* ]] || TAG="v$TAG"
  API_URL="https://api.github.com/repos/${REPO}/releases/tags/${TAG}"
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/desktop-telemetry-install.XXXXXX")"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "==> GitHub Releases から最新情報を取得中 ($REPO)..."
RELEASE_JSON="$TMP_DIR/release.json"

curl_fetch() {
  if [[ "${CURL_FORCE_IPV4:-0}" == "1" ]]; then
    curl -4 --connect-timeout 15 --max-time 90 --retry 2 --retry-delay 2 "$@"
    return $?
  fi
  if curl --connect-timeout 15 --max-time 90 --retry 2 --retry-delay 2 "$@"; then
    return 0
  fi
  # IPv6 ルーティング不良によるタイムアウト時は IPv4 で自動リトライ
  echo "    接続を再試行中 (IPv4)..." >&2
  CURL_FORCE_IPV4=1
  curl -4 --connect-timeout 15 --max-time 90 --retry 2 --retry-delay 2 "$@"
}

curl_fetch -fsSL \
  -H "Accept: application/vnd.github+json" \
  -H "User-Agent: DesktopTelemetry-Installer" \
  "$API_URL" -o "$RELEASE_JSON"

TAG="$(/usr/bin/plutil -extract tag_name raw -o - "$RELEASE_JSON" 2>/dev/null || true)"
ASSET_COUNT="$(/usr/bin/plutil -extract assets raw -o - "$RELEASE_JSON" 2>/dev/null || echo 0)"

ZIP_NAME=""
ZIP_URL=""
FALLBACK_ZIP_NAME=""
FALLBACK_ZIP_URL=""
CS_URL=""

if [[ "$ASSET_COUNT" =~ ^[0-9]+$ ]] && [[ "$ASSET_COUNT" -gt 0 ]]; then
  for ((i = 0; i < ASSET_COUNT; i++)); do
    NAME="$(/usr/bin/plutil -extract "assets.${i}.name" raw -o - "$RELEASE_JSON" 2>/dev/null || true)"
    URL="$(/usr/bin/plutil -extract "assets.${i}.browser_download_url" raw -o - "$RELEASE_JSON" 2>/dev/null || true)"
    LOWER="$(printf '%s' "$NAME" | tr '[:upper:]' '[:lower:]')"
    if [[ "$LOWER" == *.zip ]]; then
      if [[ "$LOWER" == *arm64* && -z "$ZIP_URL" ]]; then
        ZIP_NAME="$NAME"
        ZIP_URL="$URL"
      elif [[ -z "$FALLBACK_ZIP_URL" ]]; then
        FALLBACK_ZIP_NAME="$NAME"
        FALLBACK_ZIP_URL="$URL"
      fi
    elif [[ "$LOWER" == "sha256sums.txt" || "$LOWER" == *sha256* ]] && [[ -z "$CS_URL" ]]; then
      CS_URL="$URL"
    fi
  done
fi

if [[ -z "$ZIP_URL" ]]; then
  ZIP_NAME="$FALLBACK_ZIP_NAME"
  ZIP_URL="$FALLBACK_ZIP_URL"
fi

if [[ -z "$TAG" || -z "$ZIP_URL" ]]; then
  echo "Error: リリース情報または配布 .zip が見つかりませんでした。" >&2
  exit 1
fi

echo "==> DesktopTelemetry ${TAG} (${ZIP_NAME}) をダウンロード中..."
ZIP_LOCAL="$TMP_DIR/$ZIP_NAME"
curl_fetch -fL --progress-bar "$ZIP_URL" -o "$ZIP_LOCAL"

if [[ -n "$CS_URL" ]]; then
  echo "==> SHA-256 チェックサムを検証中..."
  CS_LOCAL="$TMP_DIR/SHA256SUMS.txt"
  curl_fetch -fsSL "$CS_URL" -o "$CS_LOCAL"
  EXPECTED_HASH="$(awk -v target="$ZIP_NAME" '{
    f = $2
    sub(/^\*/, "", f)
    sub(/^\.\//, "", f)
    n = split(f, parts, "/")
    if (parts[n] == target) { print tolower($1); exit }
  }' "$CS_LOCAL")"

  if [[ -z "$EXPECTED_HASH" ]]; then
    echo "Error: SHA256SUMS.txt 内に ${ZIP_NAME} のハッシュが見つかりません。" >&2
    exit 1
  fi

  ACTUAL_HASH="$(shasum -a 256 "$ZIP_LOCAL" | awk '{print tolower($1)}')"
  if [[ "$ACTUAL_HASH" != "$EXPECTED_HASH" ]]; then
    echo "Error: SHA-256 チェックサムが一致しません（expected: $EXPECTED_HASH / actual: $ACTUAL_HASH）。" >&2
    exit 1
  fi
  echo "    SHA-256 OK: $ACTUAL_HASH"
fi

EXTRACT_DIR="$TMP_DIR/extracted"
mkdir -p "$EXTRACT_DIR"
ditto -x -k "$ZIP_LOCAL" "$EXTRACT_DIR"

NEW_APP="$EXTRACT_DIR/${APP_NAME}.app"
if [[ ! -d "$NEW_APP" ]]; then
  echo "Error: 展開後に ${APP_NAME}.app が見つかりませんでした。" >&2
  exit 1
fi

echo "==> コード署名を検証中..."
codesign --verify --deep --strict "$NEW_APP"

# 既存アプリが起動中であれば終了させる（osascript は権限ダイアログや AppleEvent タイムアウトを起こすため SIGTERM を使用）
if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  echo "==> 稼働中の ${APP_NAME} を終了中..."
  pkill -TERM -x "$APP_NAME" >/dev/null 2>&1 || true
  for _ in $(seq 1 20); do
    pgrep -x "$APP_NAME" >/dev/null 2>&1 || break
    sleep 0.2
  done
  if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    pkill -KILL -x "$APP_NAME" >/dev/null 2>&1 || true
    sleep 0.3
  fi
fi

TARGET_APP="$INSTALL_DIR/${APP_NAME}.app"
BACKUP_APP="$INSTALL_DIR/.${APP_NAME}.app.backup.$$"

echo "==> ${TARGET_APP} へインストール中..."
if [[ -d "$TARGET_APP" ]]; then
  mv "$TARGET_APP" "$BACKUP_APP"
fi

if ! mv "$NEW_APP" "$TARGET_APP"; then
  if [[ -d "$BACKUP_APP" ]]; then
    mv "$BACKUP_APP" "$TARGET_APP" || true
  fi
  echo "Error: ${TARGET_APP} の配置に失敗しました。" >&2
  exit 1
fi

rm -rf "$BACKUP_APP"

echo "==> 隔離属性を解除して起動中..."
xattr -cr "$TARGET_APP" 2>/dev/null || true
open -n "$TARGET_APP"

echo "==> 完了: DesktopTelemetry ${TAG} を ${TARGET_APP} にインストールしました！"
