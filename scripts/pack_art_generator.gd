class_name PackArtGenerator
extends RefCounted

## 농심·팔도·오뚜기 등 실제 라면 색감과 배치를 미묘하게 패러디한 12종 봉지 텍스처 생성기

static var _cache: Dictionary = {}

static func get_pack_texture(ramen: Dictionary) -> Texture2D:
	var id: String = ramen["id"]
	if _cache.has(id):
		return _cache[id]

	# ComfyUI로 생성한 실제 라면 봉지 이미지가 있으면 최우선 사용!
	var comfy_path := "res://assets/packs/%s.png" % id
	if ResourceLoader.exists(comfy_path):
		var loaded: Texture2D = load(comfy_path)
		if loaded:
			_cache[id] = loaded
			return loaded

	var w := 192
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base: Color = ramen["pack_color"]
	var accent := _get_accent_color(id, base)
	var stripe := _get_stripe_color(id)

	# 1. 배경 채우기 + 상하 봉지 실링(지그재그 은박 느낌)
	img.fill(base)
	for y in range(h):
		for x in range(w):
			# 상하 봉지 접합부
			if y < 14 or y >= h - 14:
				var rib := 0.85 if ((x / 4) % 2 == 0) else 0.72
				img.set_pixel(x, y, base.darkened(1.0 - rib))
			# 세로 광택 하이라이트 (비닐 봉지 반사)
			elif abs(x - 34) < 10:
				var gl := 1.0 - float(abs(x - 34)) / 10.0
				img.set_pixel(x, y, base.lightened(gl * 0.28))

	# 2. 라면 종류별 시그니처 레이아웃 (실제 봉지 구도를 미묘하게 패러디)
	match id:
		"bulkkeun", "bulkkeun_red":
			# 강렬한 레드 + 검은 대각선 띠 + 중앙 원형 붓글씨 엠블럼
			_fill_rect(img, 0, 152, w, 46, Color(0.10, 0.08, 0.08))
			_fill_circle(img, w / 2, 102, 52, Color(0.12, 0.09, 0.09))
			_fill_circle(img, w / 2, 102, 46, accent)
			_fill_circle(img, w / 2, 102, 34, Color(0.96, 0.90, 0.78))
		"bulkkeun_black":
			# 블랙 & 골드 고급 띠 + 중앙 레드/골드 엠블럼
			_fill_rect(img, 0, 14, w, 24, Color(0.78, 0.62, 0.24))
			_fill_rect(img, 0, 160, w, 34, Color(0.76, 0.14, 0.10))
			_fill_circle(img, w / 2, 104, 48, Color(0.84, 0.66, 0.24))
			_fill_circle(img, w / 2, 104, 41, Color(0.14, 0.12, 0.13))
		"tongtong":
			# 따뜻한 오렌지 + 하단 초록 다시마 띠 + 중앙 둥근 그릇
			_fill_rect(img, 0, 168, w, 52, Color(0.14, 0.46, 0.24))
			_fill_circle(img, w / 2, 110, 50, Color(0.98, 0.92, 0.76))
			_fill_circle(img, w / 2, 110, 40, Color(0.76, 0.26, 0.10))
		"jjajang":
			# 올리브 그린 + 브라운 + 골드 라벨 (짜장 패러디)
			_fill_rect(img, 0, 14, w, 56, Color(0.24, 0.44, 0.20))
			_fill_rect(img, 0, 168, w, 44, Color(0.88, 0.72, 0.26))
			_fill_circle(img, w / 2, 118, 46, Color(0.16, 0.09, 0.05))
		"bibim":
			# 시원한 파랑 + 대각선 화이트/레드 꽃무늬 띠 (팔도 비빔 패러디)
			_fill_rect(img, 0, 150, w, 54, Color(0.88, 0.18, 0.14))
			_fill_circle(img, w / 2, 102, 48, Color(0.98, 0.96, 0.92))
			_fill_circle(img, w / 2, 102, 36, Color(0.84, 0.22, 0.14))
		"gomtang":
			# 크림/베이지 + 남색 전통 띠 + 뽀얀 사골 그릇
			_fill_rect(img, 0, 14, w, 34, Color(0.16, 0.28, 0.52))
			_fill_circle(img, w / 2, 114, 50, Color(0.20, 0.30, 0.48))
			_fill_circle(img, w / 2, 114, 42, Color(0.96, 0.93, 0.84))
		_:
			# 일반 시그니처 가로 띠 + 중앙 라면 그릇 심볼
			_fill_rect(img, 0, 156, w, 44, stripe)
			_fill_circle(img, w / 2, 106, 48, Color(0.98, 0.95, 0.88))
			_fill_circle(img, w / 2, 106, 39, ramen["broth_color"])

	# 3. 좌측 상단 미니 브랜드 코너 마크 + 하단 라면 면발 심볼
	_fill_rect(img, 14, 24, 44, 20, Color(0.96, 0.94, 0.90))
	_fill_rect(img, 18, 28, 36, 12, accent)

	# 4. 중앙 그릇 안 꼬불꼬불 면발 무늬
	for k in range(-22, 23, 7):
		for dx in range(-24, 25):
			var px := w / 2 + dx
			var py := 108 + k + int(sin(float(dx) * 0.35) * 3.0)
			if px >= 0 and px < w and py >= 0 and py < h:
				if Vector2(px - w / 2, py - 108).length() < 30.0:
					img.set_pixel(px, py, ramen["noodle_color"])
					if py + 1 < h:
						img.set_pixel(px, py + 1, ramen["noodle_color"].darkened(0.15))

	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex

static func _get_accent_color(id: String, base: Color) -> Color:
	match id:
		"bulkkeun": return Color(0.92, 0.14, 0.10)
		"bulkkeun_red": return Color(0.84, 0.04, 0.06)
		"tongtong": return Color(0.95, 0.48, 0.12)
		"bibim": return Color(0.90, 0.18, 0.16)
		_: return base.lightened(0.18)

static func _get_stripe_color(id: String) -> Color:
	match id:
		"sigol": return Color(0.42, 0.24, 0.10)
		"muneo": return Color(0.16, 0.12, 0.16)
		"musong": return Color(0.94, 0.90, 0.72)
		"kimchi_cup": return Color(0.96, 0.78, 0.18)
		"jjatong": return Color(0.86, 0.42, 0.12)
		_: return Color(0.16, 0.16, 0.20)

static func _fill_rect(img: Image, x0: int, y0: int, rw: int, rh: int, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(maxi(0, y0), mini(h, y0 + rh)):
		for x in range(maxi(0, x0), mini(w, x0 + rw)):
			img.set_pixel(x, y, col)

static func _fill_circle(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var r2 := r * r
	for y in range(maxi(0, cy - r), mini(h, cy + r + 1)):
		for x in range(maxi(0, cx - r), mini(w, cx + r + 1)):
			var dx := x - cx
			var dy := y - cy
			if dx * dx + dy * dy <= r2:
				img.set_pixel(x, y, col)
