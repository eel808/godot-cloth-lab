shader_type spatial;
render_mode cull_disabled;
uniform sampler2D coords : filter_linear, repeat_disable;
uniform int side = 16;
uniform int panel_id = 0;
uniform int total = 1;
uniform float phase = 0.0;
uniform bool far_panel = false;
uniform vec3 dye : source_color = vec3(.07,.54,.65);
vec3 point_at(vec2 uv){
	if(far_panel){
		float wave=sin(8.*uv.x+4.*uv.y+phase)*.085+sin(11.*uv.y+phase*.64)*.042;
		return vec3((uv.x-.5)*1.40,1.61-uv.y*1.35,uv.y*(.23+wave));
	}
	vec2 t=vec2(.5)+clamp(uv,vec2(0.),vec2(1.))*float(side-1);
	t.y+=float(panel_id*side);
	return textureLod(coords,t/vec2(float(side),float(total*side)),0.).xyz;
}
void vertex(){
	vec2 h=vec2(0.48/float(side-1),0.);
	vec3 dx=point_at(UV+h.xy)-point_at(UV-h.xy);
	vec3 dy=point_at(UV+h.yx)-point_at(UV-h.yx);
	VERTEX=point_at(UV);
	NORMAL=normalize(cross(dy,dx)+vec3(0.,0.,.00000001));
}
void fragment(){
	vec2 dist=min(UV,1.-UV);
	float d=min(dist.x,dist.y);
	float hem=1.-smoothstep(.004,.009,abs(d-.03));
	float diamond=1.-smoothstep(.009,.017,abs(dot(abs(UV-.5),vec2(1.))-.215));
	float accent=max(hem,diamond);
	ALBEDO=mix(dye*(.53+UV.y*.68),vec3(.99,.64,.24),accent);
	ROUGHNESS=.48;
	RIM=.34;
	RIM_TINT=.75;
}
