# 引き継ぎ書: MirrorCam（連係カメラを鏡写しで表示するMacアプリ）

最終更新: 2026/12/19（v1.0.0）
読む人: このフォルダを受け取って作業する人、またはエージェント（Claude Code 等）

## 0. このアプリについて

iPhone の**連係カメラ（Continuity Camera）**の映像を、Mac のウィンドウに**鏡写し（左右反転）**で表示するだけのシンプルなアプリ。

- 連係カメラが見つかれば、自動でそれを選ぶ。なければ Mac の推奨カメラ（内蔵・外付け）を使う。
- 鏡写しは初期状態でオン。ツールバーのボタン、メニューの「表示 → 鏡写し」、**⇧⌘M** で切り替える。設定は次回の起動にも引き継ぐ。
- 1〜5倍にズームできる（ピンチ、マウスのホイール、ダブルクリック、ツールバー、⌘+ / ⌘− / ⌘0）。拡大中はドラッグか2本指スクロールで見る位置を動かせる。表示だけを拡大するデジタルズームで、拡大率は保存しない。
- ツールバーからセンターフレームを切り替えられる（初期状態はオン、設定は保存する）。OS 側のビデオメニューでの切り替えとも連動する。対応していないカメラでは押せない。
- ツールバーからカメラを切り替えられる。連係カメラには「（連係カメラ）」と表示する。

## 1. 守ってほしいこと

- **署名には、作者の Team ID をプロジェクトに直接設定してある。** ほかの人がビルドするときは、自分の Team に変える（2章）。
- **ほかの人が Team や Bundle ID を変更した場合は、コミットしない。** 変更は手元の Mac だけにとどめる。
- `xcuserdata/`、`DerivedData/`、ビルド成果物は共有しない（`.gitignore` で除外してある）。
- 外部パッケージは使っていない。将来 Node 系のツールを入れる場合は pnpm を使う。

## 2. 署名と環境の設定

| 項目 | 設定値 | 受け取った側でやること |
|---|---|---|
| Team（`DEVELOPMENT_TEAM`） | 作者の Team（`2RC344KPBS`） | Signing & Capabilities で自分の Team を選ぶ |
| 署名（`CODE_SIGN_IDENTITY`） | `Apple Development` | Team を使わない場合は、Team を空にし、`-`（Sign to Run Locally）に変える |
| Bundle ID | `com.example.MirrorCam` | 自分の識別子に変える（例: `com.<個人の識別子>.MirrorCam`） |
| スキーム | 共有スキーム（`xcshareddata`） | 不要。開けばすぐにスキームが選ばれている |
| Info.plist | ビルド設定から自動生成（`GENERATE_INFOPLIST_FILE`） | 不要 |

Team を選ばずに「Sign to Run Locally」で動かす場合の注意:

- アドホック署名になるので、Hardened Runtime は自動で無効になる（ビルドログに note が出るが、問題ない）。
- ビルドし直すたびに署名が変わるため、カメラの許可をもう一度求められることがある。気になる場合は Team を選ぶ。
- 他の Mac にアプリ（.app）だけを配る用途には向かない。配る場合は Team を選び、Developer ID で署名・公証する。

## 3. フォルダ構成

```
MirrorCam/
├── HANDOFF.md                         … この文書
├── .gitignore
├── MirrorCam.xcodeproj/
│   ├── project.pbxproj                … 作者の Team を設定済み。フォルダ同期グループ（Xcode 16 以降の形式）
│   └── xcshareddata/xcschemes/        … 共有スキーム
└── MirrorCam/                         … ソース（フォルダに置いたファイルは自動でターゲットに入る）
    ├── MirrorCamApp.swift             … エントリポイント。ウィンドウ1つと、「表示 → 鏡写し」メニュー
    ├── ContentView.swift              … プレビュー、ツールバー（カメラの選択・鏡写し）、エラー表示
    ├── CameraManager.swift            … カメラの検出・選択、AVCaptureSession の開始・停止
    ├── CameraPreview.swift            … AVCaptureVideoPreviewLayer の表示と鏡写し
    ├── MirrorCam.entitlements         … App Sandbox ＋ カメラ
    └── Assets.xcassets                … AppIcon、AccentColor
```

## 4. 動作環境

- Mac: **macOS 14 以降**（`.continuityCamera` のデバイス種別を使うため）
- Xcode: **16 以降**（プロジェクトの形式。Xcode 27.3 でビルドを確認した）
- iPhone: iOS 16 以降。連係カメラの条件（同じ Apple アカウントでサインインしている、Wi‑Fi と Bluetooth がオン、iPhone の「設定 → 一般 → AirPlay と連係 → 連係カメラ」がオン）を満たしていること。

## 5. 実装のポイント

### 5-1. カメラの検出

`AVCaptureDevice.DiscoverySession` に `[.continuityCamera, .external, .builtInWideAngleCamera]` を渡し、`devices` を KVO で監視している。iPhone を近づけたり離したりすると、一覧が自動で更新される。

