# FLX4 Verify v0.1 — 最小検証アプリ

iPadを画面にしてFLX4でDJアプリを自作できるか、その配管だけを先に確かめるための試作。
RX3風UI・2デッキ・波形・export.pdb読み込みは、ここが通ってから。

## 確かめること（3つだけ）

1. **MIDIソース**にFLX4の名前が出るか
2. ボタン／ノブ／フェーダー／ジョグを触ると、**生MIDIがログに流れるか**（ch・Note/CC番号・値そのまま）
3. **音声出力先がFLX4**になり、選んだ曲がFLX4のMASTER／ヘッドホンから鳴るか

FLX4はUSB MIDI／オーディオともクラスコンプライアント（Mixxx公式マニュアルで確認済み）で、
マスター=1-2ch、ヘッドホン=3-4ch。ただしキズキのiPad mini（iPadOS 27.2.1）＋個体での実機確認は未確認。
だからこの検証アプリがある。

## ビルド（iMacにXcode不要）

1. GitHubに新しいリポジトリを作る（privateでOK）
2. このフォルダの中身をそのままアップロード／pushする
   （`.github/workflows/build-ipa.yml` も含める。隠しフォルダなので注意）
3. リポジトリの **Actions** タブ →「Build unsigned IPA」→ **Run workflow**
4. 終わったら実行結果ページ下部の **Artifacts** から `FLX4Verify-ipa` をダウンロード
   → 中の `FLX4Verify.ipa` が未署名アプリ本体
5. そのIPAを、iPad側で用意したインストール手段（SideStore等）で入れる

ビルドが赤くなったら、Actionsのエラーログをそのままミューに投げて。直す。

## 実機テストの順番

1. FLX4の電源端子に9V/3Aアダプタ（または対応モバイルバッテリー）を繋ぐ
   ※iPadからの給電だけでは足りない
2. iPadとFLX4のデバイス接続用USB-Cをケーブルで繋ぐ
3. アプリ起動 → ①にFLX4名が出るか。出なければ「再スキャン」
4. PLAY／CUE／パッド／EQノブ／クロスフェーダー／ジョグ（上・側面）を一通り触る
   → ②とログに反応が出るか。**スクショ1枚あると次のマッピング作業が一気に進む**
5. 「曲を選ぶ」でiPad内の曲を選び再生 → FLX4側から音が出るか、
   ③の出力先表示がFLX4になっているか

## 判定

- ①②③全部OK → 配管開通。次は2デッキ＋波形＋ライブラリ（DJ FRIENDSのexport.pdb解析を移植）
- ①が出ない → ケーブル／電源／接続順の問題を切り分け（アプリの問題ではない可能性が高い）
- ③がiPadスピーカーのまま → USBオーディオとして掴めてない。接続順を変えて再確認

## 中身

- `Sources/FLX4Verify/ContentView.swift` — 本体（CoreMIDI監視＋AVAudioPlayer再生＋出力先表示）
- `project.yml` — XcodeGen用プロジェクト定義（iPad専用、iOS 17+）
- `.github/workflows/build-ipa.yml` — GitHub Actionsで未署名IPAを作るワークフロー
