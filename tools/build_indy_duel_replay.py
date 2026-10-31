"""Build an offline, embeddable replay from record_indy_duel.gd's real trace."""
import argparse
import json
import math
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--baseline", type=Path, help="Include a synchronized original/forecast comparison")
    parser.add_argument("--before-label", help="Label for the baseline experiment")
    parser.add_argument("--after-label", help="Label for the current experiment")
    args = parser.parse_args()
    data = json.loads(args.trace.read_text(encoding="utf-8"))
    assert data["schema"] == 1 and data["summary"]["finished"], "Incomplete experiment"
    car_count = len(data["drivers"])
    assert car_count in (2, 3) and len(data["frames"]) > 1
    previous_time = -1
    previous_progress = [-math.inf] * car_count
    for time, cars in data["frames"]:
        assert time > previous_time and len(cars) == car_count
        for i, car in enumerate(cars):
            assert len(car) == len(data["columns"])
            assert all(math.isfinite(v) for v in car if isinstance(v, (int, float)))
            assert car[0] >= previous_progress[i] - .01, "Progress reversed or seam jumped"
            previous_progress[i] = car[0]
        previous_time = time
    # Legacy Indy telemetry measures outwards from inner corridor boundary + 8 m.
    # Keep that coordinate intact and draw the actual, varying corridor width.
    widths = [math.hypot(p[2] - p[0], p[3] - p[1]) / 2 for p in data["track"]]
    data["half_width_m"] = max(8, math.ceil(max(widths) * 2 - 8))
    assert all(len(p) == 5 for p in data["track"]), "Rerun recorder to include corridor distances"
    if args.baseline:
        baseline = json.loads(args.baseline.read_text(encoding="utf-8"))
        assert baseline["summary"]["finished"] and baseline["drivers"] == data["drivers"]
        assert baseline["seed"] == data["seed"] and baseline["laps"] == data["laps"]
        data["comparison_labels"] = {
            "after": args.after_label or ("Coordinated tow and passing" if data.get("tow_run_enabled") else "With passing forecast"),
            "before": args.before_label or ("Previous passing forecast" if baseline.get("attack_forecast_enabled") else "Original behaviour"),
        }
        for run in [data, baseline]:
            # Retain all decision transitions; 5 Hz positions keep both runs
            # comfortably inside the inline limit. Full traces remain 10 Hz.
            final = run["frames"][-1]
            run["frames"] = run["frames"][::2]
            if run["frames"][-1] != final:
                run["frames"].append(final)
            run["sample_hz"] = 5
            run["half_width_m"] = data["half_width_m"]
        data["baseline"] = baseline
    source = Path(__file__).with_name("indy_duel_replay.html").read_text(encoding="utf-8")
    assert source.count("__DUEL_DATA__") == 1
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")
    result = source.replace("__DUEL_DATA__", payload)
    assert len(result.encode("utf-8")) < 1_000_000, "Inline replay exceeds 1 MB"
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(result, encoding="utf-8")
    print(f"Built {args.output}: {len(data['frames'])} frames, {len(data['events'])} decisions, {len(result.encode('utf-8')):,} bytes")


if __name__ == "__main__":
    main()
