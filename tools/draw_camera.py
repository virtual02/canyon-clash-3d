"""绘制《峡谷争锋 3D》摄像机参数侧视示意图（Pillow，无第三方依赖）。"""
import math
from PIL import Image, ImageDraw, ImageFont

W, H = 1280, 720
BG = (14, 17, 23)
GRID = (28, 36, 52)
TXT = (226, 233, 244)
DIM = (140, 156, 180)
CYAN = (58, 212, 255)
GOLD = (255, 206, 112)
PINK = (255, 106, 138)
GREEN = (124, 247, 196)

FONT = "C:/Windows/Fonts/msyh.ttc"
FONTB = "C:/Windows/Fonts/msyhbd.ttc"


def f(size, bold=False):
    return ImageFont.truetype(FONTB if bold else FONT, size)


img = Image.new("RGB", (W, H), BG)
d = ImageDraw.Draw(img)
for x in range(0, W, 40):
    d.line([(x, 0), (x, H)], fill=GRID, width=1)
for y in range(0, H, 40):
    d.line([(0, y), (W, y)], fill=GRID, width=1)

K = 0.55           # 像素 / 世界单位
GY = 604           # 地面线 y
FOOT_X = 448       # 相机地面投影 x
D, PITCH, FOV = 950.0, 52.0, 42.0
BACK = D * math.cos(math.radians(PITCH))     # 584.9
HEIGHT = D * math.sin(math.radians(PITCH))   # 748.6
TOP = 1245.9       # 上边缘射线落地水平距
BOT = 228.9        # 下边缘射线落地水平距

cam = (FOOT_X, GY - HEIGHT * K)
tgt = (FOOT_X + BACK * K, GY)
top_g = (FOOT_X + TOP * K, GY)
bot_g = (FOOT_X + BOT * K, GY)

# 地面
d.rectangle([0, GY, W, H], fill=(18, 23, 34))
d.line([(0, GY), (W, GY)], fill=(90, 110, 140), width=3)

# 视锥填充
d.polygon([cam, top_g, bot_g], fill=(24, 40, 58))
# 射线
d.line([cam, top_g], fill=CYAN, width=3)
d.line([cam, bot_g], fill=CYAN, width=3)
d.line([cam, tgt], fill=GOLD, width=3)
# 高度 / 后撤 虚线
for y in range(int(cam[1]), GY, 14):
    d.line([(FOOT_X, y), (FOOT_X, min(y + 7, GY))], fill=DIM, width=2)
for x in range(FOOT_X, int(tgt[0]), 14):
    d.line([(x, GY + 34), (min(x + 7, tgt[0]), GY + 34)], fill=DIM, width=2)

# 俯仰角弧（相机处，水平方向与主射线之间）
ax, ay = cam
d.line([(ax, ay), (ax + 140, ay)], fill=DIM, width=1)
d.arc([ax - 110, ay - 110, ax + 110, ay + 110], start=0, end=PITCH, fill=GOLD, width=3)
d.text((ax + 118, ay + 18), "俯仰 −52°", font=f(20, True), fill=GOLD)

# FOV 弧
d.arc([ax - 190, ay - 190, ax + 190, ay + 190], start=31, end=73, fill=CYAN, width=3)
d.text((ax + 196, ay + 78), "FOV 42°（垂直）", font=f(20, True), fill=CYAN)

# 相机
d.rounded_rectangle([ax - 34, ay - 26, ax + 34, ay + 26], radius=10, fill=(40, 56, 80), outline=CYAN, width=3)
d.polygon([(ax + 40, ay), (ax + 16, ay - 15), (ax + 16, ay + 15)], fill=CYAN)
d.text((ax - 168, ay + 34), "Camera3D", font=f(20, True), fill=CYAN)
d.line([(ax - 56, ay + 42), (ax - 36, ay + 10)], fill=CYAN, width=2)

# 高度标注
d.line([(FOOT_X - 26, cam[1]), (FOOT_X - 26, GY)], fill=DIM, width=2)
d.line([(FOOT_X - 34, cam[1]), (FOOT_X - 18, cam[1])], fill=DIM, width=2)
d.line([(FOOT_X - 34, GY), (FOOT_X - 18, GY)], fill=DIM, width=2)
d.text((FOOT_X - 160, (cam[1] + GY) / 2 - 16), "高度 749", font=f(20, True), fill=TXT)
# 后撤标注
d.text((FOOT_X + 150, GY + 44), "后撤 585", font=f(20, True), fill=TXT)
# 射程标注
d.text((tgt[0] + 46, GY + 44), "前视 661", font=f(20, True), fill=TXT)
d.text((bot_g[0] - 104, GY + 44), "后视 356", font=f(20, True), fill=TXT)
# 俯视深度括号
y0 = GY + 66
d.line([(bot_g[0], y0), (top_g[0], y0)], fill=(120, 140, 170), width=2)
for xx in (bot_g[0], top_g[0]):
    d.line([(xx, y0 - 8), (xx, y0 + 8)], fill=(120, 140, 170), width=2)
d.text(((bot_g[0] + top_g[0]) / 2 - 150, y0 + 10), "可视纵深 1018 单位（俯视梯形：近边宽 312 → 远边宽 1700）", font=f(18), fill=DIM)

# 目标点 + 英雄
tx, ty = tgt
d.ellipse([tx - 9, GY - 9, tx + 9, GY + 9], fill=GOLD)
d.rounded_rectangle([tx - 11, GY - 62, tx + 11, GY - 2], radius=10, fill=GREEN, outline=(230, 255, 245), width=2)
d.text((tx + 26, GY - 96), "英雄（镜头目标点，占屏高约 8.4%）", font=f(19, True), fill=GREEN)
d.text((tx + 26, GY - 70), "屏幕纵向位置约 57%，略偏下留出前方视野", font=f(16), fill=DIM)

# 标题与参数表
d.text((36, 26), "《峡谷争锋 3D》摄像机参数示意（侧视，非等比俯视）", font=f(30, True), fill=TXT)
rows = [
    "视角：固定偏航（不随英雄旋转），俯角 52°，类似王者荣耀的斜俯视 MOBA 视角",
    "FOV 42° · 机位距目标 950 · 机位高 749 · 水平后撤 585",
    "跟随：指数平滑 k=9（≈0.11s 时间常数），前瞻 ≤120，重心钳制 [420, 5580]",
]
for i, r in enumerate(rows):
    d.text((36, 76 + i * 30), r, font=f(19), fill=(190, 205, 225))

img.save("D:/AI/game/canyon-clash-3d/摄像机参数示意.png")
print("saved")