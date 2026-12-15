"""Frontstretch geometry and traffic parameters for double-apex ovals."""
import math


def shape_quad_oval(corridor, lap, *, imported=False):
    """Round both frontstretch bends in plan view, then restore road height."""
    low, high = corridor['inner'], corridor['outer']
    count = len(low)-1
    step = lap/count

    def across(i):
        x, z = (high[i][k]-low[i][k] for k in (0, 2))
        width = math.hypot(x, z)
        return x/width, z/width, width

    # Continue the straight tangents beyond the quad-oval so the filter
    # doesn't pull in curvature from Turn 4 or Turn 1.
    end = round(250/step)

    def guide(j, inset):
        i = max(-end, min(end, j))
        x, z, _ = across(i % count)
        along = (j-i)*step
        return (low[i % count][0]+x*(inset-1.7)+z*along,
                low[i % count][2]+z*(inset-1.7)-x*along)

    # A wider triangular window cuts deeper into each apex. Keep the low
    # alternative tighter and reserve a parallel high route for overtaking.
    guides = [('reference_points', 8.25, 155),
              ('inside', 3.9, 75), ('outside', 12.35, 138)]
    if imported:
        # Texas already has a measured double apex. Filter its three LP
        # grooves directly and fade back into the banked turns.
        guides = [(key, None, 60) for key in ("reference_points", "inside", "outside")]
    extent = 345
    for key, inset, radius in guides:
        path = corridor[key]
        span = round(radius/step)
        limit = round(extent/step)
        points = {j: (path[j % count][::2] if imported else guide(j, inset)) for j in range(-limit-span, limit+span+1)}
        for j in range(-limit, limit+1):
            i = j % count
            x, z, width = across(i)
            offset = sum((span-abs(d))*((points[j+d][0]-low[i][0])*x +
                                        (points[j+d][1]-low[i][2])*z)
                         for d in range(1-span, span))/span**2
            if imported:
                # The imported outside route reaches the outer limit after
                # apex two. Move the pair in together, leaving tracking room.
                bias = .5 + .5*math.cos(math.pi*min(1, abs(j*step-235)/165))
                if key == 'outside':
                    offset -= 1.15*bias
                elif key == 'reference_points':
                    offset -= .55+1.35*bias
                else:
                    offset = max(.5, offset-.7*bias)
            offset = max(0, min(width, offset))
            t = max(0, min(1, (extent-abs(j)*step)/110))
            blend = t*t*(3-2*t)
            path[i] = [round(p+blend*(a+(b-a)*offset/width-p), 5)
                       for p, a, b in zip(path[i], low[i], high[i])]
        path[-1] = path[0]

    # The low route converges with RACE. Block new moves into a closing
    # gap, while existing overlaps retain the driver's side-room protection.
    corridor['physical_corridor_width'] = True
    corridor['quad_oval_turn_one'] = 'turns_1_2'
    minimum = 3.15 if imported else 3.4
    corridor['minimum_passing_separation_m'] = minimum
    for i in range(count):
        x, z, width = across(i)
        inside, race, outside = [(p[0]-low[i][0])*x+(p[2]-low[i][2])*z
                                 for p in (corridor[k][i] for k in ('inside','reference_points','outside'))]
        # Texas PASS1 can cross RACE in the banked turns. The runtime
        # checks the available low-line distance before opening a pass.
        if not (0 <= inside and 0 <= race and race+minimum <= outside <= width+.0001
                and outside-inside >= 5 and (imported or inside <= race)):
            raise ValueError(f'Invalid quad-oval passing paths at {i*step:.1f} m')


def quad_oval_tuning(blend, guard, tow, pull_out):
    return dict(passing_speed_factor=1.0, lane_blend_distance_m=blend,
                forecast_pass_commitment=True, collision_guard_gap_m=guard,
                passing_tow_reserve_m=tow, passing_pull_out_max_gap_m=pull_out)
