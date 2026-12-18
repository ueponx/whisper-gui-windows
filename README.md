# whisper-gui-windows

whisper.cppのVulkan版を、Windowsの画面から操作するための簡易GUIです。PowerShellだけで動き、追加のインストールは要りません。

音声ファイルを選んでボタンを押すと、ffmpegでのwavへの変換から、whisper.cppでの文字起こしまでを一度に実行します。

![画面](images/screenshot.png)

## 解説記事

作り方や、オプションの選び方を検証した経緯は、次の記事に書いています。

* [【AMD Radeon】whisper.cppのVulkan版を動かして日本語の録音を文字起こししてみた（uepon日々の備忘録）](https://uepon.hatenadiary.com/entry/XXXX/XX/XX/XXXXXX)

## できること

* 入力ファイルを、ファイル選択かドラッグ&ドロップで指定する（m4a、mp3、wav、aac、flac、ogg、mp4、mkv）
* `models`フォルダにあるWhisperのモデルを一覧から選ぶ（`ggml-large-v3.bin`があれば、それが既定で選ばれる）
* 言語を`ja`、`en`、`auto`（自動判定）から選ぶ
* VADで無音や雑音の区間を飛ばす（VADのモデルは`models`フォルダーから自動で探す）
* 先頭から指定した分だけを処理する（テスト用、1〜600分）
* 同じ文の繰り返しを抑える
* 用語リストを`--prompt`として渡す
* 出力をtxt（本文のみ）とsrt（時刻つき）から選ぶ

画面の下には、実行したコマンドとログが流れます。終わったあとには、ログから探したGPUのデバイス名の行も表示します。

## 前提

このリポジトリには、whisper.cpp本体とモデルは含まれていません。先に次のものを用意してください。

* Windows 11
* Windows PowerShell 5.1（Windowsに標準で入っているもの）
* [whisper.cpp](https://github.com/ggml-org/whisper.cpp)をVulkan版でビルドした`whisper-cli.exe`と、各DLL
* Whisperのモデル（ggml形式、例 `ggml-large-v3.bin`）
* VADのモデル（例 `ggml-silero-v6.2.0.bin`、VADを使う場合）
* ffmpeg（`bin`フォルダーに置くか、PATHを通す）

ビルドとモデルの用意の手順は、上の解説記事に書いています。

## フォルダー構成

作業フォルダ（例 `D:\whisper`）の直下に、次のように置きます。

```text
D:\whisper\
  WhisperGui.ps1          このリポジトリのファイル
  StartWhisperGui.bat     このリポジトリのファイル
  bin\                    whisper-cli.exe、各DLL、（あれば）ffmpeg.exe
  models\                 WhisperのモデルとVADのモデル
  out\                    文字起こしの結果（自動で作られる）
  temp\                   変換用のwav（自動で作られ、終わると消える）
```

⚠️ `WhisperGui.ps1`と`StartWhisperGui.bat`は、`bin`の中ではなく、作業フォルダーの直下に置いてください。GUIは、自分の置かれたフォルダーを基準に`bin`と`models`を探します。

## 使い方

1. `WhisperGui.ps1`と`StartWhisperGui.bat`を、作業フォルダーの直下に置く
2. `StartWhisperGui.bat`をダブルクリックする
3. 入力ファイルを選ぶ。モデルと言語を確認し、必要なら用語リストを入れる
4. 最初は「先頭から指定した分だけ処理する」にチェックを入れ、5分ほどで試す
5. 「文字起こし開始」を押す

結果は`out`フォルダーに、`入力ファイル名.txt`と`入力ファイル名.srt`の名前で保存されます。テスト用に先頭だけを処理したときは、`入力ファイル名_test.txt`のように`_test`が付きます。

## 繰り返しを抑えるの動き

「繰り返しを抑える」にチェックを入れると、用語リストの有無で指定が変わります。

| 用語リスト | 付くオプション |
|---|---|
| あり | `-mc 64` |
| なし | `-mc 0` |

`-mc 0`を指定すると、`--prompt`で渡した用語リストが使われなくなるためです。同じ現象は[whisper.cppのIssue #4098](https://github.com/ggml-org/whisper.cpp/issues/4098)でも報告されています。

用語リストは、読点か改行で区切って入れます。改行は読点に置き換えて渡します。

## 注意点

* `WhisperGui.ps1`は、UTF-8（BOM付き）で保存されています。編集するときは、BOM付きのまま保存してください。BOMがないと、Windows PowerShell 5.1で日本語が文字化けします。GitHubのWeb画面で直接編集すると、BOMが外れることがあります
* `StartWhisperGui.bat`は、起動している間だけPowerShellの実行ポリシーを回避しています。中身を確認してから使ってください
* VADの1区間の最大秒数（`--vad-max-speech-duration-s`）を指定する欄はまだありません。長い発話の区間で文字起こしが抜けるときは、コマンドで`--vad-max-speech-duration-s 30`を付けて実行してください

## 動作を確認した環境

* Windows 11
* Windows PowerShell 5.1
* AMD Radeon AI PRO R9700（ドライバ 32.0.32029.2010）
* whisper.cpp コミット [c331e9c](https://github.com/ggml-org/whisper.cpp/commit/c331e9ca30b539cb5104150cabd654b6d6cd011c)
* ggml-large-v3.bin、ggml-silero-v6.2.0.bin

[動作確認の範囲（起動のみ、5分のテストまで、など）]

## ライセンス

MIT Licenseです。詳しくは`LICENSE`を見てください。

whisper.cpp、Whisperのモデル、ffmpegは、それぞれのライセンスに従います。
