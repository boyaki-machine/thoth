#!/bin/bash
#
# Thoth の配布用 DMG を作成する。
#
# 使い方:
#   ./scripts/make_dmg.sh              # ビルドから DMG 作成まで
#   ./scripts/make_dmg.sh --dmg-only   # ビルド済みの Thoth.app から DMG だけ作り直す（見た目の調整用）
#   make dmg                           # 配布用。次の行と同じ
#   ./scripts/make_dmg.sh --developer-id
#                                      # Developer ID で署名し、Apple の公証を受けた DMG を作る
#   ./scripts/make_dmg.sh --developer-id --skip-notarize
#                                      # 署名だけして公証は省く（手元での確認用。配布しないこと）
#
# --developer-id の設定。リポジトリ直下の Signing.local.xcconfig（git 管理外）に「キー = 値」で書く。
# 同じ名前の環境変数があれば、そちらを優先する:
#   THOTH_SIGN_IDENTITY    署名に使う証明書の名前か SHA-1（Developer ID Application が複数あるときだけ必要）
#   THOTH_NOTARY_PROFILE   公証の資格情報のプロファイル名（既定: thoth-notary）。最初に一度だけ登録する:
#                            xcrun notarytool store-credentials thoth-notary
#
# 生成物:
#   build/Thoth-<version>.dmg   （/Applications へドラッグしてインストール）
#
# 注意:
#   - --developer-id を付けない場合は ad-hoc 署名（公証なし）のため、配布先の Mac では
#     初回起動時に Gatekeeper のブロックが出る。右クリック →「開く」、または
#     `xattr -dr com.apple.quarantine /Applications/Thoth.app` で回避する。
#   - Apple Silicon (arm64) 専用ビルド。
#   - macOS 標準の hdiutil・osascript と Xcode 付属のツールのみ使用（追加インストール不要）。
#   - DMG を開いたときのウィンドウ（大きさ・背景の矢印・アイコンの位置）は Finder に
#     AppleScript で設定させる。初回はターミナルから Finder の操作を許可するダイアログが出る。
#     許可しない・失敗した場合は、見た目の設定なしの DMG を作る（中身は同じ）。
#
set -euo pipefail

# リポジトリルートへ移動（scripts/ の 1 つ上）
cd "$(cd "$(dirname "$0")/.." && pwd)"

DMG_ONLY=0
DEVELOPER_ID=0
NOTARIZE=1
for option in "$@"; do
  case "$option" in
    --dmg-only) DMG_ONLY=1 ;;
    --developer-id) DEVELOPER_ID=1 ;;
    --skip-notarize) NOTARIZE=0 ;;
    *)
      # 綴りの間違いで、公証なしの DMG が黙ってできるのを防ぐ
      echo "エラー: 不明なオプションです: $option" >&2
      exit 1 ;;
  esac
done
if [ "$DEVELOPER_ID" = 0 ]; then
  if [ "$NOTARIZE" = 0 ]; then
    echo "エラー: --skip-notarize は --developer-id と一緒に指定してください" >&2
    exit 1
  fi
  NOTARIZE=0
fi

PROJECT="Thoth.xcodeproj"
SCHEME="Thoth"
APP_NAME="Thoth.app"
BUILD_DIR="build"
DERIVED="$BUILD_DIR/DerivedData"
# Swift Package の取得先。ライセンス一覧の生成と共有して、同じものを 2 回取得しない
SOURCE_PACKAGES="$BUILD_DIR/SourcePackages"
INFO_PLIST="Thoth/Supporting Files/Info.plist"
ENTITLEMENTS="Thoth/Supporting Files/Thoth.entitlements"

