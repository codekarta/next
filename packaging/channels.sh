#!/bin/sh
# Writes the Homebrew cask and the Chocolatey package for a release.
# Usage: sh packaging/channels.sh <version> <dist dir> <cask output file>
set -eu
version=${1:?version}
dist=$(cd "${2:?dist dir}" && pwd)
cask=${3:?cask output}
here=$(cd "$(dirname "$0")" && pwd)
repo=https://github.com/codekarta/next
sha() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

dmg=next-terminal-$version-macos-arm64.dmg
exe=next-terminal-$version-windows-x64-setup.exe
dmg_sha=$(sha "$dist/$dmg")
exe_sha=$(sha "$dist/$exe")

cat > "$cask" <<EOF
cask "next-terminal" do
  version "$version"
  sha256 "$dmg_sha"

  url "$repo/releases/download/v#{version}/next-terminal-#{version}-macos-arm64.dmg"
  name "Next"
  desc "Clickable terminal with a file browser, editor and document previews"
  homepage "$repo"

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Next.app"
  binary "#{appdir}/Next.app/Contents/Resources/next/next"

  zap trash: [
    "~/.cache/next-shell",
    "~/.cache/next-terminal",
    "~/.config/next-terminal",
  ]
end
EOF

# A .nupkg is an Open Packaging zip, so it can be built without Windows.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
id=next-terminal
mkdir -p "$work/tools" "$work/_rels" "$work/package/services/metadata/core-properties"
sed "s/@VERSION@/$version/g" "$here/choco/next-terminal.nuspec" > "$work/$id.nuspec"
sed "s|@URL@|$repo/releases/download/v$version/$exe|; s/@SHA256@/$exe_sha/" "$here/choco/chocolateyinstall.ps1" > "$work/tools/chocolateyinstall.ps1"
cp "$here/choco/chocolateyuninstall.ps1" "$work/tools/"
cat > "$work/[Content_Types].xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml" /><Default Extension="psmdcp" ContentType="application/vnd.openxmlformats-package.core-properties+xml" /><Default Extension="ps1" ContentType="application/octet" /></Types>
EOF
cat > "$work/_rels/.rels" <<EOF
<?xml version="1.0" encoding="utf-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Type="http://schemas.microsoft.com/packaging/2010/07/manifest" Target="/$id.nuspec" Id="R1" /><Relationship Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="/package/services/metadata/core-properties/core.psmdcp" Id="R2" /></Relationships>
EOF
cat > "$work/package/services/metadata/core-properties/core.psmdcp" <<EOF
<?xml version="1.0" encoding="utf-8"?><coreProperties xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"><dc:creator>Manish Bansal</dc:creator><dc:description>Next terminal</dc:description><dc:identifier>$id</dc:identifier><version>$version</version><keywords></keywords><lastModifiedBy>next-terminal release</lastModifiedBy></coreProperties>
EOF
nupkg=$dist/$id.$version.nupkg
rm -f "$nupkg"
(cd "$work" && zip -qrXD "$nupkg" .)
