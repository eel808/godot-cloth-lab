shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D positions : filter_linear, repeat_disable;
uniform float atlas_rows = 1152.0;
uniform vec3 dye : source_color = vec3(.075,.53,.55);
uniform vec3 trim : source_color = vec3(.99,.87,.61);
uniform bool decorated = true;
uniform sampler2D cloth_map : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;
uniform bool use_map = false;
uniform bool compare_left = false;
uniform float seconds = 0.0;
varying flat float is_old;
varying flat float tone;

void vertex() {
    is_old = float(compare_left && INSTANCE_ID==0);
    tone = INSTANCE_CUSTOM.x;
    if (is_old>.5) {
        // Previous blue deformation at 60 Hz, recentered on the new sheet.
        float a = UV.x*8.+UV.y*4.+seconds*3.1416;
        float b = UV.y*11.+seconds*2.010624;
        float wave = sin(a)*.085 + sin(b)*.042;
        VERTEX=vec3((UV.x-.5)*1.40,.675-UV.y*1.35,UV.y*(.23+wave));
        vec3 dx=vec3(1.40,0.,UV.y*.68*cos(a));
        vec3 dy=vec3(0.,-1.35,.23+wave+UV.y*(.34*cos(a)+.462*cos(b)));
        NORMAL=normalize(cross(dy,dx));
    } else {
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
}

void fragment() {
    vec3 base = mix(dye,vec3(.089,.164,.438),is_old);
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