初期選択の優先順は、①前回ユーザーが選んだカメラ、②連係カメラ、③`AVCaptureDevice.systemPreferredCamera`、④一覧の先頭。自動で選んだカメラは記憶しない。前回のカメラがあとから見つかったときは、そちらに切り替える。

iPhone 側で「接続解除」を押すと、その iPhone は一覧から消える。USB ケーブルでつなぐと戻る（Apple の案内）。

### 5-2. 鏡写し

`CameraPreview.swift` の `setMirrored(_:)` で処理している。

1. プレビューの接続（`previewLayer.connection`）が反転に対応していれば、`automaticallyAdjustsVideoMirroring = false` にしてから `isVideoMirrored` を設定する。OS の自動判定を止めて、常にアプリの設定どおりに表示するため。
2. 対応していなければ、レイヤーを `CATransform3DMakeScale(-1, 1, 1)` で左右反転する。

カメラを切り替えると接続が作り直されるので、`CameraManager.configurationRevision` が増えたらプレビューを再描画し、反転を設定し直している。

### 5-3. 並行処理

- `CameraManager` は `@MainActor`。`AVCaptureSession` の設定と開始・停止は、専用のシリアルキュー（`sessionQueue`）で行う。
- Swift 5 の言語モードでビルドしている。Swift 6 にする場合は、`AVCaptureSession` を Sendable でない型として扱う部分を見直す。

## 6. 受け取ったらやること

1. `MirrorCam.xcodeproj` を Xcode で開く。
2. （作者以外）ターゲット MirrorCam → Signing & Capabilities で、Team に自分のチームを選び、Bundle Identifier を自分のものに変える。
3. ⌘R で実行する。初回はカメラの許可を求められるので「許可」を押す。
4. iPhone を Mac の近くに置き、7章のチェックリストを確認する。

## 7. 動作確認のチェックリスト

- [ ] 初回起動時にカメラの許可ダイアログが出る。許可すると映像が出る
- [ ] 許可しなかった場合に「カメラへのアクセスが許可されていません」と出て、「システム設定を開く」でカメラの設定画面が開く
- [ ] iPhone が近くにあると、連係カメラが自動で選ばれ、iPhone の映像が出る
- [ ] 映像が鏡写しになっている（右手を上げると、画面の右側の手が上がる）
- [ ] ツールバーのボタン、メニューの「表示 → 鏡写し」、⇧⌘M で反転が切り替わる
- [ ] アプリを終了して起動し直しても、鏡写しの設定が保たれている
- [ ] ツールバーで内蔵カメラに切り替えても、鏡写しの設定どおりに表示される
- [ ] iPhone を離す（連係を切る）と、カメラの一覧から消える
- [ ] カメラが1台もないときに「カメラが見つかりません」と出る
- [ ] ウィンドウの大きさを変えても、黒い帯が出ない（フルスクリーンを除く）
- [ ] カメラを切り替えると、ウィンドウの縦横比が新しい映像に合う
- [ ] ピンチでカーソルの位置を中心に拡大・縮小し、ドラッグで見る位置を動かせる
- [ ] センターフレームのボタンと OS 側のビデオメニューが連動し、起動し直しても設定が保たれる
- [ ] iPhone が複数台あるとき、選んだ iPhone が次の起動でも自動で選ばれる
- [ ] ウィンドウを閉じるとカメラが止まり（緑のランプが消える）、アプリが終了する

## 8. 確認できていないこと・怪しい点

1. **実機での動作確認はまだしていない。** 確認したのはビルドが通ることだけ（2026/12/18、Xcode 27.3、Sign to Run Locally）。
2. **連係カメラの映像の向き**: iPhone を縦置き・横置きにしたときの向きは OS に任せている。おかしければ `AVCaptureConnection` の回転の設定（`videoRotationAngle`）を検討する。
3. **選んだカメラが外れたとき**: `CameraManager.updateDevices(_:)` で、選択中のカメラが一覧から消えたら 5-1 の優先順で選び直す。実機で、iPhone を離したときに内蔵カメラへ切り替わるか確かめる。

## 9. 次の段階の案

- 常に手前に表示する（ウィンドウを最前面に固定する）
- 上下反転・回転
- 静止画の撮影（鏡写しのまま保存するかどうかを選べるようにする）
- メニューバーから開ける小さなウィンドウ

## 作業ログ

- 2026/12/18 v0.1.0 初版を作成。連係カメラの検出・選択と鏡写し表示を実装し、Team なし（Sign to Run Locally）でビルドが通ることを確認した。
- 2026/12/19 アプリのアイコンを追加した。ウィンドウの縦横比を映像に合わせ、黒い帯が出ないようにした。
- 2026/12/19 ズーム機能を追加した。
- 2026/12/19 センターフレームの切り替えボタンを追加した。
- 2026/12/19 最後に選んだカメラを記憶し、次の起動時に優先するようにした。
- 2026/12/19 v1.0.0 バージョン1とした。
- 2026/12/19 作者の Team ID をプロジェクトに設定し、Apple Development 署名に変えた。
