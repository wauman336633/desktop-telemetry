# DesktopTelemetry

[![CI](https://github.com/wauman336633/desktop-telemetry/actions/workflows/ci.yml/badge.svg)](https://github.com/wauman336633/desktop-telemetry/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/wauman336633/desktop-telemetry)](https://github.com/wauman336633/desktop-telemetry/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

macOS（Apple Silicon M1〜M4 / macOS 14 以降）のデスクトップ壁紙レイヤー（アイコンの背後）に、CPU・GPU・メモリ・ネットワーク・ディスクI/O・バッテリー・上位プロセスなどのリアルタイムシステム情報を **SF・HUD フルスクリーン** で描画するネイティブメニューバー常駐アプリです。

## インストール（誰でもすぐ使えます）

### 方法 1: ワンライナーでインストール（推奨）

ターミナルで以下を実行すると、最新リリースを自動取得・SHA-256 検証し、`/Applications/DesktopTelemetry.app` へ配置・初回ブロック解除・起動まで一括で行います。

```bash
curl -fsSL https://raw.githubusercontent.com/wauman336633/desktop-telemetry/main/scripts/install.sh | bash
```

### 方法 2: `.dmg` を手動ダウンロード

1. [GitHub Releases（最新版）](https://github.com/wauman336633/desktop-telemetry/releases/latest) から `DesktopTelemetry-*-arm64.dmg` をダウンロード
2. `.dmg` を開き、`DesktopTelemetry.app` を `Applications` フォルダへドラッグ＆ドロップ
3. 初回起動時に macOS の Gatekeeper 確認が出た場合は、以下のいずれかで許可して起動してください（2回目以降はそのまま起動します）:
   - `/Applications/DesktopTelemetry.app` を **右クリック →「開く」**（または「システム設定」→「プライバシーとセキュリティ」→「このまま開く」）
   - またはターミナルで隔離属性を解除:
     ```bash
     xattr -cr /Applications/DesktopTelemetry.app
     open /Applications/DesktopTelemetry.app
     ```

> ログイン時自動起動とアプリ内アップデートを安定して利用するため、`/Applications/` フォルダに配置してから起動してください。

### メニューバー（上のバー）にアイコンが出ない場合

ノッチ付き MacBook（M2 / M3 / M4）や macOS 26 (Tahoe) 以降の環境では、メニューバーの空きスペース不足や OS のメニューバー許可設定によりアイコンが隠れることがあります。

1. **設定画面を開く**: 起動中の状態で `DesktopTelemetry.app` をもう一度開くと、設定ウィンドウが画面中央に開きます（アイコンが隠れていても全設定・終了が可能）。
2. **macOS Tahoe の許可設定を確認**: 「システム設定」＞「メニューバー」で `DesktopTelemetry` の表示許可がオンになっているか確認してください（設定ウィンドウ上部の「メニューバー設定を開く」ボタンからも開けます）。
3. **スペースを確保する**: ノッチ付き MacBook でメニューバー右側が混雑している場合は、他の常駐アイコンを減らすか、設定の「メニューバーにCPU率を表示」をオフ（アイコンのみ最小幅）にしてください。

## アップデート方法（自動更新／クリック更新を選べます）

メニューバーの **「アップデート」** セクションから、好みの更新方式をいつでも切り替えられます：

- **クリック更新（デフォルト）**: 新しいバージョンを自動検出し、メニューバーの **「vX.Y.Z に更新して再起動」** ボタンを1クリックするだけで SHA-256 検証 → 安全差し替え → 自動再起動まで完了します。
- **自動更新**: 定期チェックで新バージョンを検出した際に、自動で検証・差し替え・再起動まで行います（更新失敗時は無限ループ防止のため該当バージョンを一時スキップして通知）。
- **手動のみ**: バックグラウンドでの確認を行わず、「今すぐ確認」を押したときだけチェックします。

また、ターミナルから方法 1 のワンライナーを再実行することでも最新版へ安全に上書きアップデートできます。

## 主な特徴

- **壁紙レイヤー固定**: `desktopWindow` + `stationary` + `canJoinAllSpaces` + クリック透過により、OS標準の「デスクトップを表示」（`F11` / `Cmd+F3` / トラックパッドピンチアウト / 壁紙クリック）でも退避せず壁紙と一緒に残ります。
- **2層レンダリング分離 & 超省エネ・滑らか描画**:
  - **離散レイヤー**（ヘッダー・プロセス一覧・イベントログ・12系統LEDバンク・16バイトHEX/CRCストリップ）はサンプル間隔に1回のみ更新。
  - **動的ゲージレイヤー**（リング・オシロスコープ波形・6軸レーダー・コアLEDマトリクス・マイクロスペクトラム・左右ルーラー）はサンプル更新後の短時間（`0.34s〜1.08s`）のみ **24〜30fps** で `easeOutCubic` 滑らか補間し、完了後は **0fps 完全静止**。
  - 静的グリッド＋スキャンラインのGPUテクスチャキャッシュ、背面隠蔽／スリープ時の自動描画停止（`occlusionState`）、背景100%不透明時の `isOpaque` 最適化により低CPU・低GPUを維持。
- **ネイティブ `libproc` & 深層ハードウェアテレメトリ**:
  - 外部 `/bin/ps` 起動を廃止し、Darwin `libproc`（`proc_listallpids` / `proc_pidinfo` / `proc_name`）で上位プロセス・総プロセス数・総スレッド数を直接高速取得。
  - チップ名 & P/Eコア構成（例: `APPLE M1 [4P+4E]`）、P/E色分けコアLEDマトリクス、Disk I/O（Read/Write MB/s & IOPS）、GPU詳細（Device / Renderer / Tiler % & VRAM使用量）、バッテリー詳細（電力W・電圧V・サイクル数・健康度%）、12系統LEDステータスバンク、18バンド・マイクロスペクトラム、実測16バイトHEXパケット＋CRC-16チェックサムを表示。
- **多機種 Apple Silicon Mac & 大画面レスポンシブ対応**:
  - 16〜32コア（Max / Ultra）ではコアLEDマトリクスを自動で2段折り返し。
  - バッテリー非搭載のデスクトップMac（Mac Studio / Mac mini / iMac）ではバッテリー枠を NVMe 累計I/O・SSD容量表示へ自動切替。
  - ノートPC（標準3カラム）、27インチ〜4K（大画面3カラム）、ウルトラワイド（4カラム）、縦置きモニター（2カラム多段）を自動判定し、自動／手動スケーリング（`0.75x〜1.50x`）に対応。
- **自由な背景カスタマイズ & ログイン時自動起動**: 背景色・背景不透明度（`0%〜100%`）・HUDカラー4種・更新間隔・ディスプレイ単位ON/OFF・`SMAppService.mainApp` によるログイン時自動起動をメニューバーから制御可能。

## 対応環境

- **ハードウェア**: Apple Silicon Mac（M1 / M2 / M3 / M4 シリーズ）
- **OS**: macOS 14 (Sonoma) 以降

## ソースからのビルド（開発者向け）

```bash
git clone https://github.com/wauman336633/desktop-telemetry.git
cd desktop-telemetry

# テスト実行
swift test

# .app バンドルのビルド（build/DesktopTelemetry.app）
./scripts/build-app.sh

# 起動
open build/DesktopTelemetry.app
```

### 配布物（`.dmg` / `.zip` / `SHA256SUMS.txt`）のローカル生成

```bash
./scripts/build-release.sh

# Developer ID 証明書で署名する場合（任意）
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/build-release.sh
```

### 新バージョンのリリース手順（管理者向け）

`v*` タグを push すると、GitHub Actions（[release.yml](.github/workflows/release.yml)）が自動でテスト・リリースビルド・チェックサム生成・GitHub Releases 公開を行います。公開後、全ユーザーのアプリ内アップデータおよび `install.sh` に自動で配信されます。

```bash
git tag v0.3.0
git push origin v0.3.0
```

## ライセンス

[MIT License](LICENSE)
