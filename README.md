# Trang game tự động đăng lên Yandex Cloud

Mỗi lần nhánh `main` trên GitHub thay đổi, GitHub Actions dựng trang web và tải lên bucket Object Storage.

## Thiết lập một lần

### 1. Yandex Cloud

1. Vào **Identity and Access Management > Service accounts**, tạo tài khoản dịch vụ, ví dụ `github-deploy`.
2. Mở bucket, cấp cho tài khoản đó vai trò `storage.uploader` trên riêng bucket này.
3. Mở tài khoản dịch vụ, chọn **Create new key > Create static access key**. Lưu lại ID và khóa bí mật; khóa bí mật chỉ hiện một lần.
4. Trong bucket, mở **Settings > General**, đặt **Read objects** thành **For all**. Mọi file trong bucket sẽ xem được công khai.
5. Mở tab **Website**, chọn **Hosting**, trang chủ `index.html`, trang lỗi `404.html`.

### 2. GitHub

1. Tạo repo với nhánh `main`.
2. Vào **Settings > Secrets and variables > Actions**:
   - Tab **Secrets**: thêm `YC_ACCESS_KEY_ID` và `YC_SECRET_ACCESS_KEY`.
   - Tab **Variables**: thêm `YC_BUCKET` là tên bucket. Nếu dùng tên miền riêng, thêm `SITE_URL`, ví dụ `https://ten-mien.com`.
3. Đưa toàn bộ file lên repo, gồm cả thư mục `.github`.

Không ghi khóa vào bất kỳ file nào trong repo.

## Thêm game

Danh sách game nằm trong `static/games.js`. Chạy `lay-game.ps1` (chuột phải > Run with PowerShell) để lấy lại từ [chương trình nhúng của Y8](https://www.y8.com/games_for_your_website). Lệnh này ghi đè `games.js`, kể cả game bạn tự thêm. Mỗi game có dạng:

```js
var GAMES=[
  {t:"Tên game", c:"action", img:"images/anh.webp", url:"https://...", w:960, h:540, n:true, hot:true, o:false, m:"online", g:["car"], d:"Mô tả"},
];
```

`url` là link nhúng, `w` và `h` là kích thước gốc của game. `c` là một trong: `shooting`, `racing`, `arcade`, `rpg`, `girls`, `sports`, `puzzle`, `action`, `fun`, `skill`, `strategy`, `sim`, `kids`, `xmas`. `n:true` hiện nhãn Mới và đưa vào Game mới, `hot:true` đưa vào Game phổ biến, `o:true` đưa vào Original Games, `m` là `local` hoặc `online` cho game nhiều người chơi, `hs:true` đưa vào Game tính điểm cao, `k` là hướng dẫn cách chơi, `g` là các thẻ (danh sách trong `const G`). Mục nào chưa có game thì tự ẩn. Ảnh đặt trong `static/images`. Khi danh sách trống, trang hiện các ô mẫu.

## Trang riêng cho Google

Mỗi lần đăng, `tao-trang.ps1` tạo từ `static/index.html` và `static/games.js`:

- `games/<tên>/`, `categories/<tên>/`, `tags/<tên>/`, `lists/<tên>/`, `tags/`: mỗi địa chỉ là một thư mục có `index.html` bên trong, nên link không có đuôi `.html`
- `games/<tên>.html`...: địa chỉ cũ, chỉ chuyển người xem sang địa chỉ mới
- Các trang trên cho từng ngôn ngữ: ngôn ngữ mặc định ở địa chỉ gốc, ngôn ngữ khác trong thư mục riêng, ví dụ `vi/games/slope/`
- `app.css` và `app.js`, phần giao diện dùng chung tách từ `index.html`
- `sitemap.xml` và `robots.txt`, dùng địa chỉ trong `SITE_URL`

Không cần sửa các file này bằng tay. Ngôn ngữ mặc định là `const DL` trong `static/index.html`. Mỗi game trong `games.js` phải nằm trên một dòng. Khi bỏ một game, trang cũ của nó vẫn còn trong bucket, hãy xóa trong Yandex Cloud.

## Giới thiệu game

Bài giới thiệu nằm trong thư mục `gioi-thieu`, mỗi ngôn ngữ một file (`vi.txt`, `en.txt`...). Mỗi dòng là `tên-game|bài giới thiệu`, tên game lấy từ cuối link nhúng, ví dụ `slope`. Bài này hiện ở trang game và làm mô tả cho Google. Game chưa có dòng nào thì dùng mô tả mẫu. `duoi-mo-ta.txt` là câu thêm vào cuối mô tả khi còn chỗ.

## Đăng bài mới

Trong thư mục `posts` trên GitHub, chọn **Add file > Create new file**:

- Tên file: `2026-12-31-ten-bai.md` (không dấu, chữ thường)
- Dòng đầu: `# Tiêu đề bài viết`
- Bên dưới là nội dung Markdown

Bấm **Commit changes** để đăng. Theo dõi ở tab **Actions**.

## Xóa bài

Xóa file trong `posts` sẽ gỡ bài khỏi trang Blog (`/bai-viet/`), nhưng thư mục `<tên bài>` và file `<tên bài>.html` vẫn còn trong bucket. Hãy xóa cả hai trong Yandex Cloud.
