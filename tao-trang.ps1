# Tạo trang riêng cho từng game, danh mục, thẻ để Google thấy, cùng sitemap.xml và robots.txt.
# GitHub Actions chạy file này sau build.py. Tiêu đề, mô tả lấy từ static/index.html.
# Ngôn ngữ mặc định (DL) nằm ở địa chỉ gốc, các ngôn ngữ khác nằm trong thư mục riêng, ví dụ vi/.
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
$langs = @([regex]::Matches((Get-Match $src "\nconst X=\{([\s\S]*?)\};" 'X'), '\n(\w+):\[') | ForEach-Object { $_.Groups[1].Value })
if ($langs -notcontains $dl) { throw "Ngôn ngữ mặc định '$dl' không có trong X" }
$catKeys = @((Get-Table 'C').Keys)
$vc = Get-Table 'VC'
$logo = Get-Match $src "\nconst LOGO='([^']+)'" 'LOGO'
$tagEn = @{}; $tagVi = @{}
foreach ($g in [regex]::Matches((Get-Match $src "\nconst G=\{([^\n]*)\};" 'G'), "'?(\w+)'?:\['([^']*)','([^']*)','\w+'")) { $tagEn[$g.Groups[1].Value] = $g.Groups[2].Value; $tagVi[$g.Groups[1].Value] = $g.Groups[3].Value }
# Mã ngôn ngữ cho <html lang> và cho Google (hreflang)
$htmlCodes = @{ tw = 'zh-Hant'; cn = 'zh-Hans'; pt = 'pt-BR' }
$hrefCodes = @{ tw = 'zh-Hant'; cn = 'zh-Hans'; pt = 'pt-BR'; fil = 'tl' }

function Format-Text($t, $n, $c) { $t.Replace('{n}', $n).Replace('{c}', "$c").Replace(' de Para ', ' para ') }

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

# Phần dùng chung tách ra app.css và app.js để mỗi trang nhẹ. ?v= đổi khi nội dung đổi, tránh trình duyệt dùng bản cũ.
function Get-Hash($t) { $h = [Security.Cryptography.SHA256]::Create(); -join ($h.ComputeHash($utf8.GetBytes($t))[0..5] | ForEach-Object { $_.ToString('x2') }) }
$css = Get-Match $src '<style>\n?([\s\S]*?)</style>' 'phần CSS'
$js = Get-Match $src '<script src="games.js"></script>\s*<script>\n?([\s\S]*?)</script>' 'phần script'
$gamesHash = Get-Hash ([IO.File]::ReadAllText((Join-Path $static 'games.js'), $utf8))
[void][IO.Directory]::CreateDirectory($Out)
[IO.File]::WriteAllText((Join-Path $Out 'app.css'), $css, $utf8)
[IO.File]::WriteAllText((Join-Path $Out 'app.js'), $js, $utf8)

function Set-Once($t, $pattern, $value) {
  $r = [regex]$pattern
  if ($r.Matches($t).Count -ne 1) { throw "Không tìm thấy đúng một chỗ: $pattern" }
  $r.Replace($t, [Text.RegularExpressions.MatchEvaluator] { param($q) $value }.GetNewClosure())
}
# Đánh dấu một lần các chỗ thay đổi theo từng trang
$template = Set-Once $src '<html lang="[^"]*">' '<html lang="@@LANG@@">'
$template = Set-Once $template '<meta charset="utf-8">' '<meta charset="utf-8">@@BASE@@'
$template = Set-Once $template '<title>[^<]*</title>' '<title>@@TITLE@@</title>@@CANON@@'
$template = Set-Once $template '(?<=id="md" content=")[^"]*' '@@DESC@@'
$template = Set-Once $template '(?<=id="ogt" content=")[^"]*' '@@TITLE@@'
$template = Set-Once $template '(?<=id="ogd" content=")[^"]*' '@@DESC@@'
$template = Set-Once $template '(?<=id="ogi" content=")[^"]*' '@@IMG@@'
$template = Set-Once $template '<style>[\s\S]*?</style>' "<link rel=`"stylesheet`" href=`"app.css?v=$(Get-Hash $css)`">"
$template = Set-Once $template '<main id="app"></main>' '<main id="app">@@MAIN@@</main>'
$template = Set-Once $template '<script src="games.js"></script>\s*<script>[\s\S]*?</script>' "<script>window.R='@@ROUTE@@';window.LG='@@LG@@'@@INTRO@@</script>`n<script src=`"games.js?v=$gamesHash`"></script>`n<script src=`"app.js?v=$(Get-Hash $js)`"></script>"
# Bài giới thiệu cuối trang chỉ có ở trang chủ tiếng Việt, trang khác chỉ giữ nút mà script cần
$about = '(?<=<section id="about" lang="vi" hidden>)[\s\S]*?(?=</section>)'
$plain = Set-Once $template $about '<button id="ab"></button>'
$marks = '@@(LANG|BASE|TITLE|CANON|DESC|IMG|MAIN|ROUTE|LG|INTRO)@@'
$script:urls = New-Object Collections.Generic.List[string]

