# ClaudeUsageBar

Claude Codeの使用状況をメニューバーに表示するアプリ。`~/.claude/projects` のログを集計し、サーバー側の使用率も取得。

- 非公式ツール。Anthropicとは無関係
- 使用率の取得には、キーチェーン内のClaude CodeのOAuth情報と非公開のAPIを利用。予告なく動かなくなる可能性あり
- ロゴ画像は同梱なし。`logo.png` (512x512) を自分で用意して配置

## 必要なもの

macOS (swiftc が必要: `xcode-select --install`)

## 使い方

```sh
./build.sh
```

## メモ

Claude と一緒に作成。
