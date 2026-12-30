# Tạo trang riêng cho từng game, danh mục, thẻ để Google thấy, cùng sitemap.xml và robots.txt.
# GitHub Actions chạy file này sau build.py. Tiêu đề, mô tả và ngôn ngữ (DL) lấy từ static/index.html.
param([string]$Out = 'dist', [string]$SiteUrl = $env:SITE_URL)
$ErrorActionPreference = 'Stop'
$static = Join-Path $PSScriptRoot 'static'
$utf8 = New-Object Text.UTF8Encoding $false
if (-not [IO.Path]::IsPathRooted($Out)) { $Out = Join-Path $PSScriptRoot $Out }
$site = "$SiteUrl".Trim().TrimEnd('/')
if ($site -and $site -notmatch '^https?://[^\s"<>]+$') { throw "SITE_URL không hợp lệ: $site" }
$src = [IO.File]::ReadAllText((Join-Path $static 'index.html'), $utf8) -replace "`r`n", "`n"

function Get-Match($text, $pattern, $what) {
  $m = [regex]::Match($text, $pattern)
  if (-not $m.Success) { throw "Không đọc được $what trong static/index.html" }
  $m.Groups[1].Value
}
function Get-Strings($text) { @([regex]::Matches($text, "'((?:[^'\\]|\\.)*)'") | ForEach-Object { $_.Groups[1].Value -replace '\\(.)', '$1' }) }
function Get-Table($name) {
  $o = [ordered]@{}
  foreach ($m in [regex]::Matches((Get-Match $src "\nconst $name=\{([\s\S]*?)\};" $name), "(\w+):'([^']*)'")) { $o[$m.Groups[1].Value] = $m.Groups[2].Value }
  $o
}
function Get-Row($name, $lang) { Get-Match $src "\nconst $name=\{[\s\S]*?(?<=[\n{,])${lang}:\[([^\n]*?)\](?=[,}]*(?:\n|\w+:\[|;))" "$name.$lang" }
function Get-Html($s) { [Net.WebUtility]::HtmlEncode($s) }

$dl = Get-Match $src "\nconst DL='(\w+)'" 'DL'
$x = Get-Strings (Get-Row 'X' $dl); if ($x.Count -ne 8) { throw "X.$dl phải có 8 mục" }
$m = Get-Strings (Get-Row 'M' $dl)
$s = Get-Strings (Get-Row 'S' $dl)
$lrow = Get-Match $src "\n${dl}:\[('[^\n]*?',\[[^\n\]]*\])" "L.$dl"
$l = Get-Strings $lrow
$catKeys = @((Get-Table 'C').Keys)
$short = Get-Strings (Get-Match $lrow ',\[([^\]]*)\]' "tên danh mục $dl")
$vc = Get-Table 'VC'; $dc = Get-Table 'DC'
$logo = Get-Match $src "\nconst LOGO='([^']+)'" 'LOGO'
$tagNames = @{}
foreach ($g in [regex]::Matches((Get-Match $src "\nconst G=\{([^\n]*)\};" 'G'), "'?(\w+)'?:\['([^']*)','([^']*)','\w+'")) { $tagNames[$g.Groups[1].Value] = $g.Groups[$(if ($dl -eq 'vi') { 3 } else { 2 })].Value }

function Format-Text($t, $n, $c) { $t.Replace('{n}', $n).Replace('{c}', "$c").Replace(' de Para ', ' para ') }
function Get-CatShort($c) { $short[[array]::IndexOf($catKeys, $c)] }
function Get-CatTitle($c) { if ($dl -eq 'vi') { $vc[$c] } else { Format-Text $x[3] (Get-CatShort $c) } }

# Danh sách game: mỗi game một dòng
$games = New-Object Collections.Generic.List[object]
$no = 0
foreach ($line in [IO.File]::ReadAllLines((Join-Path $static 'games.js'), $utf8)) {
  $no++
  $t = $line.Trim().TrimEnd(',')
  if (-not $t.StartsWith('{')) { continue }
  try { $g = $t | ConvertFrom-Json }
  catch {
    try { $g = ($t -replace '([{,])\s*(\w+):(?=\s*["\[\d]|\s*true|\s*false)', '$1"$2":') | ConvertFrom-Json }
    catch { throw "games.js dòng ${no}: không đọc được. Mỗi game phải nằm trên một dòng, chữ đặt trong dấu ngoặc kép." }
  }
  # Trùng với slug() trong index.html
  $slug = if ("$($g.url)" -match '/embed/(.+)$') { $Matches[1] } else { "$($games.Count)" }
  if ($slug -notmatch '^[\w-]+$') { throw "games.js dòng ${no}: tên trong link nhúng '$slug' có ký tự lạ" }
  if ($catKeys -notcontains $g.c) { throw "games.js dòng ${no}: danh mục '$($g.c)' không có" }
  $g | Add-Member slug $slug
  $games.Add($g)
}
if (-not $games.Count) { Write-Output 'Chưa có game, không tạo trang riêng.'; exit 0 }

