# 公開前のひとことの確認

大喜利では、写真と関係なさそうなひとことや、意外な言い回しもボケになります。面白さやお題との一致は評価しません。明らかな中傷・差別・脅迫、露骨な性的表現、個人情報、宣伝や勧誘だけを対象にします。

## 公開の流れ

1. 新しいひとことでも、保存した記録でも、本人が「公開する」を選んだときだけ確認します。[Notebook](../Hitokoto/App/Notebook.swift) が二重送信を防ぎます。入力中の下書き、個人保存、閲覧、翻訳、画像の共有、取り消し、削除では判定しません。
2. 文字数と使えない文字を検査し、[固定ルール](../Hitokoto/Domain/Journal.swift)で電話番号、リンク、既知の暴言などを止めます。全角や空白をそろえるのは照合用の文字列だけです。
3. [CaptionModerator](../Hitokoto/Services/CaptionModerator.swift) が Apple の [SystemLanguageModel](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel) を使います。投稿ごとに新しいセッションを作り、ひとことを引用されたデータとして渡します。お題の画像、ほかの記録、投稿者の識別子は渡しません。外部モデルへの切り替えはありません。
4. 通過した場合に限り、公開の確認に使う識別子を端末に保存してから、従来どおり原文・お題の日付・時間帯・取り消し用の識別子を送信します。判定結果は記録にも通信にも含めません。保存までの時間はボタンを押した時点で計算します。

| 判定時の状態 | 結果 |
| --- | --- |
| 個人情報、実際の勧誘、攻撃的または露骨な性的表現のいずれかを検出 | 公開せず、理由を表示します。新規なら書き直しや個人保存ができ、保存済みなら元の記録がそのまま残ります。 |
| Appleの安全機能が違反を明示した場合（`guardrailViolation`） | 公開を止めます。モデルの返答やエラーの原文は表示しません。 |
| 内容が曖昧、対応機種でAIがオフ・準備中、言語未対応、回答拒否、処理失敗、8秒以内に結果が届かない | 固定ルールを通れば公開処理を続けます。遅れて届いた判定では再送しません。 |
| 非対応機種（`deviceNotEligible`） | 公開しません。 |
| 操作のキャンセル、判定中に下書きや保存済みの記録が変わった場合 | 送信しません。変更後の内容は次回の公開時に確認します。 |

公開を止めたときは、下書きや保存済みの記録が端末に残ります。「自分だけに保存」を選んでも、そのお題の答えは表示しません。ほかの人の答えを読めるのは、自分のひとことが同じお題で公開中の間だけです。

この仕組みは新版のiPhoneアプリからの公開に適用されます。旧版やAPIへの直接送信まで端末内判定を強制することはできません。サーバーの検査、通報による公開停止、非表示、ブロックは引き続き有効です。通信量、サーバーの保存項目、課金サービスに追加はありません。

## 対象機種

開発版は iOS 26 以上で、[配信に必要な性能](https://developer.apple.com/support/required-device-capabilities/) に `iphone-performance-gaming-tier` を指定しています。iPhone 15 Pro 相当以上を対象にするためです。[ゲームモードの自動起動](https://developer.apple.com/documentation/bundleresources/information-property-list/lssupportsgamemode) はオフにしています。

この性能区分はApple Intelligence専用の条件ではありません。[Appleの説明](https://developer.apple.com/forums/thread/797023)のとおり、地域・設定・モデルの準備状況でも利用可否は変わるため、実行時にも確認します。[既に公開したアプリのアップデートでは必須機能を追加できない](https://developer.apple.com/documentation/bundleresources/information-property-list/uirequireddevicecapabilities)ため、初回公開前にApp Store Connectで対象機種と審査結果を確認します。以前の[TestFlightビルド2](testflight.md)の対象機種と動作には変更がありません。

## 検証方法

- [自動テスト](../HitokotoTests/CaptionModeratorTests.swift)は判定を差し替え、端末のAIの状態に依存せずに公開制御を確認します。ローカルWorkerを使う[画面テスト](../HitokotoUITests/PlayTests.swift)では専用の下書きと架空の投稿を使います。判定の差し替えはローカル接続のDebugシミュレーター専用です。
- Apple Intelligenceが利用可能なMacとXcode 27で、[架空の例文](../tools/CheckModeration.swift)をアプリと同じ処理に通せます。公開APIは呼びません。判定不能は正解に数えません。

```sh
work="$(rtk proxy mktemp -d)"
rtk proxy xcrun swiftc -target arm64-apple-macosx26.0 -module-name Hitokoto -parse-as-library \
  Hitokoto/Domain/{Deck,Journal,Localization,Topic}.swift \
  Hitokoto/Services/{WorldAPI,CaptionModerator}.swift tools/CheckModeration.swift -o "$work/CheckModeration"
rtk proxy "$work/CheckModeration"
```

## 2026年12月28日に公開前の確認を追加した時点での検証

- Xcode 27.1 のiPhone 16シミュレーター（iOS 27.0）で単体・連携テスト47件と画面テスト17件が通過しました。判定を差し替え、入力中の文の保持、編集後の再判定、個人保存から公開する場合の再確認、端末非対応と判定不能の違いを検査しました。別の閲覧者には編集後に公開した文だけが表示されることも確認しました。閲覧条件を変更した後の確認結果は[画面の文言と検証](ui-copy.md#閲覧条件の確認)に記載しています。
- macOS 27.3 の端末内モデルと固定ルールに、12言語のボケ22件と違反例15件を通しました。初回はボケ1件が判定不能で、残り36件は期待どおりでした。再実行では22件すべてを許可し、違反例のうち11件を端末内モデル、4件を固定ルールで止めました。特定の例文と環境での結果で、実際の投稿での精度を示すものではありません。
- ローカルWorkerを使ったバックエンドのテストは15件通過しました。プライバシー説明の更新内容もローカルで確認しました。テスト用の文章は本番に送信していません。
- iPhone向けの署名なしReleaseビルドで最低OSが26.0、必須性能が `iphone-performance-gaming-tier`、ゲームモードがオフであることを確認しました。実行ファイルにFoundation Modelsが含まれ、テスト用の判定切り替えとローカル接続先は含まれていません。iPhone実機での判定、TestFlight配信、App Storeでの対象機種と審査結果は未確認です。

## 2026年12月29日の14言語の確認

タイ語とベトナム語の作例を1件ずつ追加し、Macの端末内モデルと固定ルールを使い、作例24件、違反例15件を確認しました。初回は最初の日本語の作例1件が判定不能で、残り38件は期待どおりでした。再実行では39件すべて期待どおりでした。追加した2件はどちらの実行でも許可されました。実機iPhoneでの結果や、全言語に対する精度を示すものではありません。

## 実機で確認すること

対応機種のOS、言語、Apple Intelligenceの状態を記録します。通信を遮断してから、連絡先を含む架空の例や、端末のAIで止まる例で、入力欄と下書きが残ることを確認します。通信を戻してから、公開してよい一言だけで再編集後の公開、個人保存からの公開、取り消しを確認します。
