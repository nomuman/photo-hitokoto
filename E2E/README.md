# 変更に合わせてE2Eを実行する

日常の入口はリポジトリ直下からの `rtk proxy npm --prefix E2E test`。実行前に対象を見たいときは `-- --plan` を付けます。

[指定した版のtestledger](requirements.txt) がE2Eの件数、固定待ち、実行時間を集計します。[verify.py](verify.py) がGitの差分から実行する検査を選びます。対象はHEADと作業中のファイルの差分と未追跡ファイルです。名前変更は変更前と変更後の両方を確認します。コミット後は比較元を明示します。

| 変更の例 | 追加で実行する検査 |
| --- | --- |
| ドキュメント、制作素材、単体テストのみ | E2Eなし |
| 共有ページ、廃止したURL、プライバシー、通報用Web画面 | 日本語のWebKitとアラビア語のChromium |
| 初回の案内 | iOSで5画面の移動、作例の切り替え、スキップ、再起動後の表示を確認 |
| ひとこと入力 | iOSの下書き、文字数、複数回答。XCUITestの公開・取り消し・国旗と投稿制限 |
| 公開API、入手確認 | 公開範囲と投稿制限。Workerの入口はWebも検査 |
| 履歴、設定、共有、投稿一覧 | 変更した機能のXCUITest |
| 写真配信、写真リスト | 端末キャッシュ削除と再取得、指定したお題への移動 |
| 翻訳ファイル | お題・カレンダーと公開画面を14言語で検査 |
| E2Eの定義 | 変更した対象。共通設定はiOSとWeb、XCUITestの変更は通常のXcodeテスト一式 |
| リリース前・全件検証の依頼 | `-- --all` で全対象を明示 |

表にない新機能は `select` と [選択テスト](test_verify.py) に対応を追加します。複数の条件に当てはまる場合は合算し、重複を除きます。自動判定はファイル単位です。変更がなくても実行したいときは対象を指定できます。

## 初回の準備

Python 3.10以上とNode.js 22.22.3以降の22系または24.8以上を使います。AIの契約やAPIキーは不要です。軽い検査と対象の判定はPythonとNode.jsだけで動きます。

```sh
rtk proxy python3 -m venv .build/testledger
rtk proxy .build/testledger/bin/python -m pip install --no-deps -r E2E/requirements.txt
rtk proxy npm --prefix E2E test -- --plan
rtk proxy .build/testledger/bin/python -m unittest discover -s E2E
```

E2Eが選ばれたら依存関係を入れます。Webを使うときはブラウザーも準備します。

```sh
rtk proxy npm ci --prefix E2E
(cd E2E && rtk proxy npx @e2e-dev/web install webkit chromium)
```