# Link trong phần HTML cố định đổi sang trang riêng
$at = $src.IndexOf('<body>'); $end = $src.IndexOf('<script', $at)
$body = $src.Substring($at, $end - $at) -replace 'href="#/c/(\w+)"', 'href="categories/$1.html"' -replace 'href="#/"', 'href="index.html"' -replace 'href="#/tags"', 'href="tags.html"'
if ($body.Contains('href="#/')) { throw 'Còn link dạng #/ chưa đổi được trong phần HTML cố định' }
$template = $src.Substring(0, $at) + $body + $src.Substring($end)
$script:urls = New-Object Collections.Generic.List[string]

function Set-Once($t, $pattern, $value) {
  $r = [regex]$pattern
  if ($r.Matches($t).Count -ne 1) { throw "Không tìm thấy đúng một chỗ: $pattern" }
  $r.Replace($t, [Text.RegularExpressions.MatchEvaluator] { param($q) $value }.GetNewClosure())
}
# Đánh dấu một lần các chỗ thay đổi theo từng trang
$htmlLang = @{ tw = 'zh-Hant'; cn = 'zh-Hans'; pt = 'pt-BR' }[$dl]; if (-not $htmlLang) { $htmlLang = $dl }
$template = Set-Once $template '<html lang="[^"]*">' "<html lang=`"$htmlLang`">"
$template = Set-Once $template '<meta charset="utf-8">' '<meta charset="utf-8">@@BASE@@'
$template = Set-Once $template '<title>[^<]*</title>' '<title>@@TITLE@@</title>@@CANON@@'
$template = Set-Once $template '(?<=id="md" content=")[^"]*' '@@DESC@@'
$template = Set-Once $template '(?<=id="ogt" content=")[^"]*' '@@TITLE@@'
$template = Set-Once $template '(?<=id="ogd" content=")[^"]*' '@@DESC@@'
$template = Set-Once $template '(?<=id="ogi" content=")[^"]*' '@@IMG@@'
$template = Set-Once $template '<main id="app"></main>' '<main id="app">@@MAIN@@</main>'
$template = Set-Once $template '<script src="games.js"></script>' "<script>window.R='@@ROUTE@@'</script>`n<script src=`"games.js`"></script>"
$parts = [regex]::Split($template, '@@(BASE|TITLE|CANON|DESC|IMG|MAIN|ROUTE)@@')

