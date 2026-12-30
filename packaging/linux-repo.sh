#!/bin/sh
# Builds signed apt and dnf/yum repositories from .deb and .rpm files.
# Needs apt-utils, createrepo-c, rpm and gnupg, with a secret key in the keyring.
# Usage: sh packaging/linux-repo.sh <packages dir> <site dir> <site url>
set -eu
pkgs=$(cd "${1:?packages dir}" && pwd)
mkdir -p "${2:?site dir}"
site=$(cd "$2" && pwd)
url=${3:?site url}
key=$(gpg --batch --list-secret-keys --with-colons | awk -F: '$1 == "fpr" { print $10; exit }')
[ -n "$key" ] || { echo "no GPG secret key" >&2; exit 1; }
gpg --batch --yes --armor --export "$key" > "$site/next-terminal.asc"

# apt
mkdir -p "$site/apt/pool/main"
cp "$pkgs"/*.deb "$site/apt/pool/main/"
cd "$site/apt"
for arch in amd64 arm64; do
  set -- pool/main/*_"$arch".deb
  [ -f "$1" ] || continue
  bin=dists/stable/main/binary-$arch
  mkdir -p "$bin"
  apt-ftparchive --arch "$arch" packages pool > "$bin/Packages"
  gzip -9nk "$bin/Packages"
done
apt-ftparchive -o APT::FTPArchive::Release::Origin=next-terminal \
  -o APT::FTPArchive::Release::Label=next-terminal \
  -o APT::FTPArchive::Release::Suite=stable \
  -o APT::FTPArchive::Release::Codename=stable \
  release dists/stable > "$site/Release.tmp"
mv "$site/Release.tmp" dists/stable/Release
gpg --batch --yes -u "$key" --clearsign -o dists/stable/InRelease dists/stable/Release
gpg --batch --yes -u "$key" -abs -o dists/stable/Release.gpg dists/stable/Release

# dnf and yum
mkdir -p "$site/rpm"
cp "$pkgs"/*.rpm "$site/rpm/"
rpmsign --define "_gpg_name $key" --define "__gpg $(command -v gpg)" --addsign "$site"/rpm/*.rpm
createrepo_c --quiet "$site/rpm"
gpg --batch --yes -u "$key" --detach-sign --armor "$site/rpm/repodata/repomd.xml"
cat > "$site/rpm/next-terminal.repo" <<EOF
[next-terminal]
name=Next Terminal
baseurl=$url/rpm
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$url/next-terminal.asc
EOF
