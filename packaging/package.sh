#!/bin/sh
# Packages the binaries from packaging/build.sh.
# Usage: sh packaging/package.sh <version> [output dir]
set -eu
version=${1:?usage: package.sh <version> [output dir]}
root=$(cd "$(dirname "$0")/.." && pwd)
here=$root/packaging
out=${2:-$root/dist}
mkdir -p "$out"
out=$(cd "$out" && pwd)
name=next-terminal
summary="Clickable terminal with a file browser, editor and document previews"
maintainer="Manish Bansal <manishbansal.dev@gmail.com>"
homepage=https://github.com/codekarta/next

work=$(mktemp -d)
trap 'chmod -R u+w "$work" 2>/dev/null; rm -rf "$work"' EXIT
umask 022

# The installed tree keeps the checkout layout the programs expect.
stage() {
  d=$1
  mkdir -p "$d/.blood/bin" "$d/config" "$d/shell" "$d/files" "$d/icons" "$d/view/vendor/pdfium" "$d/licenses/blood"
  echo "$version" > "$d/VERSION"
  cp "$root/config/next.toml" "$d/config/"
  cp "$root/start" "$root/LICENSE" "$root/NOTICE" "$d/"
  cp "$root/shell/navigation.zsh" "$root/shell/assistant.zsh" "$root/shell/suggest.zsh" "$root/shell/startup.zsh" "$root/shell/background.zsh" "$root/shell/update.zsh" "$root/shell/.zshrc" "$d/shell/"
  cp "$here/next" "$here/link-next" "$d/"
  cp "$here/update.sh" "$d/update"
  chmod 755 "$d/start" "$d/next" "$d/link-next" "$d/update"
  cp -R "$root/fonts" "$d/fonts"
  cp "$root/icons/git.png" "$d/icons/"
  cp "$root/files/ssh_shell.sh" "$d/files/"
  cp "$root/.blood/names" "$d/.blood/"
  for f in "$root"/.blood/bin/*; do
    case ${f##*/} in patch-*) ;; *) cp "$f" "$d/.blood/bin/" ;; esac
  done
  rm -f "$d/.blood/bin/next-llama"
  cp -R "$root/view/vendor/office2pdf" "$d/view/vendor/"
  if [ -d "$root/view/vendor/blood-browser" ]; then cp -R "$root/view/vendor/blood-browser" "$d/view/vendor/"; fi
  cp -R "$root/view/vendor/pdfium/lib" "$root/view/vendor/pdfium/LICENSE" "$d/view/vendor/pdfium/"
  if [ -d "$root/view/vendor/pdfium/licenses" ]; then cp -R "$root/view/vendor/pdfium/licenses" "$d/view/vendor/pdfium/"; fi
  cp "$root/.blood/LICENSE-llama" "$d/licenses/llama.cpp.txt"
  cp -R "$root/.blood/llama-licenses" "$d/licenses/llama-third-party"
  cp "$root/patch/LICENSE-blood" "$d/licenses/blood/LICENSE"
  for f in THIRD-PARTY-NOTICES.md UNICODE-LICENSE.txt; do
    if [ -f "$root/.blood/source/$f" ]; then cp "$root/.blood/source/$f" "$d/licenses/blood/"; fi
  done
  if [ -d "$root/.blood/wgpu" ]; then
    mkdir -p "$d/licenses/wgpu-native"
    cp "$root"/.blood/wgpu/LICENSE.* "$d/licenses/wgpu-native/"
  fi
  chmod -R u+rwX,go+rX,go-w "$d"
}

package_mac() {
  mkdir "$work/dmg"
  app=$work/dmg/Next.app
  c=$app/Contents
  mkdir -p "$c/MacOS" "$c/Resources"
  stage "$c/Resources/next"
  cc -O2 -mmacosx-version-min=15.0 -o "$c/MacOS/Next" "$here/launcher.c"
  cp "$here/next.icns" "$c/Resources/AppIcon.icns"
  cat > "$c/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>Next</string>
  <key>CFBundleIdentifier</key><string>io.github.codekarta.next</string>
  <key>CFBundleName</key><string>Next</string>
  <key>CFBundleDisplayName</key><string>Next</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
  <key>NSHumanReadableCopyright</key><string>Copyright 2026 Manish Bansal</string>
</dict>
</plist>
EOF
  plutil -lint -s "$c/Info.plist"
  xattr -cr "$app"
  for f in "$c/Resources/next/.blood/names" "$c/Resources/next/.blood/bin/"* \
      "$c/Resources/next/view/vendor/pdfium/lib/"* "$c/Resources/next/view/vendor/office2pdf/office2pdf" \
      "$c/Resources/next/view/vendor/blood-browser/blood-browser"; do
    [ -e "$f" ] || continue
    codesign --force --sign - "$f" 2>/dev/null
  done
  codesign --force --sign - "$app"
  codesign --verify --deep --strict "$app"
  ln -s /Applications "$work/dmg/Applications"
  dmg=$out/$name-$version-macos-arm64.dmg
  rm -f "$dmg"
  # hdiutil intermittently reports "Resource busy" on CI runners.
  i=0
  until hdiutil create -quiet -volname Next -srcfolder "$work/dmg" -ov -format UDZO "$dmg"; do
    i=$((i + 1))
    [ "$i" -lt 5 ] || return 1
    sleep 5
  done
}

