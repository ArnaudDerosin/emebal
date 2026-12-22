<p align="center">
  <img src=".github/assets/banner.png" alt="Emebal：選んで⌘C ⌘C、すぐに理解" width="100%">
</p>

<p align="center">
  <strong>テキストを選んで⌘C C。Macのどこでも、その場で翻訳。</strong>
</p>

<p align="center">
  <a href="https://github.com/ArnaudDerosin/emebal/releases/latest"><img src="https://img.shields.io/github/v/release/ArnaudDerosin/emebal?color=8C4F2B" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-000000?logo=apple&logoColor=white" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-B5713F" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/status-stable-D9BF94" alt="Status: stable">
</p>

<p align="center">
  <a href="README.md">English</a> · <strong>日本語</strong>
</p>

<p align="center">
  <a href="#実際の動き">実際の動き</a> ·
  <a href="#機能">機能</a> ·
  <a href="#しくみ">しくみ</a> ·
  <a href="#はじめかた">はじめかた</a> ·
  <a href="#emebalという名前">名前の由来</a>
</p>

---

Emebalは、Macのメニューバーで動く、軽くて速い翻訳アプリです。どのアプリでもテキストを選び、⌘を押したままCを2回（⌘C C）押すだけ。その場にパネルが開き、Appleの**すぐに出る**翻訳と、Claudeの**自然な**翻訳が並んで表示されます。

アプリの切り替えも、翻訳サイトへのコピペもいりません。選んで、押して、読むだけです。英語だらけのコードレビューも日本語として正しく判別し、関数名やファイルパスはそのまま残します。

<p align="center">
  <img src=".github/assets/screenshot.png" alt="日本語のコードレビューのコメントを英語に翻訳しているEmebal。原文、Appleの翻訳、Claudeの翻訳が横に並んでいる" width="800">
</p>

## 実際の動き

どのアプリでもテキストを選んで、⌘を押したままCを2回。作業中の画面に、小さなパネルがひとつ開くだけです。

<table>
  <tr>
    <td width="50%" valign="top">
      <img src=".github/assets/side-by-side.gif" alt="カジュアルな日本語のメッセージを英語に翻訳。Appleの翻訳がすぐに表示され、続いてClaudeの翻訳が届く" /><br />
      <b>2つの翻訳を並べて</b><br />
      Appleのオンデバイス翻訳がすぐに表示され、その横にClaudeの自然な翻訳が、原文のトーンのまま流れるように届きます。
    </td>
    <td width="50%" valign="top">
      <img src=".github/assets/both-directions.gif" alt="英語のコードレビューを日本語に翻訳。Appleの直訳とClaudeの自然な訳が並んでいる" /><br />
      <b>どの方向にも</b><br />
      いちばん読みやすい言語に翻訳できます。直訳ではぎこちない文も、Claudeなら同僚が書いたような自然な文になります。
    </td>
  </tr>
  <tr>
    <td colspan="2" valign="top">
      <img src=".github/assets/screen-area.gif" alt="「画面の一部を翻訳」。メニューから選び、画面の一部を囲むと、Appleの訳、Claudeの訳が元のテキストの上に表示され、原文にも戻せる" /><br />
      <b>画面のどこでも翻訳</b><br />
      メニューの「画面の一部を翻訳…」を選び、テキストをドラッグで囲むだけ。選択できないテキストでも、翻訳がレイアウトを保ったまま元の位置に表示されます。下のバーでAppleとClaudeを切り替えたり、原文を表示したりできます。
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src=".github/assets/compose-tone.gif" alt="同じ下書きを、作成ウインドウでカジュアルなメッセージにしてから、フォーマルなメッセージに書き直している" /><br />
      <b>ひとつの下書きを、好きなトーンで</b><br />
      メニューの「作成…」を選び、ざっくりした下書きを書いて、カジュアルからフォーマルまでトーンを選ぶだけ。トーンを変えると、Claudeがその場で書き直します。
    </td>
    <td width="50%" valign="top">
      <img src=".github/assets/compose-reply.gif" alt="日本語のメッセージに、英語のメモから返信。Claudeが丁寧な日本語の返信を書いている" /><br />
      <b>相手の言語で返信</b><br />
      届いたメッセージを貼り付けて、自分の言語で返事を書くだけ。Claudeが相手の言語で、場面に合ったトーンの返信に仕上げます。
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src=".github/assets/stats.png" alt="統計ウインドウ。今日、今週、これまでの翻訳数、アクティビティ、過去1年、言語、豆知識" /><br />
      <b>自分の統計</b><br />
      メニューのバージョン番号をクリックすると、どれだけ、どの言語で翻訳したかがわかります。保存されるのは翻訳の回数と言語だけで、Mac上に残ります。テキストは保存されません。
    </td>
    <td width="50%" valign="top">
      <img src=".github/assets/settings.png" alt="Emebalのメニュー。原文、Appleの翻訳、Claudeのスイッチ、その下にClaudeのモデルとClaudeを待機させておく、文字サイズなど" /><br />
      <b>自分好みに</b><br />
      表示する列、Claudeのモデル、文字サイズを、すべてメニューバーから変えられます。
    </td>
  </tr>
