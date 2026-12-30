#!/bin/sh
# Adds the install scripts and a landing page to the GitHub Pages site.
# Usage: sh packaging/site.sh <site dir> <site url>
set -eu
mkdir -p "${1:?site dir}"
site=$1
url=${2:?site url}
url=${url%/}
here=$(cd "$(dirname "$0")" && pwd)
cp "$here/install.sh" "$here/install.ps1" "$here/next.png" "$here/../icons/next-logo.png" "$site/"
cat > "$site/index.html" <<EOF
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Next</title>
<link rel="icon" href="next.png">
<style>
body { font: 16px/1.6 system-ui, sans-serif; max-width: 44rem; margin: 4rem auto; padding: 0 1.5rem; background: #09090b; color: #eee; }
pre { background: #18181c; padding: 1rem; border-radius: 8px; overflow-x: auto; }
a { color: #ff6b7f; }
</style>
<h1><img src="next-logo.png" width="360" style="max-width:100%" alt="Next Terminal"></h1>
<p>A clickable terminal with a file browser, editor and document previews.</p>
<h2>macOS and Linux</h2>
<pre><code>curl -fsSL $url/install.sh | sh</code></pre>
<h2>Windows</h2>
<pre><code>irm $url/install.ps1 | iex</code></pre>
<p><a href="https://github.com/codekarta/next/releases/latest">Downloads</a> · <a href="https://github.com/codekarta/next">GitHub</a></p>
</html>
EOF
