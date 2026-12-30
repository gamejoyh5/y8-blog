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
   - Tab **Variables**: thêm `YC_BUCKET` là tên bucket.
3. Đưa toàn bộ file lên repo, gồm cả thư mục `.github`.

Không ghi khóa vào bất kỳ file nào trong repo.

## Thêm game

Mở `static/index.html`, tìm `const GAMES=[]` và thêm từng game:

```js
const GAMES=[
  {t:"Tên game", c:"action", img:"images/anh.webp", url:"https://...", n:true, hot:true, o:false, m:"online", g:["car"], d:"Mô tả"},
];
```

`c` là một trong: `shooting`, `racing`, `arcade`, `rpg`, `girls`, `sports`, `puzzle`, `action`, `fun`, `skill`, `strategy`, `sim`, `kids`, `xmas`. `n:true` hiện nhãn Mới và đưa vào Game mới, `hot:true` đưa vào Game phổ biến, `o:true` đưa vào Original Games, `m` là `local` hoặc `online` cho game nhiều người chơi, `g` là các thẻ (danh sách trong `const G`). Mục nào chưa có game thì tự ẩn. Ảnh đặt trong `static/images`. Khi danh sách trống, trang hiện các ô mẫu.

## Đăng bài mới

Trong thư mục `posts` trên GitHub, chọn **Add file > Create new file**:

- Tên file: `2026-12-31-ten-bai.md` (không dấu, chữ thường)
- Dòng đầu: `# Tiêu đề bài viết`
- Bên dưới là nội dung Markdown

Bấm **Commit changes** để đăng. Theo dõi ở tab **Actions**.

## Xóa bài

Xóa file trong `posts` sẽ gỡ bài khỏi trang Blog (`bai-viet.html`), nhưng file HTML cũ vẫn còn trong bucket. Hãy xóa file đó trong Yandex Cloud.
