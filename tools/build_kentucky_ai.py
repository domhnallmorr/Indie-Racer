"""Build Kentucky AI from the retained NR2003 racing lines and road geometry.

Use --lp-dir to import the original lines. Later builds reuse the cached laterals.
"""
import argparse
from pathlib import Path

from build_kentucky_pits import PACKAGE, REFERENCE_LATERAL
from build_nr2003_oval_ai import build as build_oval_ai


def build(lp_dir=None):
    corners = [('turns_1_2', 370, 1020), ('turns_3_4', 1470, 2110)]
    build_oval_ai(PACKAGE, 'Kentucky', 'kentucky_js.dat', REFERENCE_LATERAL, corners, lp_dir,
                  driver_pace_spread=2.0)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--lp-dir', type=Path)
    build(parser.parse_args().lp_dir)
