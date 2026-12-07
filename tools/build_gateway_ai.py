"""Build Gateway AI from the retained NR2003 racing lines and road geometry.

Use --lp-dir to import the original lines. Later builds reuse the cached laterals.
"""
import argparse
from pathlib import Path

from build_gateway_pits import GAME_INNER, PACKAGE, Layout, read
from build_nr2003_oval_ai import build as build_oval_ai


def build(lp_dir=None):
    layout = Layout(read('pit_source.json'), read('geometry.json'), read('ai/reference_paths.json'))

    def reference_lateral(s):
        return layout.inner_edge(s)-GAME_INNER

    corners = [('turns_1_2', 255, 725), ('turns_3_4', 1180, 1800)]
    build_oval_ai(PACKAGE, 'Gateway', 'gateway_js.dat', reference_lateral, corners, lp_dir)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--lp-dir', type=Path)
    build(parser.parse_args().lp_dir)
