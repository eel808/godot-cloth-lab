shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D positions : filter_linear, repeat_disable;
uniform float atlas_rows = 1152.0;
uniform vec3 dye : source_color = vec3(.075,.53,.55);
uniform vec3 trim : source_color = vec3(.99,.87,.61);
uniform bool decorated = true;
uniform sampler2D cloth_map : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
uniform bool use_map = false;
varying flat float tone;

void vertex() {
    tone = INSTANCE_CUSTOM.x;
    vec2 coord=(vec2(.5,float(INSTANCE_ID)*12.+.5)+UV*11.)/vec2(24.,atlas_rows);
    VERTEX=textureLod(positions,coord,0.).xyz;
    vec3 n=normalize(textureLod(positions,coord+vec2(.50,0.),0.).xyz+vec3(0.,0.,1e-7));
    // Small secondary gathers follow the deformed surface. Do not move the attached edge.
    float arc = 23.5619*UV.x + 1.55*UV.y + VERTEX.z*2.1 + tone*3.14;
    float amount = .013 * smoothstep(0.,.18,UV.y) * (.47+.53*UV.y);
    vec3 tang = normalize(vec3(n.z,.001,-n.x));
    VERTEX += n * amount * sin(arc);
    NORMAL = normalize(n - tang * (amount*16.83*cos(arc)));
}

void fragment() {
    vec3 base = dye;
    base *= mix(vec3(.88,.95,1.08),vec3(1.14,1.045,.91),tone);
    if (use_map) {
        base *= texture(cloth_map,UV).rgb;
    }
    float accent=0.;
    if (decorated) {
        vec2 border=min(UV,1.-UV);
        float margin=min(border.x,border.y);
        float diamond=abs(dot(abs(UV-.5),vec2(1.))-.215);
        float line=min(abs(margin-.030)-.005,diamond-.009);
        float feather=max(.001,.62*fwidth(line));
        accent=1.-smoothstep(-feather,feather,line);
        base *= .76+UV.y*.44;
    }
    ALBEDO=mix(base,trim,accent);
    ROUGHNESS=.47;
    SPECULAR=.32;
}
