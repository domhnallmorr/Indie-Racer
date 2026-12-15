shader_type spatial;
#include "res://shared/materials/track/road_wear.gdshaderinc"
#include "res://content/tracks/kansas/surface_detail.gdshaderinc"
uniform sampler2D road_grain : filter_linear_mipmap_anisotropic, repeat_enable;
// UV: lap metres / metres outward from inner edge. UV2: groove offset / width.
uniform bool racing_surface = false;
uniform vec3 asphalt_tone : source_color = vec3(0.35, 0.36, 0.37);
uniform float concrete_panel_m = 0.0;
uniform float session_wear : hint_range(0.0,1.0) = 0.0;
uniform vec4 turn_starts;
uniform vec4 turn_ends;
uniform float rubber_strength : hint_range(0.0, 0.8) = 0.46;
varying vec2 surface_position;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1,311.7)))*43758.5453);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
               mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { surface_position = VERTEX.xz; }
void fragment() {
    vec2 p = surface_position;
    float footprint = max(length(dFdx(p)),length(dFdy(p)));
    // Average subpixel aggregate instead of allowing it to sparkle at speed.
    float stone = mix(noise(p*65.0),0.5,smoothstep(.008,.07,footprint));
    float grain = mix(noise(p*12.0),0.5,smoothstep(.04,.3,footprint));
    float weathering = noise(p*.3)*.6+noise(p*1.8)*.4;
    vec3 asphalt = asphalt_tone + vec3((stone-.5)*.10+(grain-.5)*.045+(weathering-.5)*.04);
    if (concrete_panel_m > 0.0) {
        vec2 joint = abs(fract(p/concrete_panel_m + 0.5)-0.5)*concrete_panel_m;
        float coverage = 1.0-smoothstep(.012,.012+max(.012,footprint),min(joint.x,joint.y));
        asphalt *= 1.0-.33*coverage*(1.0-smoothstep(.03,.24,footprint));
    }
    float rubber = 0.0;
    if (racing_surface) {
        float stone_detail = road_stone(road_grain,p);
        asphalt = asphalt_tone * (1.0 + (stone_detail-.30) + (weathering-.5)*.2);
        float s = UV.x, lateral = UV.y;
        float aa = max(fwidth(lateral),.008);
        float seam_distance = abs(mod(lateral+2.3,4.6)-2.3);
        float seam = 1.0-smoothstep(.018,.018+aa,seam_distance);
        asphalt *= 1.0-.12*seam;
        // Short patches stop at the existing longitudinal paving seams.
        vec2 cell = vec2(floor(s/26.0), floor(lateral/4.6));
        float patch = step(.93,wear_hash(cell))*smoothstep(.0,.11,seam_distance)
            *(1.0-smoothstep(3.2,3.35,abs(mod(s,26.0)-13.0)));
        asphalt *= 1.0-.12*patch;
        float exit_zone = 0.0;
        float turn = 0.0;
        for (int i=0; i<4; i++) {
            exit_zone = max(exit_zone,smoothstep(turn_ends[i]-140.,turn_ends[i]-30.,s)
                *(1.-smoothstep(turn_ends[i],turn_ends[i]+105.,s)));
            turn = max(turn,smoothstep(turn_starts[i],turn_starts[i]+65.0,s)
                *(1.0-smoothstep(turn_ends[i]-65.0,turn_ends[i],s)));
        }
        float across = lateral-UV2.x;
        float feather = (noise(vec2(s*.085,lateral*1.3))-.5)*.5;
        float groove = 1.0-smoothstep(.65,3.15,abs(across)+feather);
        float streaks = mix(noise(vec2(s*.07,across*8.0)),.5,smoothstep(.035,.3,footprint));
        float wider_wear = (1.0-smoothstep(2.0,5.5,abs(across)))*.12;
        rubber = turn*(groove*(.72+.28*streaks)+wider_wear);
        rubber = mix(rubber,racing_groove(UV,across,turn,weathering),.45);
        float tracks = 1.0-smoothstep(.07,.22+aa,abs(abs(across+.18*feather)-.84));
        rubber = clamp(rubber*(.8+.28*session_wear)
            + exit_zone*(groove*.23+tracks*.2)*(.3+.7*session_wear),0.,1.16);
        asphalt *= 1.0-loose_rubber(p,across,turn)*(.28+.99*session_wear);
        NORMAL = surface_bump(VERTEX,NORMAL,stone_detail,.005*(1.0-.55*rubber));
        rubber *= smoothstep(.65,1.25,lateral)*(1.0-smoothstep(UV2.y-1.0,UV2.y-.25,lateral));
    }
    ALBEDO = asphalt*(1.0-rubber_strength*rubber);
    ROUGHNESS = mix(.96, .67, rubber);
    SPECULAR = mix(.14, .26, rubber);
}
