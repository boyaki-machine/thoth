.DEFAULT_GOAL := help
.PHONY: help dmg

# make_dmg.sh へ追加で渡すオプション（例: make dmg DMG_OPTIONS=--dmg-only）
DMG_OPTIONS ?=

help:
	@printf '%s\n' \
	  'make dmg   Developer ID で署名し、Apple の公証と Gatekeeper の判定の確認まで済ませた配布用 DMG を作る' \
	  '           （build/Thoth-<version>.dmg。準備は docs/DEVELOPMENT_JP.md の「配布用 DMG の作成」）' \
	  '           DMG_OPTIONS=--dmg-only でビルドを省き、ビルド済みのアプリから作り直す'

dmg:
	./scripts/make_dmg.sh --developer-id $(DMG_OPTIONS)
