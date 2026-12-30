# Lay game tu chuong trinh nhung chinh thuc cua Y8 (y8.com/games_for_your_website)
# va ghi vao static/games.js. Chi lay ten, anh, the va link nhung; khong tai file game.
param([int]$Pages = 16, [int]$PerCategory = 20, [int]$Newest = 20)
$ErrorActionPreference = 'Stop'
$base = 'https://www.y8.com/games_for_your_website'

$catRules = @(
  @('xmas', 'Christmas|Santa'),
  @('shooting', 'Shooting|Gun|Sniper|Canon|Shooter|Tank|Killing Games'),
  @('racing', 'Driving|Car|Racing|Bike|Motorcycle|Truck|Parking|Drifting|Bicycle'),
  @('sports', 'Sports|Football|Soccer|Basketball|Pool|Golf|Tennis|Table Tennis|Volleyball|Baseball|Bowling|Skateboard|Snooker'),
  @('action', 'Fighting|Action|Boxing|Sword|Ninja|Martial Arts|Wrestling|Beat .Em Up'),
  @('sim', 'Management|Business|Farm|Food Serving|Simulation|Restaurant|Tycoon|Idle'),
  @('girls', 'Girls?|Dress Up|Makeover / Make-up'),
  @('strategy', 'Tower Defense|Defense|Strategy|Defend|War'),
  @('kids', 'Educational|Kids|Drawing|Coloring|Numbers|Math|Letters|Baby Games'),
  @('puzzle', 'Puzzle|Thinking|Board Game|Match 3|Matching Game|Words|Hidden Object Games|Card Game|Cards|Memory'),
  @('rpg', 'RPG|Adventure|Fantasy|Rescue Game|Escape|Exploration'),
  @('fun', 'Funny|Crazy|Stickman|Animal|Prank|Cat|Dog'),
  @('arcade', 'Arcade|Snake|Bricks|Retro|Platforms|Side Scrolling|Pixel|Running Games')
)
$tagRules = [ordered]@{
  '3d' = '3D'; animal = 'Animal|Dog|Bunny'; cat = 'Cat'; fish = 'Fish|Fishing'; water = 'Water'; horse = 'Horse'; dinosaur = 'Dinosaur'; dragon = 'Dragon'
  car = 'Car|Driving'; racing = 'Racing'; truck = 'Truck'; bicycle = 'Bicycle'; parking = 'Parking'; train = 'Train'; aircraft = 'Aircraft|Airplane|Plane'; flying = 'Flying'
  football = 'Football|Soccer'; basketball = 'Basketball'; volleyball = 'Volleyball'; pool = 'Pool|Snooker'; boxing = 'Boxing'; table_tennis = 'Table Tennis'; skateboard = 'Skateboard'; surfing = 'Surfing'; ball = 'Ball'
  fps = 'First Person Shooter'; guns = 'Guns?|Shooting'; sniper = 'Sniper'; tank = 'Tank'; zombies = 'Zombies?'; sword = 'Sword'; street_fighting = 'Fighting'; monsters = 'Monsters'; tower = 'Tower Defense'
  dress_up = 'Dress Up'; princess = 'Princess'; care = 'Caring'; baby = 'Baby|Baby Games'; doctor = 'Doctor'; decoration = 'Decorate'; cake = 'Cake'; food = 'Food|Fruit'; restaurant = 'Cooking Games|Food Serving|Restaurant'; farm = 'Farm'; money = 'Money'
  match_3 = 'Match 3'; matching = 'Matching Game'; blocks = 'Blocks'; board_game = 'Board Game|Chess'; memory = 'Memory'; escape = 'Escape'; platforms = 'Platforms'; obstacles = 'Obstacle'; balancing = 'Balancing'
  educational = 'Educational'; math = 'Math'; coloring = 'Coloring|Drawing'; music = 'Music|Song'; funny = 'Funny'; ghost = 'Ghost|Horror'; christmas = 'Christmas'; multiplayer = 'Multiplayer'
}

function Test-Label($labels, $pattern) { foreach ($l in $labels) { if ($l -match "^(?:$pattern)$") { return $true } }; return $false }

