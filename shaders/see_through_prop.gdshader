// Material för saker i världen (träd, stenar, ruiner, hyddor, hamnens hus) – Pace 15.
// Allt som hamnar mellan kameran och skeppet ritas glest (rutmönster) eller inte alls,
// så att skeppet alltid syns uppifrån. Fungerar i GL Compatibility och kräver ingen
// sortering av genomskinliga ytor.
shader_type spatial;
render_mode depth_draw_opaque, cull_back;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = false;  // träd och stenar har sina färger i hörnen
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

// Sätts av follow_camera.gd varje bildruta: var skeppet är och hur bred "genomsiktscylindern" är.
global uniform vec3 see_through_target;
global uniform float see_through_radius;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 seg = see_through_target - cam;
	float t = clamp(dot(world_pos - cam, seg) / max(dot(seg, seg), 0.0001), 0.0, 1.0);
	float d = distance(world_pos, cam + seg * t);
	if (see_through_radius > 0.0 && t > 0.02 && t < 0.96 && d < see_through_radius) {
		// Innerst helt borta, längre ut ett rutmönster som ser genomskinligt ut
		ivec2 p = ivec2(FRAGCOORD.xy);
		if (d < see_through_radius * 0.55 || ((p.x + p.y) & 1) == 0) {
			discard;
		}
	}
	vec3 c = albedo.rgb;
	if (use_vertex_color) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
