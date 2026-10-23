"""Read-only static architecture evidence for the identified ICR2 DOS build.

Never launches the executable. Requires the existing Capstone installation used
by analyse_icr2_suspension.py. Output contains observations, not recovered source.
"""
from pathlib import Path
import argparse
import hashlib
import json
import struct
import sys
from collections import Counter

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tmp/icr2_analysis/vendor"))
from capstone import Cs, CS_ARCH_X86, CS_MODE_32
from icr2_track import Track, dat_member, UNIT

EXPECTED_HASH = "83ccee7341b31ce2fdebfb453dfaaf443c1e80687693e6ba4b71a71dd8256267"


def inspect(executable):
    binary = executable.read_bytes()
    digest = hashlib.sha256(binary).hexdigest()
    if digest != EXPECTED_HASH:
        raise ValueError("Unrecognised executable; these addresses are build-specific")
    mz = 0x26654
    header = mz + struct.unpack_from("<I", binary, mz + 0x3C)[0]
    if binary[header:header + 4] != b"LE\0\0":
        raise ValueError("Expected LE application")
    u32 = lambda offset: struct.unpack_from("<I", binary, header + offset)[0]
    objects = [struct.unpack_from("<6I", binary, header + u32(0x40) + i * 24)
               for i in range(u32(0x44))]
    pages = mz + u32(0x80)
    code_start = pages + (objects[0][3] - 1) * u32(0x28)
    data_start = pages + (objects[1][3] - 1) * u32(0x28)
    if (code_start, data_start, objects[0][1]) != (0x67454, 0xF1454, 0x10000):
        raise ValueError("Unexpected code/data layout")
    decoder = Cs(CS_ARCH_X86, CS_MODE_32)
    regions = {
        "lp_allocation_and_read": (0x45FF8, 0x460A2),
        "nine_lp_table_loader": (0x46158, 0x46220),
        "lp_component_0_sampler": (0x46484, 0x464CD),
        "lp_component_1_sampler": (0x464D0, 0x46519),
        "lp_component_2_sampler": (0x4651C, 0x46565),
        "panic_boundary_comparison": (0x46568, 0x465AF),
        "trk_header_and_elevation_allocation": (0x59A6C, 0x59BD8),
    }
    traces = {}
    for name, (start, end) in regions.items():
        offset = code_start + start - objects[0][1]
        decoded = list(decoder.disasm(binary[offset:offset + end - start], start))
        if not decoded or decoded[-1].address + decoded[-1].size != end:
            raise ValueError(f"Incomplete disassembly: {name}")
        traces[name] = [f"{i.address:08x} {i.mnemonic} {i.op_str}" for i in decoded]
    names = []
    for offset in [0x368C, 0x3694, 0x36A0, 0x36AC, 0x36B4,
                   0x36BC, 0x36C8, 0x36D4, 0x36E0]:
        names.append(binary[data_start + offset:data_start + offset + 24]
                     .split(b"\0")[0].decode("ascii"))
    tracks = []
    for folder, stem in [("MICHIGAN", "michigan"), ("ims2000", "ims2000")]:
        directory = executable.parent / "TRACKS" / folder
        archive = directory / (stem + ".dat")
        if not archive.exists():
            continue
        raw_archive = archive.read_bytes()
        track = Track(dat_member(raw_archive, stem + ".trk"))
        tables = []
        for name in names:
            path = directory / name
            raw = path.read_bytes()
            count = struct.unpack_from("<I", raw)[0]
            if len(raw) != 4 + count * 12:
                raise ValueError(f"Unexpected LP size: {path}")
            tables.append(dict(name=name, records=count, bytes=len(raw),
                               sha256=hashlib.sha256(raw).hexdigest()))
        tracks.append(dict(directory=str(directory),
                           archive_sha256=hashlib.sha256(raw_archive).hexdigest(),
                           length_m=track.length * UNIT, sections=len(track.sections),
                           section_types=dict(Counter(s[0] for s in track.sections)),
                           lateral_elevation_rows=len(track.dlats), lp_tables=tables))
    if hashlib.sha256(executable.read_bytes()).hexdigest() != digest:
        raise RuntimeError("Executable changed during inspection")
    return dict(source=str(executable.resolve()), sha256=digest,
                method="Static file reads and selected x86 disassembly; no execution",
                code_file_offset=hex(code_start), data_file_offset=hex(data_start),
                lp_names=names, traces=traces, accompanying_tracks=tracks,
                limitations=["No complete AI, road contact, or collision solver recovered",
                             "Simulation frequency and scheduler remain unknown",
                             "Adjacent-record sampler input scaling is not fully traced",
                             "ims2000 is installed custom content, not evidence of a stock track"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    args = parser.parse_args()
    report = inspect(args.executable)
    destination = ROOT / "tmp/icr2_analysis/architecture_trace.json"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(f"Saved {destination}")
    print("LP tables:", ", ".join(report["lp_names"]))
    for track in report["accompanying_tracks"]:
        print(Path(track["directory"]).name, track["sections"], "sections;",
              track["lp_tables"][0]["records"], "records per LP table")
