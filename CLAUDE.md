# Thoth

pb の MCP に接続できるときは、作業前に `vision`（価値観・世界観）と `rules`（規約）を読んで従う。このファイルと食い違う場合は pb を優先する。

## コマンド

```bash
# 関係するスペックだけ（作業中）
SKIP_SWIFTLINT=1 xcodebuild -project Thoth.xcodeproj -scheme Thoth -configuration Debug test \
  -destination 'platform=macOS,arch=arm64' ENABLE_TESTABILITY=YES -only-testing:ThothTests/<スペック名>

# 全テスト（統合の確認を求める前）: 上から -only-testing を外す

# リント（違反 0 件が条件）
scripts/tool.sh swiftlint
```

ビルドや DMG の作成は `docs/DEVELOPMENT_JP.md`、データ形式・暗号・設計判断は `docs/DESIGN_JP.md` にある。

## 確認が必要な操作

develop への直接コミットとマージ、main へのマージ、タグの付与、push は、オーナーの指示を受けてから行う。feature ブランチ内のコミットは自由に行ってよい。

## 間違えやすい点

- ファイルを追加したら `Thoth.xcodeproj/project.pbxproj` に登録する。登録漏れのテストは、エラーも出ずに実行されない。
- キーチェーンの保存形式（`SecureUserData` / `SecureMenuItem.Field`）を変えるときは、旧バージョンに戻しても読めることまで確かめる。`Field.Kind` に値を足すと、旧バージョンが全件を読めなくなる（種別は `contentKind` で足す）。
- 依存を変えたら `scripts/update-acknowledgements.swift` を実行する。忘れると `AcknowledgementsSpec` が落ちる。
- 公開リポジトリなので、本名・ローカルパス・実在の秘密をコード・文書・テスト・コミットに入れない。
