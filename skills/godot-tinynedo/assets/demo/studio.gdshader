shader_type spatial;
varying vec3 wp;
void vertex() {
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment() {
	vec2 grid=wp.xz*2.;
	vec2 w=max(fwidth(grid),vec2(.0001));
	vec2 g=abs(fract(grid-.5)-.5)/w;
	float ink=(1.-smoothstep(.0,.8,min(g.x,g.y)))*(1.-smoothstep(1.,5.,length(wp.xz)));
	ALBEDO=vec3(.007,.013,.024)+ink*vec3(.010,.016,.022);
	ROUGHNESS=.91;
}
