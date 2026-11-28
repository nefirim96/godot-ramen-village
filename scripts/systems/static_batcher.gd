class_name StaticBatcher
extends RefCounted

## 정적 메쉬 자동 병합 (WebGL2 드로우콜 절감)
## - 루트 아래의 움직이지 않는 MeshInstance3D 를 [머티리얼 × 정점 형식 × 14m 셀 × 가시 거리] 단위로 하나의 메쉬로 합친다.
## - 머티리얼 인스턴스를 그대로 공유하므로 런타임 색 변경(내 가게 간판 등)도 그대로 반영된다.
## - stop_nodes(회전 놀이기구·토글되는 지붕 그룹·애니메이션 메쉬)와 그 하위는 건드리지 않는다.
## - 투명·빌보드·셰이더·오브젝트 공간 트라이플래너·스킨 메쉬는 제외한다.

const FORMAT_KEYS := [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]

const SKIP_PROPS := ["resource_name", "resource_path", "resource_local_to_scene", "resource_scene_unique_id", "script"]

## 속성이 완전히 같은 머티리얼을 하나의 인스턴스로 통일 (protected 는 런타임에 바뀌므로 제외)
static func canonical_material(mat: Material, protected: Array, canon: Dictionary) -> Material:
	if mat == null or protected.has(mat) or not (mat is BaseMaterial3D):
		return mat
	var cache: Dictionary = canon.get("__by_id", {})
	var mid := mat.get_instance_id()
	if cache.has(mid):
		return cache[mid]
	var parts := PackedStringArray()
	for p in mat.get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_STORAGE) == 0:
			continue
		var pname: String = p["name"]
		if SKIP_PROPS.has(pname):
			continue
		parts.append("%s=%s" % [pname, str(mat.get(pname))])
	var sig := mat.get_class() + "|" + "|".join(parts)
	var out: Material = canon.get(sig, mat)
	if not canon.has(sig):
		canon[sig] = mat
	cache[mid] = out
	canon["__by_id"] = cache
	return out

static func batch(root: Node3D, stop_nodes: Array, cell: float = 14.0, protected: Array = [], canon: Dictionary = {}) -> Dictionary:
	var inv := root.global_transform.affine_inverse()
	var groups := {}
	var merged_nodes: Array[MeshInstance3D] = []
	var stack: Array[Node] = []
	for c in root.get_children():
		stack.append(c)

	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if stop_nodes.has(n):
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n.get_script() != null:
			continue
		for c in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var surf_info := _eligible_surfaces(mi)
		if surf_info.is_empty():
			continue

		var xf := inv * mi.global_transform
		if xf.basis.determinant() <= 0.0:
			continue
		var center := xf * mi.mesh.get_aabb().get_center()
		var cx := int(floor(center.x / cell))
		var cz := int(floor(center.z / cell))
		var rng := 0
		if mi.visibility_range_end > 0.0:
			rng = int(ceil(mi.visibility_range_end / 10.0)) * 10
		for info in surf_info:
			var mat: Material = canonical_material(info["mat"], protected, canon)
			var key := "%d|%d|%d|%d|%d" % [mat.get_instance_id() if mat else 0, int(info["fmt"]), cx, cz, rng]
			if not groups.has(key):
				groups[key] = {"mat": mat, "items": [], "cx": cx, "cz": cz, "rng": rng}
			(groups[key]["items"] as Array).append({"mesh": mi.mesh, "surf": int(info["surf"]), "xf": xf})
		merged_nodes.append(mi)

	var batches := 0
	for key in groups.keys():
		var g: Dictionary = groups[key]
		var items: Array = g["items"]
		var origin := Vector3((float(g["cx"]) + 0.5) * cell, 0.0, (float(g["cz"]) + 0.5) * cell)
		var to_local := Transform3D(Basis(), -origin)
		var st := SurfaceTool.new()
		for it in items:
			st.append_from(it["mesh"], int(it["surf"]), to_local * (it["xf"] as Transform3D))
		var am := st.commit()
		if am == null or am.get_surface_count() == 0:
			continue
		if g["mat"]:
			am.surface_set_material(0, g["mat"])
		var bmi := MeshInstance3D.new()
		bmi.name = "Batch_%d" % batches
		bmi.mesh = am
		bmi.position = origin
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if int(g["rng"]) > 0:
			bmi.visibility_range_end = float(g["rng"])
			bmi.visibility_range_end_margin = 4.0
		root.add_child(bmi)
		batches += 1

	for mi in merged_nodes:
		if mi.get_child_count() == 0:
			mi.queue_free()
		else:
			mi.mesh = null
	return {"merged": merged_nodes.size(), "batches": batches}

## 모든 서피스가 병합 가능할 때만 [{surf, mat, fmt}] 를 돌려준다. 하나라도 불가하면 빈 배열.
static func _eligible_surfaces(mi: MeshInstance3D) -> Array:
	var mesh := mi.mesh
	if mesh == null or mi.skin != null or mi.material_overlay != null:
		return []
	if mi.visibility_range_begin > 0.0:
		return []
	if mesh is ArrayMesh and (mesh as ArrayMesh).get_blend_shape_count() > 0:
		return []
	var out: Array = []
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
			return []
		if arrays[Mesh.ARRAY_BONES] != null:
			return []
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return []
		var mat := mi.get_active_material(s)
		if mat != null:
			if not (mat is BaseMaterial3D):
				return []
			var bm := mat as BaseMaterial3D
			# 알파 블렌딩만 정렬 문제가 있으므로 제외 (시저/해시는 병합 가능)
			if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
				return []
			if bm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
				return []
			if bm.no_depth_test or bm.next_pass != null:
				return []
			if (bm.uv1_triplanar and not bm.uv1_world_triplanar) or (bm.uv2_triplanar and not bm.uv2_world_triplanar):
				return []
		var fmt := 0
		for i in range(FORMAT_KEYS.size()):
			if arrays[FORMAT_KEYS[i]] != null:
				fmt |= 1 << i
		out.append({"surf": s, "mat": mat, "fmt": fmt})
	return out
