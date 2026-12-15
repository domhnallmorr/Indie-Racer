#include "res://content/tracks/kansas/surface_detail.gdshaderinc"

// Each contact starts hard, skips across the paint, then trails off.
// Whole cells around the lap keep a clean join at the finish stripe.
float tyre_rub(float station, vec2 wall, float turn, float grain, vec2 footprint) {
 float height = wall.y;
 float cell = floor(station);
 // Keep one contact from each pair without stretching the surviving streaks.
 float pick = step(.5,surface_hash(vec2(floor(cell*.5),17.3)));
 if (mod(cell,2.) != pick) return 0.;
 vec3 seed = vec3(surface_hash(vec2(cell,3.7)),surface_hash(vec2(cell,8.2)),surface_hash(vec2(cell,1.3)));
 float centre = .5 + (seed.x-.5)*.28;
 float along = (fract(station)-centre)/mix(.09,.35,seed.y);
 float impact = smoothstep(-1.,-.80,along)*(1.-smoothstep(-.4,1.,along));
 float strength = mix(.55,1.08,turn)*mix(.5,1.,seed.z);
 // A slick can brush the wall above and below hub height as the car loads up.
 float drift = (seed.x-.5)*.23*along + .05*sin(along*4.+cell);
 float y = height - (.29+.21*seed.z+drift);
 float edge = (surface_noise(vec2(wall.x*2.7,height*14.))-.5)*.075 + (grain-.62)*.1;
 float band = abs(y)+edge;
 float smear = 1.-smoothstep(.05,.19+footprint.y,band);
 float stripe = 1.-smoothstep(.008,.04+footprint.y,abs(y-.065+edge*.4));
 float skip = surface_noise(vec2(wall.x*1.3,cell));
 float threads = surface_noise(vec2(wall.x*1.7,y*85.));
 threads = mix(threads,.5,smoothstep(.004,.024,footprint.y));
 float bite = (1.-smoothstep(.012,.065+footprint.y,abs(y+edge-.018)))
              * (1.-smoothstep(.05,.46,abs(along+.58)));
 float deposit = smear*(.17+.86*threads) + .44*stripe + .52*bite;
 return impact*strength*deposit*(.22+.94*smoothstep(.15,.83,skip));
}

// Whole cells preserve the same contact density on short and long ovals.
uniform vec2 contact_cells = vec2(118.,193.);
float wall_rubber(vec2 wall, vec2 profile, float grain) {
 vec2 footprint = fwidth(wall);
 if (profile.y < .5) return 0.;
 float turn = profile.y-1.;
 float scrape = tyre_rub(profile.x*contact_cells.x,wall,turn,grain,footprint);
 float old = tyre_rub(profile.x*contact_cells.y,wall-vec2(0.,.13),turn,grain,footprint);
 return clamp((scrape+.62*old)*(1.-smoothstep(.35,2.,footprint.x)),0.,.95);
}