function Convert-Links($t) {
  $t = $t -replace 'href="#/c/(\w+)"', "href=`"${pre}categories/`$1/`"" -replace 'href="#/"', "href=`"$(if ($pre) { $pre } else { './' })`"" -replace 'href="#/tags"', "href=`"${pre}tags/`""
  if ($t.Contains('href="#/')) { throw 'Còn link dạng #/ chưa đổi được trong phần HTML cố định' }
  $t
}
function Get-JsText($t) { '"' + $t.Replace('\', '\\').Replace('"', '\"').Replace('<', '\u003c') + '"' }
# File gioi-thieu/<ngôn ngữ>.txt: mỗi dòng "tên-game|bài giới thiệu"
function Get-Lines($name) {
  $o = @{}; $file = Join-Path (Join-Path $PSScriptRoot 'gioi-thieu') "$name.txt"
  if (-not (Test-Path $file)) { return $o }
  $no = 0
  foreach ($line in [IO.File]::ReadAllLines($file, $utf8)) {
    $no++; if (-not $line.Trim()) { continue }
    $k, $v = $line.Split([char[]]'|', 2)
    if (-not "$v".Trim() -or $o.ContainsKey($k)) { throw "gioi-thieu/$name.txt dòng ${no}: thiếu nội dung hoặc trùng tên game" }
    $o[$k] = $v.Trim()
  }
  $o
}
$tails = Get-Lines 'duoi-mo-ta'
# $path là địa chỉ gọn, ví dụ "games/slope/" (trang chủ là ""). Nội dung nằm ở games/slope/index.html.
function Get-Url($lang, $path) { if ($lang -ne $dl) { "$site/$lang/$path" } else { "$site/$path" } }
# Địa chỉ cũ dạng games/slope.html chỉ còn là trang chuyển sang games/slope/
function Write-Moved($full, $url, $title) {
  $to = $full.TrimEnd('/').Split('/')[-1] + '/'
  $link = if ($url) { "<link rel=`"canonical`" href=`"$url`">`n" } else { '' }
  $t = "<!doctype html>`n<meta charset=`"utf-8`">`n<title>$(Get-Html $title)</title>`n$link<meta http-equiv=`"refresh`" content=`"0;url=$to`">`n<script>location.replace('$to'+location.search+location.hash)</script>`n<a href=`"$to`">$(Get-Html $title)</a>`n"
  [IO.File]::WriteAllText((Join-Path $Out ($full.TrimEnd('/') + '.html')), $t, $utf8)
}
function Write-Page($path, $route, $title, $desc, $img, $main, $index = $true, $intro = $null) {
  $full = $pre + $path
  $canon = ''; $url = ''
  if ($site) {
    $url = Get-Url $lang $path
    $sb = New-Object Text.StringBuilder "`n<link rel=`"canonical`" href=`"$url`">`n<meta property=`"og:url`" content=`"$url`">"
    foreach ($o in $langs) { [void]$sb.Append("`n<link rel=`"alternate`" hreflang=`"$(if ($hrefCodes[$o]) { $hrefCodes[$o] } else { $o })`" href=`"$(Get-Url $o $path)`">") }
    [void]$sb.Append("`n<link rel=`"alternate`" hreflang=`"x-default`" href=`"$(Get-Url $dl $path)`">")
    $canon = $sb.ToString()
    if ($index) { $script:urls.Add($url) }
  }
  $depth = $full.Split('/').Count - 1
  $v = @{
    LANG = $htmlLang; LG = $lang; ROUTE = $route; MAIN = $main; CANON = $canon
    BASE = if ($depth) { "`n<base href=`"$('../' * $depth)`">" } else { '' }
    INTRO = if ($intro) { ';window.INTRO=[' + (Get-JsText $intro) + ',' + (Get-JsText $desc) + ']' } else { '' }
    TITLE = Get-Html $title; DESC = Get-Html $desc
    IMG = Get-Html $(if ($img) { $img } else { $logo })
  }
  $parts = if (-not $path -and $lang -eq 'vi') { $homeParts } else { $plainParts }
  $sb = New-Object Text.StringBuilder
  for ($i = 0; $i -lt $parts.Count; $i++) { [void]$sb.Append($(if ($i % 2) { $v[$parts[$i]] } else { $parts[$i] })) }
  $file = Join-Path $Out ($full + 'index.html')
  [void][IO.Directory]::CreateDirectory((Split-Path $file))
  [IO.File]::WriteAllText($file, $sb.ToString(), $utf8)
  if ($path) { Write-Moved $full $url $title }
}
function Get-GameLinks($list) { '<ul>' + (@(foreach ($g in $list) { "<li><a href=`"${pre}games/$($g.slug)/`">$($g.html)</a></li>" }) -join '') + '</ul>' }
function Write-List($path, $route, $h, $desc, $list, $index = $true) {
  Write-Page $path $route "$h - $($x[2])" $desc '' "<h1>$(Get-Html $h)</h1><p>$(Get-Html $desc)</p>$(Get-GameLinks $list)" $index
}

# Các nhóm game giống nhau ở mọi ngôn ngữ, chỉ lọc một lần
foreach ($g in $games) { $g | Add-Member html (Get-Html $g.t) }
$byCat = @{}; foreach ($c in $catKeys) { $byCat[$c] = @($games | Where-Object { $_.c -eq $c }) }
$cats = @($catKeys | Where-Object { $byCat[$_].Count })
$used = @($games | ForEach-Object { $_.g } | Where-Object { $_ -and $tagEn.ContainsKey($_) } | Sort-Object -Unique)
$byTag = @{}; foreach ($k in $used) { $byTag[$k] = @($games | Where-Object { $_.g -contains $k }) }
$byList = @{
  new = @($games | Where-Object { $_.n }); hot = @($games | Where-Object { $_.hot }); orig = @($games | Where-Object { $_.o })
  local = @($games | Where-Object { $_.m -eq 'local' }); online = @($games | Where-Object { $_.m -eq 'online' }); score = @($games | Where-Object { $_.hs })
}

foreach ($lang in $langs) {
  $pre = if ($lang -eq $dl) { '' } else { "$lang/" }
  $htmlLang = if ($htmlCodes[$lang]) { $htmlCodes[$lang] } else { $lang }
  $x = Get-Strings (Get-Row 'X' $lang); $m = Get-Strings (Get-Row 'M' $lang); $s = Get-Strings (Get-Row 'S' $lang)
  $lrow = Get-Match $src "\n${lang}:\[('[^\n]*?',\[[^\n\]]*\])" "L.$lang"
  $l = Get-Strings $lrow
  $short = Get-Strings (Get-Match $lrow ',\[([^\]]*)\]' "tên danh mục $lang")
  if ($x.Count -ne 8 -or $m.Count -ne 8 -or $s.Count -ne 5 -or $short.Count -ne $catKeys.Count) { throw "Bản dịch '$lang' thiếu mục trong X, M, S hoặc L" }
  $vi = $lang -eq 'vi'
  $dc = Get-Strings (Get-Row 'DC' $lang); if ($dc.Count -ne $catKeys.Count + 1) { throw "DC.$lang phải có $($catKeys.Count + 1) mục" }
  $tagNames = if ($vi) { $tagVi } elseif ($lang -eq 'en') { $tagEn } else {
    $o = @{}
    foreach ($q in [regex]::Matches((Get-Match $src "\nconst TN=\{[\s\S]*?\n${lang}:\{([^\n]*)\}" "TN.$lang"), "'(\w+)':'((?:[^'\\]|\\.)*)'")) { $o[$q.Groups[1].Value] = $q.Groups[2].Value -replace '\\(.)', '$1' }
    $o
  }
  foreach ($k in $used) { if (-not $tagNames[$k]) { throw "Thẻ '$k' chưa có tên trong ngôn ngữ $lang" } }
  $cn = @{}; $ct = @{}
  for ($i = 0; $i -lt $catKeys.Count; $i++) { $c = $catKeys[$i]; $cn[$c] = $short[$i]; $ct[$c] = if ($vi) { $vc[$c] } else { Format-Text $x[3] $short[$i] } }
  $homeParts = [regex]::Split((Convert-Links $template), $marks)
  $plainParts = [regex]::Split((Convert-Links $plain), $marks)

  $intros = Get-Lines $lang
  $none = @($games | Where-Object { -not $_.d -and -not $intros.ContainsKey($_.slug) }).Count
  if ($none) { Write-Output "${lang}: $none game chưa có giới thiệu, dùng mô tả mẫu" }
  # Google hiện khoảng 160 chữ cái, hoặc khoảng 80 chữ Trung/Nhật
  $max = if ('ja', 'tw', 'cn' -contains $lang) { 85 } else { 160 }
  $catLinks = '<ul>' + (@(foreach ($c in $cats) { "<li><a href=`"${pre}categories/$c/`">$(Get-Html $ct[$c])</a></li>" }) -join '') + '</ul>'
  Write-Page '' '' $x[0] $x[1] '' "<h1>$(Get-Html $x[0])</h1><p>$(Get-Html $x[1])</p>$catLinks$(Get-GameLinks $byList.hot)"
  foreach ($c in $cats) {
    $desc = $dc[$catKeys.Count].Replace('{t}', $ct[$c]) + ' ' + $dc[[array]::IndexOf($catKeys, $c)]
    Write-List "categories/$c/" "c/$c" $ct[$c] $desc $byCat[$c]
  }
  foreach ($g in $games) {
    $desc = Format-Text $x[5] $g.t $(if ($vi) { $vc[$g.c] -replace '^G', 'g' } else { $cn[$g.c] })
    $own = if ($g.d) { $g.d } else { $intros[$g.slug] }
    $text = if ($own) { $own } else { $desc }
    if ($own) {
      $desc = $own
      if ($tails[$lang]) { $long = "$own $($tails[$lang].Replace('{n}', $g.t))"; if ($long.Length -le $max) { $desc = $long } }
    }
    $rel = @(foreach ($o in $byCat[$g.c]) { if ($o.slug -ne $g.slug) { $o } }) | Select-Object -First 14
    $pic = if ($g.img) { "<img src=`"$(Get-Html $g.img)`" alt=`"$($g.html)`" width=`"380`" height=`"285`">" } else { '' }
    Write-Page "games/$($g.slug)/" "g/$($g.slug)" "$($g.t) - $($x[2])" $desc $g.img "<h1>$($g.html)</h1>$pic<p>$(Get-Html $text)</p><p><a href=`"${pre}categories/$($g.c)/`">$(Get-Html $ct[$g.c])</a></p>$(Get-GameLinks $rel)" $true $own
  }
  foreach ($k in $used) {
    # Thẻ dưới 3 game quá mỏng nên không đưa vào sitemap
    Write-List "tags/$k/" "t/$k" (Format-Text $x[3] $tagNames[$k]) (Format-Text $x[4] $tagNames[$k]) $byTag[$k] ($byTag[$k].Count -ge 3)
  }
  $tagLinks = '<ul>' + (@(foreach ($k in $used) { "<li><a href=`"${pre}tags/$k/`">$(Get-Html $tagNames[$k])</a></li>" }) -join '') + '</ul>'
  Write-Page 'tags/' 'tags' "$($x[6]) - $($x[2])" $x[7] '' "<h1>$(Get-Html $x[6])</h1><p>$(Get-Html $x[7])</p>$tagLinks"
  $names = [ordered]@{ new = $m[6]; hot = $m[7]; orig = 'Y8 Original Games'; local = $m[1]; online = $m[2]; score = $s[0] }
  foreach ($k in $names.Keys) { if ($byList[$k].Count) { Write-List "lists/$k/" "l/$k" $names[$k] "$($names[$k]) - Y8. $($l[15])" $byList[$k] } }
}

if ($site) {
  $xml = "<?xml version=`"1.0`" encoding=`"UTF-8`"?>`n<urlset xmlns=`"http://www.sitemaps.org/schemas/sitemap/0.9`">`n" + (($script:urls | ForEach-Object { "<url><loc>$(Get-Html $_)</loc></url>" }) -join "`n") + "`n</urlset>`n"
  [IO.File]::WriteAllText((Join-Path $Out 'sitemap.xml'), $xml, $utf8)
  [IO.File]::WriteAllText((Join-Path $Out 'robots.txt'), "User-agent: *`nAllow: /`n`nSitemap: $site/sitemap.xml`n", $utf8)
  # Trang lỗi có thể hiện ở games/..., nên link và ảnh phải tính từ gốc
  $e404 = Join-Path $Out '404.html'
  if (Test-Path $e404) { [IO.File]::WriteAllText($e404, [IO.File]::ReadAllText($e404, $utf8).Replace('<meta charset="utf-8">', "<meta charset=`"utf-8`">`n<base href=`"$site/`">"), $utf8) }
} else { Write-Output 'Chưa có SITE_URL nên không tạo sitemap.xml, robots.txt và link chuẩn.' }
Write-Output "Đã tạo trang riêng bằng $($langs.Count) ngôn ngữ: $($games.Count) game, $($cats.Count) danh mục, $($used.Count) thẻ. Sitemap có $($script:urls.Count) link."
