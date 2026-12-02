<#
.SYNOPSIS
    Recaptures Puchne's screenshots and store images from the current code.

.DESCRIPTION
    Loads the extension in agent-browser's own Chrome (never your profile),
    captures the settings page, the in-page overlay and the side panel, and
    writes:

      docs/screenshots/            popup.png and settings-*.png
      website/assets/img/screenshots/   the same files, for the site
      store/screenshots/           the five 1280x800 store screenshots
      store/promo/                 the 440x280 tile and 1400x560 marquee

    It also rewrites the width/height attributes in website/*.html to match
    the new files, so the pages don't jump while the images load.

    The extension is copied to a temp folder first and its manifest edited so
    the default tools' sites are granted at install: optional permissions need
    a click in Chrome's own dialog, which automation can't give. Nothing in
    the repo's extension files is touched.

    Not captured here: docs/screenshots/grid-view.png and context-menu.png.
    The grid needs signed-in AI accounts and the right-click menu is Chrome's
    own UI, so both are taken by hand. The store's grid slide and the marquee
    are drawn from whatever grid-view.png currently holds.

    Needs Node.js and agent-browser (npm install -g agent-browser, then
    agent-browser install).

.PARAMETER Port
    Port for the local page server. Defaults to 8765.

.EXAMPLE
    pwsh tools/screenshots.ps1
#>
[CmdletBinding()]
param(
    [int] $Port = 8765
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root    = Split-Path -Parent $PSScriptRoot
$src     = Join-Path $root 'store/src'
$work    = Join-Path ([IO.Path]::GetTempPath()) 'puchne-screenshots'
$ext     = Join-Path $work 'ext'
$site    = Join-Path $work 'site'
$raw     = Join-Path $work 'raw'
$session = 'puchne-screenshots'
$base    = "http://127.0.0.1:$Port"
$prompt  = "Explain quantum computing like I'm 12 — one analogy, no jargon."

foreach ($tool in 'node', 'agent-browser') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is not on PATH." }
}

# agent-browser in a fixed session; output is returned so callers can read eval results.
function Invoke-Browser {
    $out = & agent-browser --session $session @args 2>&1
    ($out | Where-Object { $_ -notmatch 'is behind the current stable release' }) -join "`n"
}

# eval prints a JSON string; strip the quotes.
function Invoke-Eval([string] $Js) {
    (Invoke-Browser eval $Js).Trim().Trim('"')
}

function Hide-Scrollbars {
    Invoke-Browser eval "(()=>{const s=document.createElement('style');s.textContent='html{scrollbar-width:none}::-webkit-scrollbar{display:none}';document.head.appendChild(s);return 1})()" | Out-Null
}

function Save-Shot([string] $Path, [string] $Selector) {
    if ($Selector) { Invoke-Browser screenshot $Selector $Path | Out-Null }
    else { Invoke-Browser screenshot $Path | Out-Null }
    if (-not (Test-Path $Path)) { throw "Screenshot was not written: $Path" }
}

function Get-PngSize([string] $Path) {
    # Width and height are big-endian at bytes 16-23. Widen each byte to [int]
    # before shifting: shifting a [byte] stays a byte and overflows.
    $b = [IO.File]::ReadAllBytes($Path)
    $w = ([int]$b[16] -shl 24) -bor ([int]$b[17] -shl 16) -bor ([int]$b[18] -shl 8) -bor [int]$b[19]
    $h = ([int]$b[20] -shl 24) -bor ([int]$b[21] -shl 16) -bor ([int]$b[22] -shl 8) -bor [int]$b[23]
    [pscustomobject]@{ Width = $w; Height = $h }
}

# ── 1. Stage the extension and the pages ───────────────────────
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $ext, (Join-Path $site 'img'), $raw | Out-Null
foreach ($item in 'manifest.json', 'icons', 'pages', 'rules', 'scripts', 'styles') {
    Copy-Item (Join-Path $root $item) $ext -Recurse
}
Copy-Item (Join-Path $src '*.html') $site

# Grant the sites of the tools that are on by default, read from the settings
# defaults and the service registry in background.js, plus the local server.
$grantJs = @'
const fs = require("fs"), path = require("path");
const ext = process.argv[1];
const bg = fs.readFileSync(path.join(ext, "scripts/background.js"), "utf8");
const on = JSON.parse(bg.match(/enabledServices:\s*(\[[^\]]*\])/)[1]);
const origins = [];
for (const m of bg.matchAll(/id:\s*"([^"]+)"[\s\S]*?origins:\s*\[([^\]]*)\]/g)) {
  if (on.includes(m[1])) origins.push(...JSON.parse(`[${m[2]}]`));
}
const file = path.join(ext, "manifest.json");
const manifest = JSON.parse(fs.readFileSync(file, "utf8"));
manifest.host_permissions = [...origins, "http://127.0.0.1/*"];
manifest.optional_host_permissions = manifest.optional_host_permissions.filter((o) => !origins.includes(o));
fs.writeFileSync(file, JSON.stringify(manifest, null, 2));
console.log(on.join(", "));
'@
$defaults = node -e $grantJs $ext
Write-Host "Default tools granted: $defaults"

$server = Start-Process node -ArgumentList "`"$(Join-Path $src 'serve.js')`"", "`"$site`"", $Port -PassThru -WindowStyle Hidden
try {
    Start-Sleep -Milliseconds 600

    # ── 2. Launch with the extension ───────────────────────────
    Invoke-Browser close | Out-Null
    Invoke-Browser --color-scheme dark --extension $ext open chrome://extensions | Out-Null
    $id = Invoke-Eval "new Promise(r=>chrome.management.getAll(a=>r(a.find(x=>x.name.startsWith('Puchne')).id)))"
    if ($id -notmatch '^[a-p]{32}$') { throw "Could not find the extension id (got '$id')." }
    $extUrl = "chrome-extension://$id"

    # A fresh install opens pages/welcome.html in front of our tab, and a tab
    # in the background doesn't paint. Close it from an extension page (which
    # has chrome.tabs) and bring our own tab back to the front.
    Invoke-Browser open "$extUrl/pages/options.html" | Out-Null
    Invoke-Browser wait 500 | Out-Null
    Invoke-Eval "(async()=>{const w=await chrome.tabs.query({url:chrome.runtime.getURL('pages/welcome.html')});await Promise.all(w.map(t=>chrome.tabs.remove(t.id)));const me=await chrome.tabs.getCurrent();await chrome.tabs.update(me.id,{active:true});return w.length})()" | Out-Null

    # ── 3. Settings: 1080 CSS px at 4/3, so the files are 1440 wide ─
    Invoke-Browser set viewport 1080 800 1.3333 | Out-Null
    $sections = [ordered]@{ tools = 'settings-ai-tools'; appearance = 'settings-appearance'; behavior = 'settings-behavior'; ask = 'settings-ask-puchne' }
    foreach ($section in $sections.Keys) {
        Invoke-Browser open "$extUrl/pages/options.html#$section" | Out-Null
        Invoke-Browser wait 900 | Out-Null
        Hide-Scrollbars
        Invoke-Browser screenshot --full (Join-Path $raw "$($sections[$section]).png") | Out-Null
    }
    # Just the tool rows, sharper, for the site-access slide
    Invoke-Browser set viewport 1080 900 1.5 | Out-Null
    Invoke-Browser open "$extUrl/pages/options.html#tools" | Out-Null
    Invoke-Browser wait 900 | Out-Null
    Save-Shot (Join-Path $site 'img/tools-list.png') '#serviceList'

    # ── 4. The overlay over the sample article ─────────────────
    Invoke-Browser set viewport 1440 788 1 | Out-Null
    Invoke-Browser open "$base/article" | Out-Null
    Invoke-Browser wait 600 | Out-Null
    Hide-Scrollbars
    # The overlay is opened by the worker; do the same from an extension page.
    Invoke-Browser tab new "$extUrl/pages/options.html" | Out-Null
    Invoke-Browser wait 600 | Out-Null
    $files = "['scripts/constants.js','scripts/permissions.js','scripts/prompt-panel.js','scripts/content.js']"
    Invoke-Eval "chrome.tabs.query({url:'http://127.0.0.1/*'}).then(async ([t])=>{await chrome.scripting.executeScript({target:{tabId:t.id},files:$files});await chrome.tabs.sendMessage(t.id,{action:'toggleOverlay'},{frameId:0});return 'ok'})" | Out-Null
    Invoke-Browser tab close | Out-Null
    Invoke-Browser wait 800 | Out-Null
    Invoke-Browser keyboard type $prompt | Out-Null
    Invoke-Browser wait 400 | Out-Null
    Save-Shot (Join-Path $raw 'popup.png')

    # ── 5. Side panel beside the article ───────────────────────
    Invoke-Browser set viewport 400 760 2 | Out-Null
    Invoke-Browser open "$extUrl/pages/popup.html?mode=sidebar" | Out-Null
    Invoke-Browser wait 1000 | Out-Null
    Hide-Scrollbars
    Invoke-Browser keyboard type 'Summarise this article in three bullet points.' | Out-Null
    Invoke-Browser wait 300 | Out-Null
    Save-Shot (Join-Path $site 'img/sidebar.png')
    Invoke-Browser set viewport 880 760 2 | Out-Null
    Invoke-Browser open "$base/article" | Out-Null
    Invoke-Browser wait 500 | Out-Null
    Hide-Scrollbars
    Save-Shot (Join-Path $site 'img/article.png')

    # ── 6. Docs and website copies ─────────────────────────────
    $docs = Join-Path $root 'docs/screenshots'
    $siteShots = Join-Path $root 'website/assets/img/screenshots'
    foreach ($name in @('popup') + @($sections.Values)) {
        Copy-Item (Join-Path $raw "$name.png") $docs -Force
        Copy-Item (Join-Path $raw "$name.png") $siteShots -Force
    }

    # Keep the site's width/height attributes in step with the new files.
    foreach ($page in Get-ChildItem (Join-Path $root 'website') -Filter *.html) {
        $html = Get-Content $page.FullName -Raw
        $new = $html
        foreach ($name in @('popup') + @($sections.Values) + @('grid-view', 'context-menu')) {
            $size = Get-PngSize (Join-Path $docs "$name.png")
            $new = [regex]::Replace($new, "($name\.png"" width="")\d+("" height="")\d+", "`${1}$($size.Width)`${2}$($size.Height)")
        }
        if ($new -ne $html) { Set-Content $page.FullName $new -NoNewline; Write-Host "Updated image sizes in $($page.Name)" }
    }

    # ── 7. Store screenshots and promo images ──────────────────
    Copy-Item (Join-Path $raw 'popup.png') (Join-Path $site 'img/overlay.png')
    Copy-Item (Join-Path $docs 'context-menu.png') (Join-Path $site 'img/context-menu.png')
    Copy-Item (Join-Path $docs 'grid-view.png') (Join-Path $site 'img/grid.png')
    Copy-Item (Join-Path $root 'website/assets/img/icons/icon-128.png') (Join-Path $site 'img/leaf.png')

    $enc = { param($t) [uri]::EscapeDataString($t) }
    $slides = [ordered]@{
        '1-grid'        = "img=grid.png&w=1120&top=170&h=$(& $enc 'Every answer, *side by side*')&s=$(& $enc 'One prompt to ChatGPT, Claude, Gemini and more, answered in one tab.')"
        '2-overlay'     = "img=overlay.png&w=1120&iw=1300&ix=90&iy=48&h=$(& $enc 'Ask from *any page*')&s=$(& $enc 'Press Ctrl+Shift+X, pick your AI tools, and send once.')"
        '3-right-click' = "img=context-menu.png&w=1120&top=203&h=$(& $enc 'Select text, then *Ask Puchne*')&s=$(& $enc 'Right-click a selection or a page to send it to every tool you use.')"
        '4-side-panel'  = "img=article.png&side=sidebar.png&w=1034&h=$(& $enc 'Or keep it in the *side panel*')&s=$(& $enc 'Puchne docks beside the page you are reading.')"
        '5-site-access' = "img=tools-list.png&w=845&top=166&h=$(& $enc 'Only the sites *you allow*')&s=$(& $enc 'Puchne installs with access to no sites. Allow each AI tool one at a time.')"
    }
    $storeShots = Join-Path $root 'store/screenshots'
    $storePromo = Join-Path $root 'store/promo'
    New-Item -ItemType Directory -Force $storeShots, $storePromo | Out-Null
    Invoke-Browser set viewport 1280 800 1 | Out-Null
    foreach ($slide in $slides.Keys) {
        Invoke-Browser open "$base/frame?$($slides[$slide])" | Out-Null
        Invoke-Browser wait 700 | Out-Null
        Save-Shot (Join-Path $storeShots "$slide.png")
    }
    foreach ($promo in @(@{ Kind = 'tile'; W = 440; H = 280 }, @{ Kind = 'marquee'; W = 1400; H = 560 })) {
        Invoke-Browser set viewport $promo.W $promo.H 1 | Out-Null
        Invoke-Browser open "$base/promo?kind=$($promo.Kind)" | Out-Null
        Invoke-Browser wait 600 | Out-Null
        Save-Shot (Join-Path $storePromo "promo-$($promo.Kind)-$($promo.W)x$($promo.H).png")
    }
}
finally {
    Invoke-Browser close | Out-Null
    if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
}

Write-Host ''
Write-Host 'Written:'
foreach ($dir in 'docs/screenshots', 'store/screenshots', 'store/promo') {
    foreach ($file in Get-ChildItem (Join-Path $root $dir) -Filter *.png) {
        $size = Get-PngSize $file.FullName
        Write-Host ("  {0,-48} {1}x{2}" -f "$dir/$($file.Name)", $size.Width, $size.Height)
    }
}
Write-Host ''
Write-Host 'Look over the images before committing; grid-view.png and context-menu.png were not retaken.'