[ローカル検証](../Backend/README.md#ローカル検証) に従い、投稿用Worker（8797）と写真用Worker（8798）をテストデータだけで起動します。Web単独のときは投稿用だけで動きます。実際の投稿や通知用の秘密鍵は使いません。シミュレーターからの公開テスト用設定はローカルに限定します。

投稿用Workerの起動コマンドには `--persist-to "$(rtk proxy mktemp -d)"` を付けて、他の検証とデータを分けます。公開や取り消しの途中で失敗した場合は、このWorkerを停止し、新しい保存先で起動し直してください。前の投稿が残っていると、まだほかの投稿がないときの表示を検証できません。

iOSの場合はXcodeとiOS 26以降のランタイムが必要です。**各ケースの開始時にアプリのデータを消す**ため、次の専用シミュレーターを一度だけ作成します。手動のキーボード切り替えや他の自動操作との同時使用は避けます。

```sh
rtk proxy xcrun simctl create Hitokoto-Preview-E2E com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation
```

## シミュレーターは同時に1台まで

`npm --prefix E2E test` はiOSの検査があるときだけ、同じMacユーザーの全作業場所で共通のロック（`~/Library/Application Support/SimulatorLock/session.lock`）を取ります。同じ端末を含め、起動中の端末があれば停止を待ちます。テストの成否にかかわらず、自分で起動した1台だけを終了します。手動で開いた端末や強制終了後に残った端末は、使用者が停止すると待機が解けます。ロックファイルの削除や一括停止は不要です。

Xcodeの画面や直接のコマンドからの起動は自動では制限されません。個別に操作する場合は `rtk proxy python3 E2E/simulator.py "$UDID" コマンド 引数...` で一連の処理をまとめ、Xcodeのテスト先は1台に固定し `-parallel-testing-enabled NO` を指定します。通常の `npm --prefix E2E test` はそのまま実行します。

### 使用中・待機中のセッションを確認する

`rtk proxy python3 E2E/simulator.py --status` で使用中と待機中のセッション、端末、経過時間、PIDを表示します。`--watch` なら5秒ごとに更新します。Ctrl+Cで表示だけを終了できます。待機中は開始時刻順で、実際にロックを取得する順番は保証されません。手動起動などで使用者が分からない端末も一覧に表示します。

状態はMac内のロックと同じフォルダにプロセスごとに保存します。実行中のコマンドや会話本文は保存しません。Codexのセッション名は表示時にローカルの索引から取得し、名前が見つからなければIDを表示します。終了したプロセスの記録が残っても一覧から除外します。

## 実行

```sh
rtk proxy npm --prefix E2E test
rtk proxy npm --prefix E2E test -- --base HEAD~1 --plan
rtk proxy npm --prefix E2E test -- --base HEAD~1
rtk proxy npm --prefix E2E test -- --all
```

通常は最初の1行だけを使います。言語検査と予算の確認は毎回行います。iOSが対象なら自動で起動し `DEBUG HITOKOTO_LOCAL_WORLD` で再ビルドします。実機へのインストール、配信、Gitフックの登録は行いません。Webだけを直接実行する場合とインストール済みのアプリで失敗したケースだけを再実行する例です。

```sh
rtk proxy npm --prefix E2E run test:e2e -- --target webkit,chromium
rtk proxy python3 E2E/simulator.py "${HITOKOTO_SIMULATOR:-Hitokoto-Preview-E2E}" npm --prefix E2E run test:e2e -- tests/captions.spec.ts:10 --target ios --retries 0
```

リリース前は別途 `rtk proxy node --test Backend/*.test.mjs` と `rtk proxy node tools/check-photos.mjs` を実行します。通知の許可、予約・停止、通知からの起動は初期状態と順序に依存するため [通知専用の手順](../docs/testflight.md) で行います。実機での端末内翻訳、VoiceOverの読み上げ、App Storeの入手確認、プッシュ通知、パスキーは個別に確認します。

### 連続記録の通知を確認する

通常の `HitokotoTests/TopicTests` で保存日、日付の境界、見出しの切り替えを検査する。実際に予約を入れ替える検査には、上記のローカルWorkerと専用シミュレーターを使う。通知の許可を先に済ませるため、以下の順で実行する。

```sh
rtk proxy python3 E2E/simulator.py Hitokoto-Preview-E2E sh -e <<'SH'
rtk proxy xcodebuild test -scheme Hitokoto -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -derivedDataPath .build/Notice \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG HITOKOTO_LOCAL_WORLD HITOKOTO_LIVE_TESTS' \
  -parallel-testing-enabled NO -only-testing:HitokotoUITests/PlayTests/testPhotoRemindersReconcileAndStop
rtk proxy xcodebuild test-without-building -scheme Hitokoto -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_UDID" -derivedDataPath .build/Notice \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG HITOKOTO_LOCAL_WORLD HITOKOTO_LIVE_TESTS' \
  -parallel-testing-enabled NO -only-testing:HitokotoTests/StreakReservationTests
SH
```

2件目は昨日の記録だけの状態、今日の保存後、今日の記録を削除した後で56件の見出しと写真、説明、お題IDを照合する。通知の実際の到着とバナーの見え方は別に確認する。

## 件数と時間の見直し

[testledger.json](../testledger.json) の上限は導入時の50件、固定待ちは0件です。現在はXCUITest 40件（通知専用2件を含む）と、iOS 3件・Web 5件の定義を数えます。Webは2ブラウザーで動くので実行数は10件です。機能を追加するときは、重複や単体テストに移せる検証を見直し、必要なら上限と理由も同じ変更に含めます。

`testledger check .` でも数えられるようにファイル名は `*.spec.ts` としています。testledger 0.2.0はこの拡張子をPlaywrightとして扱うため、プロジェクトのレポートでは実際の実行元を `e2e` と表示します。計測の照合には重複しない英数字のテスト名を使います。

- 一覧は `.build/checks/testledger.md`、実行時間の長い順の記録は `.build/checks/timings.md`。同じケースの複数ブラウザーや再試行は合計時間です。端末負荷と起動待ちの影響があるため、所要時間だけで不合格にはしません。
- Xcodeの実行ログは `.build/checks/xcode.log`、e2eの結果は `E2E/.e2e/report.json` と `E2E/.e2e/results/*/trace.md`。途中で失敗したときも次のコマンドで手元のログを集計できます。今回実行したファイルだけを渡します。

```sh
rtk proxy .build/testledger/bin/python E2E/verify.py --report E2E/.e2e/report.json .build/checks/xcode.log
```

## 導入時の確認（2026年12月30日）

ローカルのWorkerに接続し、iOS 27のiPhone 16・iPhone SE（第3世代）シミュレーターを使いました。並行作業と分けるため、検証用コピーの通信先ポートだけを変更しました。

- e2eの最終実行はiOS 3件、WebKit 5件、Chromium 5件の計13件が再試行なしで成功しました。キーボードの開閉中に誤った位置をタップする場合があり、iOSで移動する操作対象を追跡する時間を調整しました。
- XCUITestはビルド18相当で一式を実行し、通知からの起動は別に実行しました。ビルド19相当と今回の修正で失敗箇所と関連操作を再確認し、計42種類で合格を確認しました。単体・結合テスト98件、Backend 79件、写真730枚、14言語の文言と写真説明も検査しました。
- 公開名の編集中に履歴の検索欄が同時に検出されたため、シートを表示中の履歴一覧をアクセシビリティの対象から外しました。ポルトガル語で文字を最大にして、文字数超過の修正と、閉じた後の検索欄の復帰を確認しました。
- 履歴から練習に移ると、画像の読み込み処理がキャンセルされて読み込み中のままになる場合がありました。お題の変更と再試行に合わせて読み込みを管理し、SEでキャッシュ削除後と続く2回の練習操作を確認しました。
- 途中で投稿が残った状態で失敗した空の一覧と作例は、新しい保存先で再検査しました。操作の待機が続いた非表示の解除と履歴からの削除も再検査しました。
- 14言語のお題・カレンダー・国旗と公開範囲を自動検査し、アラビア語の配置、ドイツ語とポルトガル語の大きな文字、日本語の狭い画面などを目視しました。実機での読み上げ・翻訳や母語話者による確認は含みません。
