# 引き継ぎ書: MirrorCam（連係カメラを鏡写しで表示するMacアプリ）

最終更新: 2026/12/18（v0.1.0）
読む人: このフォルダを受け取って作業する人、またはエージェント（Claude Code 等）

## 0. このアプリについて

iPhone の**連係カメラ（Continuity Camera）**の映像を、Mac のウィンドウに**鏡写し（左右反転）**で表示するだけのシンプルなアプリ。

- 連係カメラが見つかれば、自動でそれを選ぶ。なければ Mac の推奨カメラ（内蔵・外付け）を使う。
- 鏡写しは初期状態でオン。ツールバーのボタン、メニューの「表示 → 鏡写し」、**⇧⌘M** で切り替える。設定は次回の起動にも引き継ぐ。
- メニューバーに常駐する。ウィンドウを閉じるとカメラが止まって Dock から消え、メニューバーのアイコンから開き直せる。「ログイン時に起動」も選べる。
- ツールバーからカメラを切り替えられる。連係カメラには「（連係カメラ）」と表示する。

## 1. 守ってほしいこと

- **署名は、受け取った人の Apple アカウント（Team）で行う。** このプロジェクトは特定の Mac や Apple アカウントに依存しないように作ってある（2章）。
- **Team や Bundle ID を変更してもコミットしない（共有しない）。** 変更は手元の Mac だけにとどめる。そうしないと、次に受け取った人の環境で動かなくなる。
- `xcuserdata/`、`DerivedData/`、ビルド成果物は共有しない（`.gitignore` で除外してある）。
- 外部パッケージは使っていない。将来 Node 系のツールを入れる場合は pnpm を使う。

## 2. どの環境にも依存させないための設定

| 項目 | 設定値 | 受け取った側でやること |
|---|---|---|
| Team（`DEVELOPMENT_TEAM`） | 空 | 自分の Team を選ぶ。選ばなくても、自分の Mac で動かすだけならそのままでよい |
| 署名（`CODE_SIGN_IDENTITY`） | `-`（Sign to Run Locally） | Team を選ぶと、自動で Apple Development 署名に変わる |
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
│   ├── project.pbxproj                … Team は空。フォルダ同期グループ（Xcode 16 以降の形式）
│   └── xcshareddata/xcschemes/        … 共有スキーム
└── MirrorCam/                         … ソース（フォルダに置いたファイルは自動でターゲットに入る）
    ├── MirrorCamApp.swift             … エントリポイント。ウィンドウ1つと、「表示 → 鏡写し」メニュー
    ├── AppDelegate.swift             … 常駐（閉じても終了しない）、ログイン起動時はウィンドウを出さない
    ├── MenuBarMenu.swift             … メニューバーのメニュー（表示・鏡写し・ログイン時に起動・終了）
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

初期選択の優先順は、①連係カメラ、②`AVCaptureDevice.systemPreferredCamera`、③一覧の先頭。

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
2. （任意）ターゲット MirrorCam → Signing & Capabilities で、Team に自分のチームを選び、Bundle Identifier を自分のものに変える。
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
- [ ] ウィンドウの大きさを変えても、映像の縦横比が保たれる
- [ ] ウィンドウを閉じるとカメラが止まり（緑のランプが消える）、メニューバーに残る
- [ ] メニューバーの「ミラーを表示」で開き直すと、映像が再開する
- [ ] 「ログイン時に起動」をオンにしてログインし直すと、ウィンドウなしで常駐する

## 8. 確認できていないこと・怪しい点

1. **実機での動作確認はまだしていない。** 確認したのはビルドが通ることだけ（2026/12/18、Xcode 27.3、Sign to Run Locally）。
2. **連係カメラの映像の向き**: iPhone を縦置き・横置きにしたときの向きは OS に任せている。おかしければ `AVCaptureConnection` の回転の設定（`videoRotationAngle`）を検討する。
3. **選んだカメラが外れたとき**: `CameraManager.updateDevices(_:)` で、選択中のカメラが一覧から消えたら 5-1 の優先順で選び直す。実機で、iPhone を離したときに内蔵カメラへ切り替わるか確かめる。
4. **ログイン時の起動**: ログイン項目からの起動の判定（`AppDelegate.isLaunchedAsLoginItem`）は、実際のログインではまだ確認していない。

## 9. 次の段階の案

- 常に手前に表示する（ウィンドウを最前面に固定する）
- 上下反転・回転
- 静止画の撮影（鏡写しのまま保存するかどうかを選べるようにする）
- メニューバーから開ける小さなウィンドウ

## 作業ログ

- 2026/12/18 v0.1.0 初版を作成。連係カメラの検出・選択と鏡写し表示を実装し、Team なし（Sign to Run Locally）でビルドが通ることを確認した。
- 2026/12/19 アプリのアイコンを追加し、メニューバー常駐とログイン時の起動に対応した。ウィンドウを開き直すとカメラが再開しない問題を修正した。