function Read-Games($url) {
  $html = (Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 25).Content
  foreach ($part in ($html -split '(?=<li id="item_\d+")' | Select-Object -Skip 1)) {
    $name = [regex]::Match($part, '<a aria-label="([^"]+)" href="(https://www\.y8\.com/games/[a-z0-9_\-]+)"')
    $frame = [regex]::Match($part, 'https://y8\.com/embed/[a-z0-9_\-]+')
    $size = [regex]::Match($part, 'width: (\d+)px; height: (\d+)px')
    $img = [regex]::Match($part, 'https://cdn\d*\.y8\.com/cloudimage/\d+/file/w380h285_webp-[a-f0-9]+\.webp')
    if (-not ($name.Success -and $frame.Success -and $size.Success -and $img.Success)) { continue }
    $labels = [Net.WebUtility]::HtmlDecode([regex]::Match($part, 'data-label-ids="([^"]*)"').Groups[1].Value) -split ','
    $cats = @(foreach ($r in $catRules) { if (Test-Label $labels $r[1]) { $r[0] } })
    $cat = if ($cats.Count) { $cats[0] } else { 'skill' }
    [pscustomobject]@{
      t = [Net.WebUtility]::HtmlDecode($name.Groups[1].Value); c = $cat; img = $img.Value; url = $frame.Value
      w = [int]$size.Groups[1].Value; h = [int]$size.Groups[2].Value; p = $name.Groups[2].Value
      labels = $labels; cats = $cats; hot = $false; n = $false
    }
  }
}

$popular = @(foreach ($i in 1..$Pages) { Read-Games "${base}?order=popularity&page=$i"; Start-Sleep -Milliseconds 700 })
$new = @(Read-Games $base | Select-Object -First $Newest)
if ($popular.Count -lt 50) { throw "Chi doc duoc $($popular.Count) game; trang Y8 co the da doi cau truc. Giu nguyen games.js." }

$picked = [ordered]@{}; $count = @{}
$rank = 0
foreach ($g in $popular) {
  $rank++
  if ($picked.Contains($g.url)) { continue }
  if ([int]$count[$g.c] -ge $PerCategory) { continue }
  $g.hot = $rank -le 60
  $picked[$g.url] = $g; $count[$g.c] = [int]$count[$g.c] + 1
}
# Danh muc con it game: lay them game co nhan phu hop
foreach ($c in 'xmas', 'rpg', 'fun', 'strategy', 'kids', 'arcade', 'puzzle') {
  foreach ($g in $popular) {
    if ([int]$count[$c] -ge $PerCategory) { break }
    if ($g.cats -contains $c -and -not $picked.Contains($g.url)) { $g.c = $c; $picked[$g.url] = $g; $count[$c] = [int]$count[$c] + 1 }
  }
}
foreach ($g in $new) { if ($picked.Contains($g.url)) { $picked[$g.url].n = $true } else { $g.n = $true; $picked[$g.url] = $g; $count[$g.c] = [int]$count[$g.c] + 1 } }

# Hai game trung ten thi them so phia sau de tieu de khong trung nhau
$seen = @{}
foreach ($g in $picked.Values) { $k = $g.t; $seen[$k] = [int]$seen[$k] + 1; if ($seen[$k] -gt 1) { $g.t = "$k $($seen[$k])" } }

$lines = foreach ($g in $picked.Values) {
  $o = [ordered]@{ t = $g.t; c = $g.c; img = $g.img; url = $g.url; w = $g.w; h = $g.h; p = $g.p }
  if ($g.n) { $o.n = $true }
  if ($g.hot) { $o.hot = $true }
  if (Test-Label $g.labels 'Y8 Original') { $o.o = $true }
  if (Test-Label $g.labels 'Multiplayer|Online Multiplayer') { $o.m = 'online' } elseif (Test-Label $g.labels '2 Players?|Local Multiplayer') { $o.m = 'local' }
  if (Test-Label $g.labels 'Y8 Highscore') { $o.hs = $true }
  $o.g = @($tagRules.Keys | Where-Object { Test-Label $g.labels $tagRules[$_] })
  ConvertTo-Json $o -Compress
}
$out = "// Tao boi lay-game.ps1 tu y8.com/games_for_your_website. Co the them game rieng vao danh sach nay.`nvar GAMES=[`n" + ($lines -join ",`n") + "`n];`n"
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'static\games.js'), $out, (New-Object Text.UTF8Encoding($false)))
"Da ghi $($picked.Count) game"
($count.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' '