# 配布物に埋め込まれるパスからホームフォルダ（ユーザー名）を除くための作業場所。
# $TMPDIR は環境によってホームフォルダ配下を指すので、macOS のユーザー用一時フォルダを直接使う
WORK_DIR="$(mktemp -d "$(getconf DARWIN_USER_TEMP_DIR)thoth-dmg.XXXXXX")"
VERIFY_MOUNT=""
# 確認用にマウントした DMG を取り外してから、作業場所を消す
cleanup() {
  if [ -n "$VERIFY_MOUNT" ]; then
    hdiutil detach "$VERIFY_MOUNT" -force -quiet || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

# 配布物にビルドした Mac のホームフォルダのパスが残っていたら止める
assert_no_home_path() {
  if grep -aqF "$HOME/" "$1"; then
    echo "エラー: ホームフォルダのパスが含まれています: $1" >&2
    exit 1
  fi
}

# Signing.local.xcconfig を読む。行頭の // は注釈。環境変数で指定済みのものは上書きしない。
# 綴りの間違いに気づけるよう、知らない行があれば止める
SIGNING_SETTINGS="Signing.local.xcconfig"
load_signing_settings() {
  [ -f "$SIGNING_SETTINGS" ] || return 0
  local line number=0 pattern='^[[:space:]]*(THOTH_SIGN_IDENTITY|THOTH_NOTARY_PROFILE)[[:space:]]*=[[:space:]]*(.*)$'
  while IFS= read -r line || [ -n "$line" ]; do
    number=$((number + 1))
    line="${line%"${line##*[![:space:]]}"}"
    [[ "$line" =~ ^[[:space:]]*(//.*)?$ ]] && continue
    if ! [[ "$line" =~ $pattern ]]; then
      # 行の内容には氏名が入り得るので表示しない
      echo "エラー: $SIGNING_SETTINGS の $number 行目を読めません（「キー = 値」の形で、THOTH_SIGN_IDENTITY か THOTH_NOTARY_PROFILE を書いてください）" >&2
      return 1
    fi
    if [ -z "${!BASH_REMATCH[1]:-}" ]; then
      printf -v "${BASH_REMATCH[1]}" '%s' "${BASH_REMATCH[2]}"
    fi
  done < "$SIGNING_SETTINGS"
}

# 署名に使う Developer ID Application 証明書の SHA-1（設定で名前を指定した場合は名前）を返す。
# 証明書の名前（開発者の氏名が入る）は画面にも出さない
find_developer_id() {
  if [ -n "${THOTH_SIGN_IDENTITY:-}" ]; then
    echo "$THOTH_SIGN_IDENTITY"
    return
  fi
  local identities count
  identities="$(security find-identity -v -p codesigning | awk '/"Developer ID Application: /{print $2}' | sort -u)"
  count="$(printf '%s' "$identities" | grep -c . || true)"
  if [ "$count" = 0 ]; then
    echo "エラー: Developer ID Application の証明書がキーチェーンにありません。" >&2
    echo "        Xcode > Settings > Accounts > Manage Certificates で作成してください。" >&2
    return 1
  fi
  if [ "$count" -gt 1 ]; then
    echo "エラー: Developer ID Application の証明書が複数あります。使うものの SHA-1 を THOTH_SIGN_IDENTITY に指定してください:" >&2
    echo "$identities" >&2
    return 1
  fi
  echo "$identities"
}

# DMG を Apple へ送って公証を受け、結果（チケット）を DMG に添付する。
# 公証は中の Thoth.app にも及び、DMG を開いてコピーしたアプリも警告なしで起動できる
notarize_dmg() {
  local dmg="$1" result="$WORK_DIR/notary.json" status id
  # 結果が Invalid でも終了コードが 0 のことがあるので、status で判断する
  xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait \
    --output-format json > "$result" || true
  status="$(plutil -extract status raw -o - "$result" 2>/dev/null || true)"
  if [ "$status" != "Accepted" ]; then
    echo "エラー: 公証を受けられませんでした (status: ${status:-不明})" >&2
    cat "$result" >&2
    id="$(plutil -extract id raw -o - "$result" 2>/dev/null || true)"
    if [ -n "$id" ]; then
      xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
    fi
    return 1
  fi
  xcrun stapler staple "$dmg"
}

# 署名に、Developer ID の要件・Apple のタイムスタンプがあるかを確かめる
assert_developer_id() {
  local requirement='anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13]'
  local display
  codesign --verify --strict --deep -R="$requirement" "$1"
  display="$(codesign -dvv "$1" 2>&1)"
  if ! grep -q '^Timestamp=' <<<"$display"; then
    echo "エラー: 署名に Apple のタイムスタンプがありません: $1" >&2
    return 1
  fi
}

# できあがった DMG を、利用者が受け取るものとして確かめる。
# 公証を受けたときは、DMG も中のアプリも Gatekeeper が「公証済み」として通すことまで見る
verify_dmg() {
  local dmg="$1" mount="$WORK_DIR/verify" app display assessment
  hdiutil verify -quiet "$dmg"
  assert_developer_id "$dmg"
  mkdir -p "$mount"
  hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mount" >/dev/null
  VERIFY_MOUNT="$mount"
  app="$mount/$APP_NAME"
  assert_developer_id "$app"
  display="$(codesign -dvv "$app" 2>&1)"
  if ! grep -qE '^CodeDirectory .*flags=[^ ]*\(([^)]*,)?runtime[,)]' <<<"$display"; then
    echo "エラー: Thoth.app に Hardened Runtime が付いていません" >&2
    return 1
  fi
  if [ "$NOTARIZE" = 1 ]; then
    xcrun stapler validate "$dmg"
    spctl --assess --type open --context context:primary-signature "$dmg"
    assessment="$(spctl --assess --type execute -vv "$app" 2>&1 || true)"
    if ! grep -q '^source=Notarized Developer ID$' <<<"$assessment"; then
      # origin= の行には開発者の氏名が入るので表示しない
      echo "エラー: Gatekeeper が Thoth.app を公証済みと判定しません:" >&2
      grep -v '^origin=' <<<"$assessment" >&2 || true
      return 1
    fi
  fi
  hdiutil detach "$mount" -quiet
  VERIFY_MOUNT=""
}

# .DS_Store に記録されたウィンドウの寸法が、すべて「幅 高さ」と一致するか。
# Finder は寸法を "{{左, 上}, {幅, 高さ}}" の文字列で書く。古い寸法が 1 つでも残っていれば不一致とみなす
window_size_is_recorded() {
  local store="$1" expected="{$2, $3}}" bounds
  bounds="$(LC_ALL=C grep -aoE '\{\{-?[0-9.]+, -?[0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}' "$store" 2>/dev/null || true)"
  [ -n "$bounds" ] || return 1
  ! grep -qvF "$expected" <<<"$bounds"
}

# 時間の掛かるビルドの前に、署名と公証の準備ができているかを確かめる
if [ "$DEVELOPER_ID" = 1 ]; then
  load_signing_settings
  SIGN_IDENTITY="$(find_developer_id)"
fi
if [ "$NOTARIZE" = 1 ]; then
  NOTARY_PROFILE="${THOTH_NOTARY_PROFILE:-thoth-notary}"
  if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null; then
    echo "エラー: 公証の資格情報（プロファイル: ${NOTARY_PROFILE}）を使えません。次のコマンドで登録してください:" >&2
    echo "        xcrun notarytool store-credentials $NOTARY_PROFILE" >&2
    echo "        登録済みの別のプロファイルを使う場合は、$SIGNING_SETTINGS に THOTH_NOTARY_PROFILE = <名前> と書いてください" >&2
    exit 1
  fi
fi

# バージョンを Info.plist（CFBundleShortVersionString）から取得
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST")"

# リリース日 = バージョンタグ v<version> をつけた日（注釈タグの tagger 日付）。
# バージョンタブに表示するため THOTH_RELEASE_DATE としてビルドへ注入する。
# タグが未作成の場合は空（＝リリース日ラベルは表示されない）。
# DMG のウィンドウ。寸法とアイコンの中心は scripts/make-dmg-background.swift の定数と揃える。
# 高さは、macOS 27 の Finder が下端に出すバー（ボリューム名の表示。約 27pt。DMG 側からは消せない）が
# 重なっても、案内文（上端から約 315pt まで）が隠れないようにしてある
DMG_WINDOW_WIDTH=560
DMG_WINDOW_HEIGHT=370
DMG_ICON_SIZE=128
DMG_ICON_Y=160
DMG_APP_X=150
DMG_APPLICATIONS_X=410

RELEASE_DATE="$(git for-each-ref --format='%(taggerdate:short)' "refs/tags/v.$VERSION" 2>/dev/null | head -1)"
if [ -z "$RELEASE_DATE" ]; then
  echo "警告: タグ v.$VERSION が見つかりません。リリース日は未設定でビルドします。" >&2
  echo "      （通常は develop を main へマージし v.$VERSION タグを付けた後に実行します）" >&2
else
  echo "==> リリース日: $RELEASE_DATE (タグ v.$VERSION より)"
fi

APP_PATH="$DERIVED/Build/Products/Release/$APP_NAME"

if [ "$DMG_ONLY" = 0 ]; then
echo "==> 開発ツールを用意 (scripts/tool.sh --install)"
# SwiftGen・BartyCrouch はビルドフェーズで使う。取得済みなら何もしない
scripts/tool.sh --install

echo "==> サードパーティライセンス一覧を作り直す (scripts/update-acknowledgements.swift)"
# Swift Package を取得し、その LICENSE から Acknowledgements.md と NOTICE を作る。
# 配布物に同梱する一覧を、固定しているパッケージの版と確実に揃えるため、毎回実行する
scripts/update-acknowledgements.swift
if ! git diff --quiet -- Thoth/Resources/Acknowledgements.md NOTICE; then
  echo "警告: ライセンス一覧が更新されました。Thoth/Resources/Acknowledgements.md と NOTICE をコミットしてください。" >&2
fi

echo "==> Release ビルド (Thoth v$VERSION)"
# SwiftLint はビルド時に走るが、配布ビルドを速くするためスキップする。
# ARCHS はコマンドラインで渡すと Swift Package のターゲットにも効く
# （プロジェクトの ARCHS = arm64 はパッケージには引き継がれず、x86_64 も入ってしまう）
# 依存パッケージの #file はソースの絶対パスのままバイナリへ埋め込まれ、-file-prefix-map でも
# 置き換えられない。ホームフォルダの外へコピーしたパッケージでビルドする。
# シンボルテーブルのデバッグ情報にもソースと .o の絶対パスが入るので、デバッグ情報だけ取り除く
RELEASE_PACKAGES="$WORK_DIR/SourcePackages"
cp -R "$SOURCE_PACKAGES" "$RELEASE_PACKAGES"
SKIP_SWIFTLINT=1 xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -derivedDataPath "$DERIVED" \
  -clonedSourcePackagesDirPath "$RELEASE_PACKAGES" \
  ARCHS=arm64 \
  DEPLOYMENT_POSTPROCESSING=YES \
  STRIP_INSTALLED_PRODUCT=YES \
  STRIP_STYLE=debugging \
  THOTH_RELEASE_DATE="$RELEASE_DATE" \
  build
fi

if [ ! -d "$APP_PATH" ]; then
  echo "エラー: ビルド成果物が見つかりません: $APP_PATH" >&2
  exit 1
fi
assert_no_home_path "$APP_PATH/Contents/MacOS/Thoth"

# DMG 用のステージング（Thoth.app + /Applications へのシンボリックリンク + 背景画像）
STAGING="$BUILD_DIR/dmg_staging"
rm -rf "$STAGING"
mkdir -p "$STAGING/.background"
cp -R "$APP_PATH" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

if [ "$DEVELOPER_ID" = 1 ]; then
  echo "==> Thoth.app に Developer ID で署名"
  # 公証には Hardened Runtime と、Apple のタイムスタンプ（--timestamp。ネットワークが要る）が必要。
  # 依存は静的にリンクしていて、中に別の実行ファイルは無い。増えたら内側から先に署名する必要があるので止める
  if [ -n "$(find "$STAGING/$APP_NAME/Contents" \( -name '*.framework' -o -name '*.dylib' -o -name '*.xpc' -o -name '*.appex' -o -name '*.app' \) -print -quit)" ]; then
    echo "エラー: Thoth.app の中に、個別に署名が要るコードがあります。make_dmg.sh の署名の手順を見直してください" >&2
    exit 1
  fi
  codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" \
    --sign "$SIGN_IDENTITY" "$STAGING/$APP_NAME"
fi

echo "==> 背景画像を作成 (scripts/make-dmg-background.swift)"
# 通常用と Retina 用を描き、1 つの TIFF にまとめる（Finder が画面に合う方を使う）
scripts/make-dmg-background.swift "$BUILD_DIR/dmg_background.png" 1
scripts/make-dmg-background.swift "$BUILD_DIR/dmg_background@2x.png" 2
tiffutil -cathidpicheck "$BUILD_DIR/dmg_background.png" "$BUILD_DIR/dmg_background@2x.png" \
  -out "$STAGING/.background/background.tiff" >/dev/null

DMG_PATH="$BUILD_DIR/Thoth-$VERSION.dmg"
# Finder は背景画像の参照として、この DMG の場所を .DS_Store に記録する。ホームフォルダの外に作る
DMG_RW="$WORK_DIR/Thoth-$VERSION.rw.dmg"
VOLUME_NAME="Thoth $VERSION"
rm -f "$DMG_PATH" "$DMG_RW"

# 同じ名前のボリュームが開いていると Finder が取り違えるので、先に取り外す
if [ -d "/Volumes/$VOLUME_NAME" ]; then
  hdiutil detach "/Volumes/$VOLUME_NAME" -quiet || hdiutil detach "/Volumes/$VOLUME_NAME" -force -quiet || true
fi

echo "==> 書き込み可能な DMG を作成し、ウィンドウの見た目を設定"
# 一度 UDRW（読み書き可）で作ってマウントし、Finder に .DS_Store を書かせてから圧縮する
hdiutil create \
  -volname "$VOLUME_NAME" \
  -srcfolder "$STAGING" \
  -fs HFS+ \
  -format UDRW \
  -ov \
  "$DMG_RW" >/dev/null
MOUNT_DIR="$(hdiutil attach "$DMG_RW" -readwrite -noverify -noautoopen | awk -F'\t' '/\/Volumes\//{print $NF}' | tail -1)"
if [ -z "$MOUNT_DIR" ]; then
  echo "エラー: DMG をマウントできません: $DMG_RW" >&2
  exit 1
fi

# Finder の座標はウィンドウ左上が原点。bounds はタイトルバーを含むので、その分を足す
# （macOS 27 のタイトルバーは約 32pt。足りないと下端の案内文が見切れる）
TITLE_BAR_HEIGHT=32
WINDOW_LEFT=200
WINDOW_TOP=120
WINDOW_OUTER_HEIGHT=$((DMG_WINDOW_HEIGHT + TITLE_BAR_HEIGHT))
set_window_appearance() {
  osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$VOLUME_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {$WINDOW_LEFT, $WINDOW_TOP, $((WINDOW_LEFT + DMG_WINDOW_WIDTH)), $((WINDOW_TOP + WINDOW_OUTER_HEIGHT))}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to $DMG_ICON_SIZE
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.tiff"
    set position of item "$APP_NAME" of container window to {$DMG_APP_X, $DMG_ICON_Y}
    set position of item "Applications" of container window to {$DMG_APPLICATIONS_X, $DMG_ICON_Y}
    -- 閉じるときに .DS_Store へ書かれる。閉じてから開き直すと、書き込み前の既定の寸法で上書きされることがある
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
}

# Finder は、設定した寸法ではなく既定の寸法（920 × 464 の横長）を .DS_Store に残すことがある。
# ファイルの有無だけでは気づけないので、記録された寸法まで確かめ、違えば設定し直す
WINDOW_STATE="unrecorded"
for attempt in 1 2 3; do
  if ! set_window_appearance; then
    WINDOW_STATE="failed"
    break
  fi
  # Finder が .DS_Store を書き終えるのを待つ（最大 10 秒）
  for _ in $(seq 1 20); do
    if window_size_is_recorded "$MOUNT_DIR/.DS_Store" "$DMG_WINDOW_WIDTH" "$WINDOW_OUTER_HEIGHT"; then
      WINDOW_STATE="recorded"
      break 2
    fi
    sleep 0.5
  done
  echo "    ウィンドウの寸法が正しく記録されませんでした（$attempt 回目）" >&2
  # 古い寸法を残さないよう、消してから設定し直す
  rm -f "$MOUNT_DIR/.DS_Store"
done

case "$WINDOW_STATE" in
  recorded)
    assert_no_home_path "$MOUNT_DIR/.DS_Store" ;;
  failed)
    echo "警告: Finder でウィンドウの見た目を設定できませんでした（Finder の操作が許可されていない等）。" >&2
    echo "      見た目の設定なしで続けます。システム設定 > プライバシーとセキュリティ > オートメーション で許可できます。" >&2 ;;
  *)
    if [ "$DEVELOPER_ID" = 1 ]; then
      echo "エラー: ウィンドウの寸法を記録できないため、配布用の DMG を作らずに止めます。" >&2
      echo "        --dmg-only を付けると、ビルドを省いてやり直せます。" >&2
      hdiutil detach "$MOUNT_DIR" -quiet || hdiutil detach "$MOUNT_DIR" -force -quiet || true
      exit 1
    fi
    echo "警告: ウィンドウの寸法を記録できませんでした。見た目の設定なしで続けます。" >&2 ;;
esac
# 隠しファイルを表示する設定の Finder でも背景のフォルダが見えないようにする
chflags hidden "$MOUNT_DIR/.background"
# Finder が作る .fseventsd などは DMG に不要
rm -rf "$MOUNT_DIR/.fseventsd"
sync
hdiutil detach "$MOUNT_DIR" -quiet || hdiutil detach "$MOUNT_DIR" -force -quiet

echo "==> 圧縮 DMG を作成: $DMG_PATH"
# UDZO: 圧縮 read-only。署名と公証が済むまでは作業場所に置き、途中で失敗したものを完成品と取り違えないようにする
DMG_FINAL="$WORK_DIR/Thoth-$VERSION.dmg"
hdiutil convert "$DMG_RW" -format UDZO -imagekey zlib-level=9 -o "$DMG_FINAL" >/dev/null

if [ "$DEVELOPER_ID" = 1 ]; then
  echo "==> DMG に Developer ID で署名"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_FINAL"
fi
if [ "$NOTARIZE" = 1 ]; then
  echo "==> Apple の公証を受ける（DMG を Apple へ送り、結果を待つ。数分かかることがある）"
  notarize_dmg "$DMG_FINAL"
fi
if [ "$DEVELOPER_ID" = 1 ]; then
  echo "==> できあがった DMG の署名と、Gatekeeper の判定を確認"
  verify_dmg "$DMG_FINAL"
fi
mv "$DMG_FINAL" "$DMG_PATH"

rm -f "$DMG_RW"
rm -rf "$STAGING"

echo ""
echo "==> 完成: $DMG_PATH"
echo "    DMG を開き、Thoth.app を Applications へドラッグしてください。"
if [ "$NOTARIZE" = 1 ]; then
  echo "    Developer ID 署名・公証済みで、Gatekeeper の判定も確認しました。"
elif [ "$DEVELOPER_ID" = 1 ]; then
  echo "    Developer ID で署名しましたが、公証は受けていません。手元での確認用です（配布しないでください）。"
else
  echo "    配布先の初回起動でブロックされたら、右クリック→「開く」で許可します。"
fi
