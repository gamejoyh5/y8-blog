"""Dựng trang web tĩnh từ posts/*.md vào thư mục dist/."""
import datetime
import html
import re
import shutil
import sys
from pathlib import Path

import markdown

SITE_NAME = "Y8"
SITE_DESCRIPTION = "Bài viết mới nhất"

ROOT = Path(__file__).resolve().parent
DIST = ROOT / "dist"
FILENAME = re.compile(r"(\d{4}-\d{2}-\d{2})-([a-z0-9]+(?:-[a-z0-9]+)*)\.md")
RESERVED = {"index", "404", "bai-viet"}

PAGE = """<!doctype html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{description}">
<link rel="stylesheet" href="style.css">
</head>
<body>
<header><a href="index.html"><img src="logo.svg" alt="{site}" width="80" height="44"></a></header>
<main>
{body}
</main>
</body>
</html>
"""


def fail(message):
    sys.exit(f"LỖI: {message}")


def read_post(path):
    match = FILENAME.fullmatch(path.name)
    if not match:
        fail(f"{path.name}: tên file phải có dạng 2026-12-30-ten-bai.md "
             "(chữ thường, không dấu, nối bằng dấu gạch ngang)")
    try:
        date = datetime.date.fromisoformat(match[1])
    except ValueError:
        fail(f"{path.name}: ngày không hợp lệ")
    slug = match[2]
    if slug in RESERVED:
        fail(f"{path.name}: không được đặt tên bài là '{slug}'")

    text = path.read_text(encoding="utf-8-sig").strip()
    first, _, rest = text.partition("\n")
    if not first.startswith("# ") or not first[2:].strip():
        fail(f"{path.name}: dòng đầu tiên phải là tiêu đề, ví dụ: # Tên bài viết")
    return {
        "date": date,
        "slug": slug,
        "title": first[2:].strip(),
        "content": markdown.markdown(rest, extensions=["extra", "sane_lists"]),
    }


def write_page(name, title, description, body):
    (DIST / name).write_text(
        PAGE.format(
            title=html.escape(title),
            description=html.escape(description),
            site=html.escape(SITE_NAME),
            body=body,
        ),
        encoding="utf-8",
    )


def main():
    posts = [read_post(p) for p in (ROOT / "posts").glob("*.md")]
    posts.sort(key=lambda p: (p["date"], p["slug"]), reverse=True)

    seen = set()
    for post in posts:
        if post["slug"] in seen:
            fail(f"có hai bài trùng tên '{post['slug']}'")
        seen.add(post["slug"])

    if DIST.exists():
        shutil.rmtree(DIST)
    shutil.copytree(ROOT / "static", DIST)

    items = []
    for post in posts:
        title = html.escape(post["title"])
        date = f"{post['date']:%d/%m/%Y}"
        write_page(
            f"{post['slug']}.html",
            f"{post['title']} - {SITE_NAME}",
            post["title"],
            f"<article>\n<h1>{title}</h1>\n<time>{date}</time>\n{post['content']}\n</article>",
        )
        items.append(f'<li><a href="{post["slug"]}.html">{title}</a><time>{date}</time></li>')

    listing = "\n".join(items) or "<li>Chưa có bài viết nào.</li>"
    write_page(
        "bai-viet.html",
        f"Blog - {SITE_NAME}",
        SITE_DESCRIPTION,
        f'<h1>{html.escape(SITE_DESCRIPTION)}</h1>\n<ul class="posts">\n{listing}\n</ul>',
    )
    write_page("404.html", f"Không tìm thấy - {SITE_NAME}", "Không tìm thấy trang",
               "<h1>Không tìm thấy trang</h1>\n<p>Trang này không tồn tại hoặc đã được chuyển đi.</p>")
    print(f"Đã dựng {len(posts)} bài viết vào dist/")


if __name__ == "__main__":
    main()