</table>

## 機能

- **すぐに出る**：Appleのオンデバイス翻訳が一瞬で表示されます。オフラインでも使え、無料です。
- **自然な訳**：続いてClaudeの翻訳が届きます。原文のトーンを保った自然な訳で、コード、ファイルパス、URLはそのまま残します。
- **速い**：Claudeの翻訳は書かれたそばから表示され、最初の言葉は約1.5秒で出ます。「Claudeを待機させておく」をオンにすると約0.7秒になります（Claude Codeを起動したままにし、約270 MBのメモリを使います）。
- **作成**：メニューの「作成…」を選び、メモやアイデアの箇条書き、ざっくりした下書きを入力して「作成」（⌘↩）を押すと、Claudeが完成した文章を書きます。形式（自動、推敲、メール、メッセージ、文書）と出力言語を選べるので、たとえば日本語の下書きから英語のメールも作れます。「推敲」は、文章の形はそのままに言い回しだけを整えます。口調（カジュアル、フレンドリー、丁寧、フォーマル）も選べ、「自動」なら下書きの口調に合わせます。名前、数字、日付はそのまま残し、勝手に付け足すことはありません。足りない情報は[name]のような空欄になります。
- **返信**：「作成」で、下書きの上の欄に受け取ったメッセージを貼り付けます。伝えたいことをどの言語で書いても、Claudeがメッセージの言語で、相手に合った口調の返信に仕上げます。たとえば、日本語のSlackのメッセージに英語のメモから返信できます。
- **画面の一部を翻訳**：どのアプリでも⇧⌘2を押すか、メニューの「画面の一部を翻訳…」を選び、画面のどこでもドラッグで囲むと、翻訳が元のテキストの上に、レイアウトを保ったまま表示されます。画像や画面共有の表など、選択できないテキストにも使えます。メニューでオンになっているAppleかClaudeで翻訳し、両方オンなら翻訳の上で切り替えられます。画面は止まらないので、会議の画面共有も追えます。翻訳は範囲を選び終えたときの内容のままです。別の範囲を選ぶには翻訳の✕かEscを、終わったらもう一度Escを押します。ショートカットは、メニューの「画面翻訳のショートカット」で変更したりオフにしたりできます。
- **ローマ字**：原文が日本語のときは、Google翻訳のように、その下に読みをローマ字で表示します（「Tōkyō ni ikitai desu」）。変換はMac上で行います。
- **じゃまにならない**：パネルはカーソルの近くに静かに開き、外側をクリックすると閉じます。Dockアイコンもメインウインドウもありません。
- **言語を自動で判別**：翻訳元の言語をMac上で判別します。コードだらけの技術的なメッセージでも、日本語は日本語として正しく判別します。
- **自分好みに**：翻訳先の言語（最初はMacの言語）はパネルで、文字サイズ、表示する列（原文、Apple、Claude）、Claudeのモデルはシンプルなメニューで変えられます。
- **Claudeの使用状況もひと目で**：セッションと週の使用率、セッションがリセットされるまでの時間を、翻訳の横に表示します。
- **翻訳の統計**：メニューのいちばん上にあるバージョン番号をクリックすると、翻訳の記録が見られます。合計、日ごとのグラフ、1年間のアクティビティ、よく使う言語、連続記録など。保存されるのは回数と言語だけで、このMacにのみ保存されます。翻訳したテキストは保存されません。
- **英語と日本語に対応**：Macの言語設定に合わせて表示されます。ほかに、メニューバーからの「クリップボードを翻訳」や「ログイン時に開く」にも対応しています。

