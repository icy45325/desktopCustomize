#!/usr/bin/env python3
# 生成 App 图标：AppIcon.png（1024×1024）和 AppIcon.icns（macOS 图标容器，内含 16～1024 各尺寸 PNG）。
# 用法：python3 packaging/macos/make_icon.py        （需要 Pillow：pip install pillow）
# .icns 直接按格式写出，不依赖 macOS 的 iconutil，所以在任何系统上都能生成。
import io
import os
import struct

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
S = 1024
SS = 4                      # 超采样，最后缩小得到平滑边缘


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def draw_icon():
    W = S * SS
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    # macOS 图标网格：内容区 824×824 居中，圆角约 185
    inset, radius = 100 * SS, 185 * SS
    box = (inset, inset, W - inset, W - inset)

    # 投影
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((box[0], box[1] + 14 * SS, box[2], box[3] + 14 * SS), radius, fill=(40, 20, 90, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(22 * SS))
    img.alpha_composite(shadow)

    # 底：紫色斜向渐变（与 App 强调色一致）
    grad = Image.new("RGBA", (W, W))
    top, bottom = (124, 108, 245), (88, 70, 214)
    gp = grad.load()
    for y in range(0, W, SS):
        for x in range(0, W, SS):
            t = min(1.0, max(0.0, (x * 0.35 + y * 0.65) / W))
            c = lerp(top, bottom, t) + (255,)
            for dy in range(SS):
                for dx in range(SS):
                    gp[x + dx, y + dy] = c
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius, fill=255)
    img.paste(grad, (0, 0), mask)

    # 顶部高光
    hl = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(hl).ellipse((-W * 0.2, -W * 0.75, W * 1.2, W * 0.42), fill=(255, 255, 255, 34))
    hl_mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(hl_mask).rounded_rectangle(box, radius, fill=255)
    hl = hl.filter(ImageFilter.GaussianBlur(10 * SS))   # 柔和过渡，避免一条硬边
    img.paste(hl, (0, 0), Image.composite(hl.split()[3], Image.new("L", (W, W), 0), hl_mask))

    d = ImageDraw.Draw(img)
    u = SS

    # 白色聊天气泡（左上）+ 尾巴 + 三个点
    bx0, by0, bx1, by1 = 228 * u, 262 * u, 708 * u, 600 * u
    d.rounded_rectangle((bx0, by0, bx1, by1), 150 * u, fill=(255, 255, 255, 255))
    d.polygon([(300 * u, 560 * u), (250 * u, 700 * u), (430 * u, 590 * u)], fill=(255, 255, 255, 255))
    for i in range(3):
        cx, cy, r = (360 + i * 110) * u, 431 * u, 32 * u
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(108, 92, 231, 255))

    # 日历卡片（右下，压在气泡上）：白卡 + 珊瑚色页眉 + 3×2 日期格，其中一格高亮
    cx0, cy0, cx1, cy1 = 520 * u, 500 * u, 812 * u, 790 * u
    card_shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(card_shadow).rounded_rectangle((cx0, cy0 + 10 * u, cx1, cy1 + 10 * u), 52 * u, fill=(30, 15, 80, 120))
    img.alpha_composite(card_shadow.filter(ImageFilter.GaussianBlur(14 * u)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((cx0, cy0, cx1, cy1), 52 * u, fill=(255, 255, 255, 255))
    d.rounded_rectangle((cx0, cy0, cx1, cy0 + 86 * u), 52 * u, fill=(255, 107, 107, 255))
    d.rectangle((cx0, cy0 + 50 * u, cx1, cy0 + 86 * u), fill=(255, 107, 107, 255))
    for ring in (600, 732):   # 页眉上的两个装订环
        d.rounded_rectangle((ring * u - 12 * u, cy0 - 26 * u, ring * u + 12 * u, cy0 + 30 * u), 12 * u, fill=(245, 243, 255, 255))
    gx0, gy0, cell, gap = cx0 + 40 * u, cy0 + 118 * u, 60 * u, 16 * u
    for row in range(2):
        for col in range(3):
            x = gx0 + col * (cell + gap)
            y = gy0 + row * (cell + gap)
            on = (row, col) == (1, 1)
            d.rounded_rectangle((x, y, x + cell, y + cell), 16 * u, fill=(108, 92, 231, 255) if on else (226, 222, 248, 255))

    return img.resize((S, S), Image.LANCZOS)


def png_bytes(im, size):
    b = io.BytesIO()
    im.resize((size, size), Image.LANCZOS).save(b, "PNG", optimize=True)
    return b.getvalue()


def write_icns(im, path):
    # 类型 → 像素尺寸（Apple 定义；这些类型都可以直接装 PNG）
    entries = [(b"icp4", 16), (b"icp5", 32), (b"ic11", 32), (b"icp6", 64), (b"ic12", 64), (b"ic07", 128),
               (b"ic13", 256), (b"ic08", 256), (b"ic14", 512), (b"ic09", 512), (b"ic10", 1024)]
    body = b"".join(t + struct.pack(">I", 8 + len(p)) + p for t, p in ((t, png_bytes(im, s)) for t, s in entries))
    with open(path, "wb") as f:
        f.write(b"icns" + struct.pack(">I", 8 + len(body)) + body)


if __name__ == "__main__":
    icon = draw_icon()
    icon.save(os.path.join(HERE, "AppIcon.png"))
    write_icns(icon, os.path.join(HERE, "AppIcon.icns"))
    print("wrote AppIcon.png / AppIcon.icns")
