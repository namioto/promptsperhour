#!/usr/bin/env bash
# Builds and publishes a release, then updates the Homebrew cask
#   Scripts/release.sh          tag, GitHub release, and cask PR for the version in Scripts/bundle.sh
#   Scripts/release.sh --local  zip and a cask pointing at the local file, for testing (no tag, no upload)
set -euo pipefail
cd "$(dirname "$0")/.."

REPO=namioto/promptsperhour
TAP=namioto/homebrew-tap
export GH_CONFIG_DIR="${GH_CONFIG_DIR:-$HOME/.config/gh-personal}"

VERSION=$(sed -n 's#.*<key>CFBundleShortVersionString</key><string>\(.*\)</string>.*#\1#p' Scripts/bundle.sh)
[ -n "$VERSION" ] || { echo "version not found in Scripts/bundle.sh" >&2; exit 1; }
TAG="v$VERSION"
ZIP="build/PromptsPerHour-$VERSION.zip"
LOCAL=false
[ "${1:-}" = "--local" ] && LOCAL=true

if ! $LOCAL; then
  # Release notes: the section for this version in CHANGELOG.md
  NOTES=$(awk -v v="## $VERSION" '$0==v{f=1;next} /^## /{f=0} f' CHANGELOG.md)
  [ -n "${NOTES//[[:space:]]/}" ] || { echo "CHANGELOG.md has no section for $VERSION" >&2; exit 1; }
  [ "$(git branch --show-current)" = main ] || { echo "release from main" >&2; exit 1; }
  [ -z "$(git status --porcelain)" ] || { echo "working tree is not clean" >&2; exit 1; }
  git fetch -q origin
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "main differs from origin/main" >&2; exit 1; }
  ! git ls-remote --exit-code --tags origin "$TAG" >/dev/null || { echo "$TAG already exists" >&2; exit 1; }
fi

./Scripts/bundle.sh
rm -f "$ZIP"
ditto -c -k --keepParent build/PromptsPerHour.app "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
echo "$ZIP  $SHA"

# Writes the cask; $1 = output file, $2 = url expression
write_cask() {
  mkdir -p "$(dirname "$1")"
  cat > "$1" <<CASK
cask "promptsperhour" do
  version "$VERSION"
  sha256 "$SHA"

  url "$2"
  name "PromptsPerHour"
  desc "Menu bar gauge of how actively you drive Claude Code"
  homepage "https://github.com/$REPO"

  depends_on macos: :sonoma

  app "PromptsPerHour.app"

  # Not notarized: drops the quarantine flag in the staged copy before it moves, so the first launch is not blocked
  preflight_steps do
    run "/usr/bin/xattr", args: ["-cr", "."], chdir: "PromptsPerHour.app"
  end

  uninstall quit: "kr.co.dspia.pph"

  zap trash: [
    "~/Library/Application Support/PPH",
    "~/Library/Preferences/kr.co.dspia.pph.plist",
    "~/.claude/settings.json.pph-backup",
  ]
end
CASK
}

if $LOCAL; then
  write_cask "build/tap/Casks/promptsperhour.rb" "file://$PWD/$ZIP"
  echo "local cask: build/tap/Casks/promptsperhour.rb"
  exit 0
fi

git tag -a "$TAG" -m "$TAG"
git push -q origin "$TAG"
gh release create "$TAG" "$ZIP" -R "$REPO" --title "PromptsPerHour $VERSION" --notes "$NOTES"

# Cask update through a pull request on the tap
TAPDIR="build/homebrew-tap"
rm -rf "$TAPDIR"
git clone -q "git@github.com:$TAP.git" "$TAPDIR"
(
  cd "$TAPDIR"
  git checkout -q -b "promptsperhour-$VERSION"
  write_cask "Casks/promptsperhour.rb" "https://github.com/$REPO/releases/download/v#{version}/PromptsPerHour-#{version}.zip"
  git add Casks/promptsperhour.rb
  git commit -qm "chore: promptsperhour $VERSION"
  git push -q -u origin "promptsperhour-$VERSION"
  gh pr create -R "$TAP" --base main --head "promptsperhour-$VERSION" --title "chore: promptsperhour $VERSION" --body ""
  gh pr merge "promptsperhour-$VERSION" -R "$TAP" --rebase --delete-branch
)
echo "released $TAG"
