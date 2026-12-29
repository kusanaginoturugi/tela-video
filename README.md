# tela で動画を作る

[tela](https://github.com/sfumato-ai/tela)（MiniMax H3 を動かす C++/CUDA のエンジン）を手元の PC に入れて、文章から音声つきの動画を作るための一式。VRAM 12GB の GPU で動いた設定に固定してある。

LLM（Claude Code など）に任せるなら、このフォルダで起動して「AGENTS.md を読んで環境を作り、テスト動画を 1 本作って」と頼む。

## 自分でやる場合

```sh
./check.sh                    # この PC で動きそうか調べる（何も変更しない）
./setup.sh                    # tela 本体と重み（約 32GB）を入れる
./gen.sh prompts/cat.txt      # 2.3 秒のテスト動画 → out/cat-42.mp4
```

## 全体の流れ

```mermaid
flowchart TD
  A["check.sh<br>GPU・ドライバ<br>空き容量を調べる"] --> B{NG はある?}
  B -- ある --> C[直す] --> A
  B -- ない --> D["setup.sh<br>本体と重みを取得<br>ハッシュを照合"]
  D --> E["gen.sh<br>テスト動画を 1 本"]
  E --> F{映像と音は出た?}
  F -- 出ない --> G["AGENTS.md の<br>「はまった所」<br>を見る"] --> E
  F -- 出た --> H["自分の<br>プロンプトで作る"]
  F -- 出た --> I["作例「松」を<br>作り直す"]
```

「松」の作り方の図は [examples/matsu](examples/matsu) にある。

## 必要なもの

- Linux x86_64、NVIDIA RTX 30/40/50 系、CUDA 12.8 以上に対応したドライバ
- ディスク約 35GB、`curl` `ffmpeg`
- 作例を組み立てるときだけ `python3` `numpy` `scipy`

確かめたのは RTX 4070 12GB・RAM 31GB・Arch Linux の 1 台だけ。その PC では 864x480 の動画 1 秒あたり約 14〜17 秒かかり、VRAM は 12GB をほぼ使い切る。

## 入る場所

| もの | 場所 | 変えるとき |
|---|---|---|
| 本体 | `~/.local/opt/tela-0.5.25` | `TELA_PREFIX` |
| コマンド | `~/.local/bin/tela`（リンク） | `TELA_BIN_DIR` |
| 重み | `~/.tela/models` | `TELA_MODELS` |

消すときは、この 3 つを消せば元に戻る。

## 作例

1 本の動画をフル HD にするだけなら、`./setup.sh --upscaler` で重みを足して次を実行する。

```sh
tela render -i in.mp4 --upscaler relayvsr-x4 --vram-budget 10gb -o x4.mp4
ffmpeg -i x4.mp4 -vf 'scale=1944:1080:flags=lanczos,crop=1920:1080' out.mp4
```

[examples/matsu](examples/matsu)：猫が飼い主を待つ 54 秒の短編「松」。プロンプト、シード、日没の合成、編集、音まで入っていて、作り直せる。

[examples/matsu-ltx](examples/matsu-ltx)：同じ短編を LTX-2.5 で撮り直してみた、比較用の試作。導入から撮影まで動くが、作品としては H3 版に届かなかった。何が違ったかを書いてある。

LTX-2.5 で撮った試作のカット（H3 の画像ではない）：

![LTX-2.5 で撮った比較用の試作](examples/matsu-ltx/stills/sheet.jpg)

## 使う前に読むこと

このリポジトリに重み・本体・録音は入っていない。それぞれ配布元のライセンスに従う。以下は 2026-12 に読んだ要約なので、公開や仕事で使う前に原文を確かめること。

- **tela**：BUSL-1.1。個人や、売上などが 100 万ドル未満なら無料
- **MiniMax H3 の重み**：使える地域に制限がある。日本は対象内、EU・英国・韓国・米国は対象外。**生成した動画や画像の使用・配布・表示も、対象外の地域では許されていない**（第 5 条 4 項）。世界に公開する前に原文を読むこと。商用では "MiniMax H3" の表示などの条件がつく
- **録音**：[CREDITS.md](examples/matsu/sound/CREDITS.md)。京都の足音だけ CC BY-SA 3.0

tela は、できた動画にプロンプト・シード・全設定を埋め込む。`-i` で画像を渡すと**画像のフルパス（ユーザー名を含む）も入る**。生のファイルを配る前に消すこと。

```sh
ffmpeg -i in.mp4 -map_metadata -1 -c copy out.mp4
```
