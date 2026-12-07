shader_type spatial;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D worn_paths : filter_linear_mipmap, repeat_disable;
uniform bool show_worn_paths = false;
varying vec2 ground_position;

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}

void vertex() { ground_position = VERTEX.xz; }
void fragment() {
    // Match turf scale across the ground plane and all narrow grass strips.
    vec2 tile_position = ground_position/3.0;
    vec2 mirrored = mod(floor(tile_position),2.0);
    // Mirror adjacent tiles: the atlas turf is not itself seamless.
    vec2 tile = mix(fract(tile_position),1.0-fract(tile_position),mirrored);
    vec2 uv = vec2(mix(.006,.994,tile.x)/3.0,mix(.003,.997,tile.y));
    vec2 continuous_uv = ground_position/3.0*vec2(.988/3.0,.994);
    vec2 dx = dFdx(continuous_uv)*(1.0-2.0*mirrored);
    vec2 dy = dFdy(continuous_uv)*(1.0-2.0*mirrored);
    dx *= min(1.0,.0015/max(length(dx),.000001));
    dy *= min(1.0,.0015/max(length(dy),.000001));
    vec3 detail = textureGrad(atlas,uv,dx,dy).rgb;
    // Average within the turf region before neighbouring atlas materials bleed.
    vec3 distant = (textureLod(atlas,vec2(.0833,.25),6.0).rgb
        +textureLod(atlas,vec2(.25,.25),6.0).rgb
        +textureLod(atlas,vec2(.0833,.75),6.0).rgb
        +textureLod(atlas,vec2(.25,.75),6.0).rgb)*.25;
    float footprint = max(length(dFdx(ground_position)),length(dFdy(ground_position)));
    vec3 turf = mix(detail,distant,smoothstep(.025,.25,footprint));
    float broad = noise(ground_position*.065)*.65+noise(ground_position*.19)*.35;
    ALBEDO = turf*vec3(.78,.95,.84)*(.95+.14*broad);
    if (show_worn_paths) {
        vec2 edge_variation = vec2(noise(ground_position*1.7),noise(ground_position*2.1+31.0))-.5;
        float wear = texture(worn_paths,UV2+edge_variation*vec2(.0005,.0075)).r;
        float patchiness = noise(ground_position*3.1)*.52+noise(ground_position*11.0)*.48;
        vec3 earth = vec3(.32,.23,.135)*(.78+.36*patchiness+.20*broad);
        ALBEDO = mix(ALBEDO,earth,wear*(.69+.26*patchiness));
    }
    ROUGHNESS = 1.0;
    SPECULAR = .08;
}