## しくみ

| | Appleの翻訳 | Claude |
|---|---|---|
| 速さ | すぐに表示 | 最初の言葉まで約1.5秒（「Claudeを待機させておく」なら約0.7秒） |
| 動作場所 | Mac上（オフライン） | お使いのClaude Code経由 |
| 費用 | 無料 | ご自身のClaudeプランの使用量に含まれます |
| 訳し方 | 直訳寄り | 自然で、原文のトーンを保ち、コードはそのまま |

- **Appleの翻訳**はmacOSに組み込まれていて、Mac上で動作し、無料です。初回のみ、システム設定で言語データのダウンロードが必要な場合があります。
- **Claude**の翻訳は、Macにインストールされている[Claude Code](https://claude.com/claude-code)（Anthropicの`claude`コマンドラインツール。Claudeのデスクトップアプリではありません）を使います。Emebalが認証情報に触れることはありません。Claude Codeがご自身のサインインを使い、使用量はご自身のClaudeプランに含まれます。Claudeは原文のトーンを保ち、コード、識別子、ファイルパス、URLをそのまま残すので、コードレビューや技術的なやりとりにぴったりです。

## はじめかた

### 必要なもの

- macOS 15以降
- ソースからビルドする場合は、Xcode 16以降（Swift 6）
- Claudeの翻訳を使う場合（任意）：[Claude Code](https://claude.com/claude-code)（`claude`コマンドラインツール。Claudeのデスクトップアプリではありません）をインストールし、Claudeアカウントでサインインしておくこと（下記参照）

### Claudeの設定（任意）

Appleの翻訳は設定なしで使えます。Claudeの翻訳を使うには、[Claude Code](https://claude.com/claude-code)をインストールして、Claudeアカウントで一度サインインしてください。APIキーは必要ありません。

<details>
<summary>設定の手順を表示</summary>

<br>

1. Claude Codeをインストールします。

   ```sh
   curl -fsSL https://claude.ai/install.sh | bash
   ```

   ほかのインストール方法（Homebrew、npm）は[Claude Codeのドキュメント](https://code.claude.com/docs/en/setup)にあります。

2. ターミナルで`claude`を実行し、Claudeアカウントでサインインします（サブスクリプションではなくAnthropic Consoleの従量課金を使っている場合は、APIキーでも使えます）。

3. 動作を確認します。

   ```sh
   claude -p "Say hello"
   ```

これで完了です。Emebalは`claude`を自動で見つけ、あなたのサインインを使います。認証情報に触れることはなく、使用量はご自身のClaudeプランに含まれます。Claude Codeがない場合やサインインしていない場合は、Claudeの列にその旨と解決用のボタンが表示され、Appleの翻訳はそのまま使えます。メニューでClaudeをオフにすることもできます。

</details>

### インストール

**ダウンロード**：[最新のリリース](https://github.com/ArnaudDerosin/emebal/releases/latest)から`Emebal-x.y.z.zip`をダウンロードして展開し、Emebalをアプリケーションフォルダに移動します。EmebalはAppleの公証を受けているため、macOSのセキュリティ警告なしで開けます。アップデートしても許可はそのまま保たれます。ただし、1.0.0以前からアップデートするときは、最後に一度だけ、「システム設定」→「プライバシーとセキュリティ」の「アクセシビリティ」と「画面とシステムオーディオの収録」でEmebalを「−」で削除してから、もう一度許可してください。

**アップデート**：Emebalは1日1回、新しいリリースがないかGitHubに確認し、あれば新機能を「ダウンロード」「あとで通知」「このバージョンをスキップ」のボタンと一緒に表示します。スキップしたバージョンは、メニューの「アップデートを確認…」を選ばない限り、もう表示されません。GitHubに送られるのは最新のリリースを尋ねるリクエストだけで、あなたや翻訳したテキストの情報は送られません。

**ソースからビルドする場合**：

```sh
git clone https://github.com/ArnaudDerosin/emebal.git
cd emebal
./scripts/build-app.sh --install
```

Emebalをビルドして`/Applications`に移動し、起動します。EmebalはDockではなく、メニューバー（吹き出しのアイコン）に表示されます。自動で起動させるには、メニューの「ログイン時に開く」をオンにしてください。

アップデートするには、最新の変更を取得して同じコマンドをもう一度実行します。そのあと、「システム設定」→「プライバシーとセキュリティ」→「アクセシビリティ」でEmebalを「−」で削除してから、もう一度許可してください。ソースからビルドすると毎回署名が変わるため、スイッチがオンのままでも、macOSは以前の許可を新しいビルドに適用しません。

コードを編集する場合は、フォルダをXcodeで開くか（`open Package.swift`）、`swift build`を実行してください。`--install`を付けずに`./scripts/build-app.sh`を実行すると、`build/Emebal.app`のビルドだけを行います。

### アンインストール

1. メニューバーのアイコンのメニューで、「ログイン時に開く」がオンならオフにしてから、「Emebalを終了」を選びます。
2. アプリケーションフォルダのEmebalをゴミ箱に入れます。
3. 必要に応じて、残っている項目も削除します。
   - 「システム設定」→「プライバシーとセキュリティ」→「アクセシビリティ」と「画面とシステムオーディオの収録」のEmebal（選択して「−」をクリック）
   - 設定ファイル：`defaults delete io.github.arnaudderosin.emebal`
   - 統計情報：`~/Library/Application Support/Emebal`フォルダ

### アクセシビリティの許可

初めて使うときに、「システム設定」→「プライバシーとセキュリティ」→「アクセシビリティ」でEmebalを許可するよう求められます。⌘C Cのショートカットを検知するために必要です。許可しなくても、メニューバーのアイコンから「クリップボードを翻訳」は使えます。

<details>
<summary>再ビルド後に許可が効かなくなった場合</summary>

<br>

macOSはアクセシビリティの許可をアプリの署名に結びつけています。ソースからのビルドは標準ではアドホック署名になり、署名はビルドのたびに変わります。いったん解決するには、次を実行します。

```sh
tccutil reset Accessibility io.github.arnaudderosin.emebal
```

そのあと、アプリをもう一度開いて許可してください。再ビルドしても許可が保たれるようにするには、自己署名のコード署名証明書を作成し（「キーチェーンアクセス」→「証明書アシスタント」→「証明書を作成…」、固有名の種類は「自己署名ルート」、証明書のタイプは「コード署名」）、その証明書でビルドします。

```sh
EMEBAL_SIGN_IDENTITY="Emebal Local Signing" ./scripts/build-app.sh --install
```

</details>

### 画面収録の許可

「画面の一部を翻訳…」は画面を見る必要があるため、初回は「システム設定」→「プライバシーとセキュリティ」→「画面とシステムオーディオの収録」でEmebalを許可し、アプリを終了して開き直すよう求められます。Emebalはこのコマンドを選んだときに各画面を1枚ずつ撮るだけで、録画はせず、文字の読み取りもMac上で行います。Appleで翻訳するときはMacの外に何も送らず、Claudeのときは、ほかの翻訳と同じく、選んだ範囲のテキストだけをClaudeに送ります。

### スクリプトやほかのアプリから

⌘C Cでテキストを取得できない場合（ターミナルのEmacs、スクリプト、ショートカットなど）は、`emebal://translate`のURLを開きます。

```sh
open -g "emebal://translate?text=Bonjour%20le%20monde"
```

- `text=`：翻訳するテキスト（URLエンコードし、スペースは`%20`）
- `text`なし：クリップボードを翻訳
- `-g`：今使っているアプリを前面にしたまま開く

ターミナルのEmacsで、最後にコピーしたテキストを翻訳するには：

```elisp
(defun emebal-translate-kill ()
  "Show the last kill in Emebal."
  (interactive)
  (call-process "open" nil 0 nil "-g"
                (concat "emebal://translate?text="
                        (url-hexify-string (current-kill 0)))))
```

### 困ったときは

**メニューバーにEmebalのアイコンが見当たらない**：Emebalにはウインドウがなく、メニューバーのアイコンだけで動きます。見当たらない場合は、「システム設定」→「メニューバー」→「メニューバーへの表示を許可」でEmebalをオンにしてください。ノッチのあるMacでは、メニューバーがいっぱいのときにアイコンがノッチの裏に隠れることもあります。

**Emebalが起動しない**（アイコンが出ず、⌘C Cも反応しない）：macOSはアプリを開く前に毎回チェックを行いますが、このチェックがまれに止まってしまうことがあります。Macを再起動するか、ターミナルで次を実行してから、Emebalをもう一度開いてください。

```sh
sudo killall syspolicyd
```

### テスト

```sh
swift test                        # 高速なテストのみ
EMEBAL_LIVE_TESTS=1 swift test    # Claude Codeで実際の翻訳も実行
```

### リリース

ユーザーに伝えたい変更は、変更するたびに[CHANGELOG.md](CHANGELOG.md)の`## [Unreleased]`の下に書いておきます。バージョンを公開するには：

```sh
./scripts/release.sh 0.2.0
```

`main`に未コミットの変更がなく最新であること、テストが通ることを確認し、バージョンの設定、変更履歴への日付の追加、アプリのビルドと署名、Appleの公証、zip化を行います。確認のあと、`v0.2.0`のタグを付けて、変更履歴の内容とzipを添えた[GitHubリリース](https://github.com/ArnaudDerosin/emebal/releases)を公開します。バージョンは[セマンティックバージョニング](https://semver.org/lang/ja/)に従います（新機能は`0.2.0`、修正は`0.1.1`）。

公証には、キーチェーンにあるDeveloper ID証明書と、Appleの公証サービスへのログインが必要です。ログインは[アプリ用パスワード](https://support.apple.com/ja-jp/102654)で一度だけ保存します。

```sh
xcrun notarytool store-credentials emebal --apple-id <Apple ID> --team-id GW39W7Y4AY
```

### 翻訳（ローカライズ）

Emebalの表示言語はmacOSの言語設定に従い、対応していない言語では英語で表示されます。各言語は`Resources/Localization/`内のフォルダ（`en.lproj`、`ja.lproj`…）で、`Localizable.strings`ファイルを含みます。キーは英語のテキスト、値がその翻訳です。

言語を追加するには（例：フランス語）：

1. `ja.lproj`を`fr.lproj`としてコピーし、各値を翻訳します。`%@`などのプレースホルダーは残してください。語順が変わる場合は`%1$@`、`%2$@`と書きます。
2. `swift test`を実行します。すべての言語に英語の文字列がそろっていて、プレースホルダーが一致しているかを確認します。

コード内の表示テキストを変更したら、`./scripts/update-strings.sh`を実行してください。コードから英語の文字列を作り直し、各言語に足りない文字列を表示します。

## Emebalという名前

名前はシュメール語の**eme-bal**（𒅴𒁄）に由来します。「通訳者」を意味し、直訳すると「舌を返す者」です。

| 文字 | 読み | 意味 |
|---|---|---|
| 𒅴 | *eme* | 「舌」。「口」の文字の中にMEを書いたもの |
| 𒁄 | *bal* | 「回す、渡る」 |

翻訳者を表す、知られている中で最も古い言葉のひとつで、この称号を持つ通訳者は4,000年以上前のメソポタミアの記録に登場します。アイコンの2つのくさびは楔形文字の基本の線で、互いに反対を向いています。ひとつの言語が、もうひとつの言語に変わる様子です。

## ライセンス

[MIT](LICENSE)

Emebalは個人のプロジェクトであり、AnthropicやAppleとは提携しておらず、承認を受けたものでもありません。
