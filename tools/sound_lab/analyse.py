"""Read the source archive, write only to builds/sound_lab. Requires NumPy."""
import csv
import hashlib
import json
from pathlib import Path
import re
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "audio/engine"
OUT = ROOT / "builds/sound_lab"
GAME = ROOT / "content/vehicles/open_wheel/audio"


def db(x):
    return round(float(20*np.log10(max(1e-6, x))), 2)


def read(path):
    with wave.open(str(path), "rb") as f:
        rate, channels = f.getframerate(), f.getnchannels()
        if f.getsampwidth() != 2:
            raise ValueError(f"{path} requires a 16-bit PCM conversion")
        raw = f.readframes(f.getnframes())
    pcm = np.frombuffer(raw, "<i2").reshape(-1, channels)
    return rate, pcm, hashlib.sha256(raw).hexdigest()


def rms(x):
    return float(np.sqrt(np.mean(x*x)))


def prepare(x, rate, target):
    # Mirror the game's 12 ms smooth overlap, but keep the analysis copies separate.
    n = min(round(rate*.012), len(x)//8)
    y = x[n:].copy()
    t = np.linspace(0, 1, n)
    y[-n:] += (x[:n]-y[-n:])*t*t*(3-2*t)
    y *= min(.22/max(rms(y), 1e-8), .9/max(abs(y).max(), 1e-8), 4)
    with wave.open(str(target), "wb") as w:
        w.setparams((1, 2, rate, 0, "NONE", ""))
        w.writeframes(np.rint(y*32767).astype("<i2").tobytes())
    return rms(y)


def spectrum(x, rate):
    n = min(len(x), rate//2)
    starts = np.linspace(0, len(x)-n, min(64, 1+2*len(x)//n), dtype=int)
    frames = np.stack([x[i:i+n] for i in starts])
    power = abs(np.fft.rfft(frames*np.hanning(n), axis=1))**2
    hz = np.fft.rfftfreq(n, 1/rate)
    p = power.mean(axis=0)
    peaks = np.where((p[1:-1] > p[:-2]) & (p[1:-1] >= p[2:]))[0]+1
    chosen = []
    for i in peaks[np.argsort(-p[peaks])]:
        if hz[i] >= 35 and all(abs(hz[i]-hz[j]) > 12 for j in chosen):
            chosen.append(i)
            if len(chosen) == 6:
                break
    if not chosen:
        raise ValueError("No spectral peaks")
    peak = hz[chosen[0]]
    band = abs(hz-peak) <= max(15, peak*.12)
    track = hz[band][power[:, band].argmax(axis=1)]
    fingerprint = np.histogram(hz, np.geomspace(30, 10000, 121), weights=p)[0]
    fingerprint = np.sqrt(fingerprint/fingerprint.sum())
    values = np.sqrt(np.mean(frames**2, axis=1))
    return dict(peak_hz=round(float(peak), 2),
                peaks_hz_db=" | ".join(f"{hz[i]:.1f} {db(np.sqrt(p[i]/p[chosen[0]]))}" for i in chosen),
                drift_hz=round(float(np.std(track)), 2),
                quiet_frame_db=db(np.percentile(values, 10)),
                flatness_db=db(np.sqrt(np.exp(np.log(p+1e-16).mean())/p.mean()))), fingerprint


def analyse(path, mapping):
    name = path.relative_to(SOURCE).as_posix()
    key = name[:-4].lower().replace("/", "_")
    rate, pcm, digest = read(path)
    mono = pcm.mean(axis=1)/32768
    x = mono-mono.mean()
    spec, fingerprint = spectrum(x, rate)
    engine = key.startswith(("indi_", "indy_", "ext_", "internal_")) and "start" not in key
    base = mapping.get(key)
    # A strong twice-per-revolution order occurs in the mapped V8 loops.
    # Check the whole harmonic series to avoid choosing the loudest overtone.
    orders = {}
    if engine:
        mag = abs(np.fft.rfft(x*np.hanning(len(x))))
        hz = np.fft.rfftfreq(len(x), 1/rate)
        for f in np.arange(70, 401, .5):
            idx = np.searchsorted(hz, f*np.arange(1, 7)).clip(1, len(hz)-2)
            v = np.maximum.reduce([mag[idx+j] for j in (-1, 0, 1)])
            orders[int(30*f)] = float(v @ (1/np.sqrt(np.arange(1, 7))))
    estimate = max(orders, key=orders.get) if orders else None
    prepared = prepare(x, rate, OUT/(key+".wav")) if engine else None
    game_rms = rms(read(GAME/(key+".wav"))[1]/32768.) if base else None
    peak = abs(pcm.astype(float)).max()/32768
    return dict(file=name, key=key, kind="game" if base else "candidate" if engine else "other",
                rate=rate, bits=16, channels=pcm.shape[1], seconds=round(len(x)/rate, 4),
                **spec, mapped_rpm=base, order2_rpm=estimate,
                offset_pct=round(100*(estimate/base-1), 1) if base else None,
                peak_db=db(peak), rms_db=db(rms(x)), crest_db=db(peak)-db(rms(x)),
                dc=round(float(mono.mean()), 6), rail_samples=int(((pcm==-32768)|(pcm==32767)).sum()),
                seam=round(float(abs(x[0]-x[-1])), 6),
                seam_vs_step=round(float(abs(x[0]-x[-1])/max(1e-8,rms(np.diff(x)))), 2),
                loop_rms=prepared, game_rms=game_rms, pcm_sha256=digest), fingerprint


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT/".gdignore").touch()
    bank = (ROOT/"game/vehicle/engine_sound_bank.gd").read_text()
    mapping = {k: int(float(v)) for k, v in re.findall(r'\["(\w+)", [\d.]+, [\d.]+, ([\d.]+)\]', bank)}
    rows, features = zip(*(analyse(p, mapping) for p in sorted(SOURCE.rglob("*")) if p.suffix.lower()==".wav"))
    similarity = np.array(features) @ np.array(features).T
    np.fill_diagonal(similarity, -1)
    for row, scores in zip(rows, similarity):
        scores[[bool(b["loop_rms"]) != bool(row["loop_rms"]) for b in rows]] = -1
        closest = rows[scores.argmax()]
        correlation = None
        if row["rate"] == closest["rate"] and row["seconds"] == closest["seconds"]:
            x, y = (read(SOURCE/r["file"])[1].mean(axis=1) for r in (row, closest))
            if len(x) == len(y):
                correlation = round(float(np.corrcoef(x, y)[0, 1]), 8)
        row.update(nearest=rows[scores.argmax()]["file"], similarity=round(float(scores.max()), 4),
                   nearest_correlation=correlation,
                   duplicate=" | ".join(b["file"] for b in rows if b is not row and
                                        all(b[k]==row[k] for k in ("rate","channels","pcm_sha256"))))
    assert set(mapping) == {r["key"] for r in rows if r["game_rms"]}
    assert len(set(r["key"] for r in rows)) == len(rows)
    with (OUT/"analysis.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    (OUT/"catalog.json").write_text(json.dumps(rows, indent=2, allow_nan=False))
    print(len(rows), "recordings analysed in", OUT)
    for r in rows:
        if r["loop_rms"]:
            print(r["key"], r["mapped_rpm"], r["order2_rpm"], r["rail_samples"], r["duplicate"])


if __name__ == "__main__":
    main()
