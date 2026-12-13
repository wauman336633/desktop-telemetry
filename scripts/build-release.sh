#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="DesktopTelemetry"
VERSION="${VERSION:-0.2.1}"
ARCH="arm64"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DMG_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}-${ARCH}.dmg"
ZIP_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}-${ARCH}.zip"
STAGE_DIR="$BUILD_DIR/.dmg-stage"

# 1. Release .app のビルド＆署名
VERSION="$VERSION" "$ROOT_DIR/scripts/build-app.sh"

# 2. ステージング作成（Applications エイリアス＋初回起動ガイド同梱）
echo "==> Preparing DMG staging directory..."
rm -rf "$STAGE_DIR" "$DMG_PATH" "$ZIP_PATH"
mkdir -p "$STAGE_DIR"
cp -R "$APP_BUNDLE" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

cat > "$STAGE_DIR/初回起動ガイド.txt" <<'TXT'
DesktopTelemetry インストール & 初回起動ガイド
================================================

対象環境:
- Apple Silicon Mac (M1 / M2 / M3 / M4 シリーズ)
- macOS 14 (Sonoma) 以降

インストール手順:
1. DesktopTelemetry.app を Applications フォルダへドラッグ＆ドロップしてください。
2. 起動するとメニューバー右上にゲージアイコンが現れ、
   デスクトップ壁紙レイヤーに SF・HUD が描画されます。

【メニューバーにアイコンが出ない場合（ノッチ付きMac / macOS 26 Tahoe 等）】
- 起動中の状態で DesktopTelemetry.app をもう一度開くと、設定ウィンドウが画面中央に開きます。
- macOS の「システム設定」＞「メニューバー」で DesktopTelemetry が許可されているか確認してください。
- ノッチ付き MacBook でメニューバーが混雑している場合は、他のアイコンを減らすか設定で「メニューバーにCPU率を表示」をオフにしてください。

【他のMacへコピーした直後に「開発元を確認できない」と出た場合】
ad-hoc 署名版のため、初回のみ macOS Gatekeeper の確認が出ることがあります。
以下のいずれかで許可して起動してください（2回目以降はそのまま起動します）:

方法 A（GUI）:
  1. Applications フォルダ内の DesktopTelemetry.app を「右クリック」→「開く」
  2. または「システム設定」→「プライバシーとセキュリティ」下部の「このまま開く」をクリック

方法 B（ターミナルで隔離属性を解除）:
  xattr -cr /Applications/DesktopTelemetry.app
  open /Applications/DesktopTelemetry.app
TXT

# 3. 圧縮 .dmg 生成
echo "==> Creating $DMG_PATH..."
hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

# 4. 配布用 .zip も生成（macOSリソースフォーク保持）
echo "==> Creating $ZIP_PATH..."
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

# 5. SHA-256 チェックサムファイルを生成（自動アップデータ・install.sh 検証用）
CHECKSUMS_PATH="$BUILD_DIR/SHA256SUMS.txt"
echo "==> Generating $CHECKSUMS_PATH..."
(
  cd "$BUILD_DIR"
  shasum -a 256 "$(basename "$DMG_PATH")" "$(basename "$ZIP_PATH")" > "$CHECKSUMS_PATH"
)

rm -rf "$STAGE_DIR"

echo "==> Release artifacts created:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$CHECKSUMS_PATH"
cat "$CHECKSUMS_PATH"
