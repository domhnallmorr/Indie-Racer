shader_type spatial;
render_mode cull_disabled;

#include "res://shared/materials/track/turf.gdshaderinc"
uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_color : source_color = vec4(.40,.43,.25,1.0);
uniform vec4 secondary_color : source_color = vec4(.52,.46,.31,1.0);
uniform int surface_kind = 0; // 0 rough turf, 1 maintained turf, 2 concrete, 3 asphalt, 4 gravel

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
    vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
    vec2 p=UV;
    float footprint=max(length(dFdx(p)),length(dFdy(p)));
    float grain=mix(noise(p*24.0),.5,smoothstep(.03,.3,footprint));
    float patches=noise(p*.038)*.65+noise(p*.13)*.35;
    vec3 color=base_color.rgb;
    if (surface_kind < 2) {
        float mix_amount=surface_kind==0 ? 0.2+0.4*patches : 0.06+0.12*patches;
        color=mix(color,secondary_color.rgb,mix_amount);
        color*=turf_fibres(turf_detail,p);
        if(surface_kind==1) { color*=1.0+0.068*turf_stripes(p); }
    } else if (surface_kind==4) {
        float stones=mix(noise(p*9.0),.5,smoothstep(.08,.6,footprint));
        color=mix(color,secondary_color.rgb,patches);
        color*=.93+.12*noise(p*.85)+(stones-.5)*.24;
    } else {
        color*=.94+.12*patches+(grain-.5)*.08;
        if(surface_kind==2) {
            vec2 grid=abs(mod(p+4.0,8.0)-4.0);
            float aa=max(footprint,.02);
            float seams=1.0-smoothstep(.025,.025+aa,min(grid.x,grid.y));
            color*=1.0-seams*.035;
        }
    }
    ALBEDO=color;
    ROUGHNESS=.97;
    SPECULAR=.12;
}
