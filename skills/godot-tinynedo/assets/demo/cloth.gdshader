shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform bool show_grid = false;
uniform vec2 cells = vec2(44.,36.);
float band(float x, float radius){
    float fw = max(fwidth(x)*0.55,0.0002);
    return 1.0 - smoothstep(radius-fw,radius+fw,abs(x));
}
float spark(vec2 p, float r){
    vec2 q=sqrt(abs(p)/r);
    return 1.-smoothstep(0.93,1.07,q.x+q.y);
}
void fragment(){
    vec2 p=(UV-0.5)*vec2(1.22,1.);
    vec2 e=(0.5-abs(UV-0.5))*vec2(1.22,1.);
    float d=min(e.x,e.y);
    float edge=max(band(d-0.013,0.005),band(d-0.039,0.0017));
    vec2 b=abs(p);
    float corner = spark(b-vec2(.54,.43),.039);
    vec2 o=p-vec2(0.,-.01);
    float arc=band(length(o)-.177,.0025);
    arc=max(arc,band(length(o)-.165,.001));
    float star=max(spark(o*vec2(1.21,.81),.114),spark(o.yx*vec2(1.13,1.96),.11));
    float satellite=max(spark(abs(o)-vec2(.19,0.),.032),spark(abs(o)-vec2(0.,.18),.026));

    float ornament=max(max(edge,corner),max(max(star,satellite),arc));
    float dots=band(length(vec2(fract(p.x*13.+.5)-.5,(d-.065)*13.)),.085);
    ornament=max(ornament,dots*step(e.y,e.x));
    vec3 shade=mix(vec3(.008,.037,.125),vec3(.012,.305,.38),smoothstep(0.,.96,UV.y));
    shade*=.85+.15*cos(23.*p.x+1.2*sin(5.*p.y));
    shade=mix(shade,vec3(.008,.03,.082),1.-smoothstep(.036,.037,d));
    ALBEDO=mix(shade,vec3(.96,.61,.22),ornament);
    METALLIC=.07+.31*ornament;
    ROUGHNESS=.495+.052*cos(p.x*53.);
    RIM=.35;
    RIM_TINT=.75;
    if(show_grid){
        vec2 g=abs(fract(UV*cells-.5)-.5)/max(fwidth(UV*cells),vec2(.001));
        float lines=1.-smoothstep(.15,.72,min(g.x,g.y));
        ALBEDO=mix(ALBEDO,vec3(.32,.85,.89),lines*.8);
    }
}
