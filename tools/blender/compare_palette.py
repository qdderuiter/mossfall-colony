"""Mean luminance and saturation of a 2D shot vs a 3D shot, central crop (no HUD). Usage: compare_palette.py a.png b.png"""
import sys
from PIL import Image


def stats(path):
	im = Image.open(path).convert("RGB")
	w, h = im.size
	crop = im.crop((w // 6, h // 6, w * 5 // 6, h * 5 // 6)).resize((200, 120))
	hsv = crop.convert("HSV")
	n = 200 * 120
	lum = sum(0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in crop.getdata()) / n / 255
	sat = sum(p[1] for p in hsv.getdata()) / n / 255
	return lum, sat


a, b = stats(sys.argv[1]), stats(sys.argv[2])
print("2D lum %.3f sat %.3f | 3D lum %.3f sat %.3f | lum diff %+.0f%% sat diff %+.0f%%" % (
	a[0], a[1], b[0], b[1], (b[0] / a[0] - 1) * 100, (b[1] / a[1] - 1) * 100))