function Write-Page($path, $route, $title, $desc, $img, $main, $index = $true) {
  $url = if ($path -eq 'index.html') { "$site/" } else { "$site/$path" }
  $v = @{
    BASE = if ($path.Contains('/')) { "`n<base href=`"../`">" } else { '' }
    TITLE = Get-Html $title
    CANON = if ($site) { "`n<link rel=`"canonical`" href=`"$url`">`n<meta property=`"og:url`" content=`"$url`">" } else { '' }
    DESC = Get-Html $desc
    IMG = Get-Html $(if ($img) { $img } else { $logo })
    MAIN = $main
    ROUTE = $route
  }
  $sb = New-Object Text.StringBuilder
  for ($i = 0; $i -lt $parts.Count; $i++) { [void]$sb.Append($(if ($i % 2) { $v[$parts[$i]] } else { $parts[$i] })) }
  $file = Join-Path $Out $path
  [void][IO.Directory]::CreateDirectory((Split-Path $file))
  [IO.File]::WriteAllText($file, $sb.ToString(), $utf8)
  if ($index) { $script:urls.Add($url) }
}
function Get-GameLinks($list) { '<ul>' + (($list | ForEach-Object { "<li><a href=`"games/$($_.slug).html`">$(Get-Html $_.t)</a></li>" }) -join '') + '</ul>' }
function Write-List($path, $route, $h, $title, $desc, $list, $index = $true) {
  Write-Page $path $route "$title - $($x[2])" $desc '' "<h1>$(Get-Html $h)</h1><p>$(Get-Html $desc)</p>$(Get-GameLinks $list)" $index
}

$cats = @($catKeys | Where-Object { $c = $_; @($games | Where-Object { $_.c -eq $c }).Count })
$catLinks = '<ul>' + (($cats | ForEach-Object { "<li><a href=`"categories/$_.html`">$(Get-Html (Get-CatTitle $_))</a></li>" }) -join '') + '</ul>'
Write-Page 'index.html' '' $x[0] $x[1] '' "<h1>$(Get-Html $x[0])</h1><p>$(Get-Html $x[1])</p>$catLinks$(Get-GameLinks @($games | Where-Object { $_.hot }))"

foreach ($c in $cats) {
  $n = Get-CatTitle $c
  $desc = if ($dl -eq 'vi') { "$n miễn phí trên Y8. $($dc[$c])" } else { Format-Text $x[4] (Get-CatShort $c) }
  Write-List "categories/$c.html" "c/$c" $n $n $desc @($games | Where-Object { $_.c -eq $c })
}
foreach ($g in $games) {
  $cn = if ($dl -eq 'vi') { $vc[$g.c] -replace '^G', 'g' } else { Get-CatShort $g.c }
  $desc = Format-Text $x[5] $g.t $cn
  $text = if ($g.d) { $g.d } else { $desc }
  $rel = @($games | Where-Object { $_.c -eq $g.c -and $_.slug -ne $g.slug } | Select-Object -First 14)
  $pic = if ($g.img) { "<img src=`"$(Get-Html $g.img)`" alt=`"$(Get-Html $g.t)`" width=`"380`" height=`"285`">" } else { '' }
  Write-Page "games/$($g.slug).html" "g/$($g.slug)" "$($g.t) - $($x[2])" $desc $g.img "<h1>$(Get-Html $g.t)</h1>$pic<p>$(Get-Html $text)</p><p><a href=`"categories/$($g.c).html`">$(Get-Html (Get-CatTitle $g.c))</a></p>$(Get-GameLinks $rel)"
}
$used = @($games | ForEach-Object { $_.g } | Where-Object { $_ -and $tagNames.ContainsKey($_) } | Sort-Object -Unique)
foreach ($k in $used) {
  $list = @($games | Where-Object { $_.g -contains $k })
  $n = Format-Text $x[3] $tagNames[$k]
  # Thẻ dưới 3 game quá mỏng nên không đưa vào sitemap
  Write-List "tags/$k.html" "t/$k" $n $n (Format-Text $x[4] $tagNames[$k]) $list ($list.Count -ge 3)
}
$tagLinks = '<ul>' + (($used | ForEach-Object { "<li><a href=`"tags/$_.html`">$(Get-Html $tagNames[$_])</a></li>" }) -join '') + '</ul>'
Write-Page 'tags.html' 'tags' "$($x[6]) - $($x[2])" $x[7] '' "<h1>$(Get-Html $x[6])</h1><p>$(Get-Html $x[7])</p>$tagLinks"
$lists = @(@('new', 'n', $true, $m[6]), @('hot', 'hot', $true, $m[7]), @('orig', 'o', $true, 'Y8 Original Games'), @('local', 'm', 'local', $m[1]), @('online', 'm', 'online', $m[2]), @('score', 'hs', $true, $s[0]))
foreach ($i in $lists) {
  $list = @($games | Where-Object { $_.($i[1]) -eq $i[2] })
  if ($list.Count) { Write-List "lists/$($i[0]).html" "l/$($i[0])" $i[3] $i[3] "$($i[3]) - Y8. $($l[15])" $list }
}

if ($site) {
  $xml = "<?xml version=`"1.0`" encoding=`"UTF-8`"?>`n<urlset xmlns=`"http://www.sitemaps.org/schemas/sitemap/0.9`">`n" + (($script:urls | ForEach-Object { "<url><loc>$(Get-Html $_)</loc></url>" }) -join "`n") + "`n</urlset>`n"
  [IO.File]::WriteAllText((Join-Path $Out 'sitemap.xml'), $xml, $utf8)
  [IO.File]::WriteAllText((Join-Path $Out 'robots.txt'), "User-agent: *`nAllow: /`n`nSitemap: $site/sitemap.xml`n", $utf8)
  # Trang lỗi có thể hiện ở games/..., nên link và ảnh phải tính từ gốc
  $e404 = Join-Path $Out '404.html'
  if (Test-Path $e404) { [IO.File]::WriteAllText($e404, [IO.File]::ReadAllText($e404, $utf8).Replace('<meta charset="utf-8">', "<meta charset=`"utf-8`">`n<base href=`"$site/`">"), $utf8) }
} else { Write-Output 'Chưa có SITE_URL nên không tạo sitemap.xml, robots.txt và link chuẩn.' }
Write-Output "Đã tạo trang riêng: $($games.Count) game, $($cats.Count) danh mục, $($used.Count) thẻ. Sitemap có $($script:urls.Count) link."
