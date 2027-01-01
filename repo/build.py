#!/usr/bin/env python3
"""Dựng repo Sileo từ các file .deb.

    python3 repo/build.py <thư mục chứa .deb> <thư mục kết quả> <chủ/tên repo GitHub>

Kết quả là một trang tĩnh: Release, Packages, các file .deb, trang giới thiệu và phần mô tả cho Sileo.
Địa chỉ trang được suy ra từ tên repo, nên ai fork về cũng dùng được ngay.
"""
import bz2, email.utils, gzip, hashlib, html, json, lzma, re, shutil, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
debs, site, github = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
owner, name = github.split("/")
url = f"https://{owner.lower()}.github.io/" + ("" if name.lower() == f"{owner.lower()}.github.io" else f"{name}/")
source = f"https://github.com/{github}"

(site / "debs").mkdir(parents=True)

# --- Packages: thông tin của từng gói, cộng thêm phần chỉ repo mới biết
entries, files, version = [], {}, ""
for deb in sorted(debs.glob("*.deb")):
    data = deb.read_bytes()
    control = subprocess.run(["dpkg-deb", "-f", str(deb)], capture_output=True, check=True).stdout.decode().strip()
    fields = dict(line.split(": ", 1) for line in control.splitlines() if re.match(r"[A-Za-z-]+: ", line))
    shutil.copy(deb, site / "debs" / deb.name)
    files[fields["Architecture"]] = deb.name
    version = fields["Version"]
    entries.append("\n".join([
        control,
        f"Filename: ./debs/{deb.name}",
        f"Size: {len(data)}",
        f"MD5sum: {hashlib.md5(data).hexdigest()}",
        f"SHA256: {hashlib.sha256(data).hexdigest()}",
        f"Homepage: {source}",
        f"Icon: {url}CydiaIcon.png",
        f"Depiction: {url}",
        f"SileoDepiction: {url}depiction.json",
    ]))
missing = {"iphoneos-arm64e", "iphoneos-arm64"} - files.keys()
if missing:
    sys.exit(f"Thiếu gói cho {', '.join(sorted(missing))}")
packages = ("\n\n".join(entries) + "\n").encode()
index = {
    "Packages": packages,
    "Packages.gz": gzip.compress(packages, 9, mtime=0),
    "Packages.bz2": bz2.compress(packages, 9),
    "Packages.xz": lzma.compress(packages),
}
for file, data in index.items():
    (site / file).write_bytes(data)

# --- Release: giới thiệu repo và mã kiểm tra của các file Packages
release = [
    "Origin: Control Pages",
    "Label: Control Pages",
    "Suite: stable",
    "Version: 1.0",
    "Codename: ios",
    "Architectures: iphoneos-arm64 iphoneos-arm64e",
    "Components: main",
    "Description: Trung tâm điều khiển nhiều trang cho iPhone trên iOS 16, của Law.",
    f"Date: {email.utils.formatdate(usegmt=True).replace('GMT', 'UTC')}",
]
for title, algorithm in (("MD5Sum", hashlib.md5), ("SHA256", hashlib.sha256)):
    release.append(f"{title}:")
    release += [f" {algorithm(data).hexdigest()} {len(data)} {file}" for file, data in index.items()]
(site / "Release").write_text("\n".join(release) + "\n", encoding="utf-8")

# --- Nhật ký thay đổi
changes = [(v, re.findall(r"^- (.+)$", body, re.M)) for v, body in
           re.findall(r"^## (\S+)\n(.*?)(?=^## |\Z)", (HERE.parent / "CHANGELOG.md").read_text(encoding="utf-8"), re.M | re.S)]

# Bản mới có thể đã ghi trong CHANGELOG.md nhưng chưa build xong: chỉ kể tới bản đang phát hành.
names = [v for v, _ in changes]
if version in names:
    changes = changes[names.index(version):]
else:
    print(f"::warning::CHANGELOG.md chưa có mục cho bản {version}")

# --- Trang mô tả trong Sileo
def text(title, value): return {"class": "DepictionTableTextView", "title": title, "text": value}
def link(title, action): return {"class": "DepictionTableButtonView", "title": title, "action": action, "openExternal": 1}
def markdown(value): return {"class": "DepictionMarkdownView", "markdown": value}
def page(tab, views): return {"class": "DepictionStackView", "tabname": tab, "views": views}
line = {"class": "DepictionSeparatorView"}

depiction = {
    "class": "DepictionTabView",
    "minVersion": "0.4",
    "headerImage": f"{url}banner.png",
    "tintColor": "#0A84FF",
    "tabs": [
        page("Chi tiết", [
            markdown((HERE / "depiction.vi.md").read_text(encoding="utf-8")),
            line,
            text("Phiên bản", version), text("Yêu cầu", "iOS 16"), text("Tác giả", "Law"),
            link("Mã nguồn trên GitHub", source), link("Báo lỗi", f"{source}/issues"),
        ]),
        page("Thay đổi", [markdown("\n\n".join(f"### {v}\n" + "\n".join(f"- {c}" for c in items) for v, items in changes))]),
        page("English", [markdown((HERE / "depiction.en.md").read_text(encoding="utf-8")), line, link("Source code on GitHub", source)]),
    ],
}
(site / "depiction.json").write_text(json.dumps(depiction, ensure_ascii=False, indent=1), encoding="utf-8")

# --- Trang giới thiệu
content = (HERE / "index.html").read_text(encoding="utf-8")
latest = "\n".join(f"<li>{html.escape(item)}</li>" for item in changes[0][1])
for key, value in {"URL": url, "SOURCE": source, "VERSION": version, "CHANGES": latest,
                   "ROOTHIDE": f"debs/{files['iphoneos-arm64e']}", "ROOTLESS": f"debs/{files['iphoneos-arm64']}"}.items():
    content = content.replace("{{" + key + "}}", value)
(site / "index.html").write_text(content, encoding="utf-8")
for image, target in (("icon.png", "CydiaIcon.png"), ("banner.png", "banner.png")):
    shutil.copy(HERE / image, site / target)

print(f"Đã dựng repo {url} với Control Pages {version}")
