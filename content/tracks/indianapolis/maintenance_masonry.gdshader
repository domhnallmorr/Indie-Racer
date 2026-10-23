shader_type spatial;
uniform vec4 base_colour : source_color;
varying vec3 local_position;
varying vec3 local_normal;
void vertex() { local_position = VERTEX; local_normal = NORMAL; }
void fragment() {
    vec2 p = vec2(abs(local_normal.x)>abs(local_normal.z) ? local_position.z : local_position.x,local_position.y);
    vec2 grid = p/vec2(.4,.2);
    grid.x += mod(floor(grid.y),2.0)*.5;
    vec2 edge = min(fract(grid),1.0-fract(grid));
    vec2 aa = max(fwidth(grid),vec2(.001));
    vec2 fill = smoothstep(vec2(.015)-aa,vec2(.015)+aa,edge);
    float variation = fract(sin(dot(floor(grid),vec2(127.1,311.7)))*43758.5453);
    ALBEDO = base_colour.rgb*(.92+.13*variation)*mix(.82,1.0,fill.x*fill.y);
    ROUGHNESS = .95;
}