package_linux() {
  arch=$(uname -m)
  case $arch in x86_64) debarch=amd64 ;; aarch64) debarch=arm64 ;; *) echo "unsupported $arch" >&2; return 1 ;; esac
  tarball=$name-$version-linux-$arch
  stage "$work/$tarball"
  tar -C "$work" --owner=0 --group=0 -czf "$out/$tarball.tar.gz" "$tarball"

  tree=$work/tree
  mkdir -p "$tree/opt" "$tree/usr/bin" "$tree/usr/share/applications" "$tree/usr/share/icons/hicolor/256x256/apps"
  mv "$work/$tarball" "$tree/opt/$name"
  ln -s "../../opt/$name/next" "$tree/usr/bin/next"
  cp "$here/next.png" "$tree/usr/share/icons/hicolor/256x256/apps/$name.png"
  cat > "$tree/usr/share/applications/$name.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Next
GenericName=Terminal
Comment=$summary
Exec=/usr/bin/next --window
Icon=$name
Terminal=false
Categories=System;TerminalEmulator;
StartupWMClass=next
EOF

  # Debian package
  deb=$work/deb
  cp -a "$tree" "$deb"
  mkdir -p "$deb/DEBIAN" "$work/shlib/debian"
  : > "$work/shlib/debian/control"
  set --
  for f in "$deb/opt/$name/.blood/names" "$deb/opt/$name/.blood/bin/"* "$deb/opt/$name/view/vendor/pdfium/lib/"*; do
    set -- "$@" "-e$f"
  done
  deps=$(cd "$work/shlib" && dpkg-shlibdeps -O --ignore-missing-info -l"$deb/opt/$name/.blood/bin" "$@" 2>"$work/shlib.log" | sed -n 's/^shlibs:Depends=//p')
  [ -n "$deps" ] || { cat "$work/shlib.log" >&2; return 1; }
  cat > "$deb/DEBIAN/control" <<EOF
Package: $name
Version: $version
Architecture: $debarch
Maintainer: $maintainer
Installed-Size: $(du -sk "$deb/opt" | cut -f1)
Depends: $deps, curl, zsh, libvulkan1, mesa-vulkan-drivers | vulkan-icd, fontconfig, fonts-dejavu-core
Recommends: openssh-client, xdg-utils
Section: x11
Priority: optional
Homepage: $homepage
Description: $summary
 Next is a terminal where paths are clickable. It includes a file browser,
 a Vim-style editor and previews for documents, images and spreadsheets.
EOF
  dpkg-deb --root-owner-group -Zxz --build "$deb" "$out/${name}_${version}_$debarch.deb"

  # RPM package. rpmbuild derives the shared library requirements itself.
  top=$work/rpm
  mkdir -p "$top"
  cat > "$top/$name.spec" <<EOF
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none
%global __provides_exclude_from ^/opt/$name/.*
%global __requires_exclude ^libwgpu_native.*
Name: $name
Version: $version
Release: 1
Summary: $summary
License: Apache-2.0
URL: $homepage
Packager: $maintainer
Requires: curl, zsh, vulkan-loader, mesa-vulkan-drivers, fontconfig, dejavu-sans-fonts
%description
Next is a terminal where paths are clickable. It includes a file browser,
a Vim-style editor and previews for documents, images and spreadsheets.
%install
cp -a "$tree/." "%{buildroot}/"
%files
/opt/$name
/usr/bin/next
/usr/share/applications/$name.desktop
/usr/share/icons/hicolor/256x256/apps/$name.png
EOF
  rpmbuild -bb --quiet --define "_topdir $top" --define "_buildhost localhost" --define "_binary_payload w6.xzdio" "$top/$name.spec"
  cp "$top/RPMS/$arch/$name-$version-1.$arch.rpm" "$out/"

  # Windows installer that runs this build inside WSL.
  if [ "$arch" = x86_64 ]; then
    makensis -V2 -DVERSION="$version" -DDEB="$out/${name}_${version}_$debarch.deb" \
      -DOUTFILE="$out/$name-$version-windows-x64-setup.exe" "$here/windows/next.nsi"
  fi
}

case $(uname -s) in
  Darwin) package_mac ;;
  Linux) package_linux ;;
  *) echo "unsupported platform" >&2; exit 1 ;;
esac
ls -l "$out"
