"""Rebuild the 2001 field from researched season estimates; --check verifies without writes."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'https://doctorindy.com/wp-content/uploads/2026/04/2001Indy500TimingScoringReports.pdf'
# Four-lap averages, not grid order: later qualifiers started behind day one.
QUALIFYING_MPH = {
    'Sharpe': 226.037, 'GregRay': 225.194, 'RobbyGordon': 224.994,
    'Dismore': 224.964, 'Beechler': 224.449, 'DeFerran': 224.406,
    'Luyendyk': 224.257, 'Stewart': 224.248, 'JeffWard': 224.222,
    'Buhl': 224.213, 'Junqueira': 224.208, 'Lazier': 224.190,
    'Castroneves': 224.142, 'Salazar': 223.740, 'Vasser': 223.455,
    'MichaelAndretti': 223.441, 'Hornish': 223.333, 'Schroeder': 222.786,
    'McGehee': 222.607, 'Fisher': 222.548, 'Calkins': 222.467,
    'Dare': 222.236, 'Cheever': 222.152, 'JaquesLazier': 222.145,
    'Herb': 222.015, 'Hamilton': 221.696, 'Witherill': 221.621,
    'Unser': 221.615, 'Boat': 221.528, 'Hattori': 221.467,
    'Giaffone': 221.100, 'Andre': 220.985,
}
# Authored fractional lap-time gaps in basis points (100 bp = 1%).
# race gap, qualifying gap, consistency centre. These are gameplay estimates
# informed by season_evidence.json, not measured historical lap-time deficits.
CALIBRATION = {
    'Hornish': (0, 12, 94), 'Lazier': (5, 30, 86),
    'Sharpe': (25, 4, 88), 'GregRay': (32, 0, 82),
    'Cheever': (40, 35, 85), 'JaquesLazier': (45, 18, 84),
    'Buhl': (55, 42, 85), 'Giaffone': (65, 65, 90),
    'Salazar': (70, 78, 89), 'Boat': (75, 85, 90),
    'Dismore': (72, 28, 84), 'JeffWard': (85, 38, 85),
    'Unser': (90, 105, 87), 'Beechler': (100, 85, 83),
    'Fisher': (112, 105, 80), 'Dare': (115, 115, 85),
    'Calkins': (125, 130, 88), 'McGehee': (135, 140, 84),
    'Hattori': (155, 160, 83), 'Andre': (175, 180, 80),
    'Castroneves': (12, 20, 89), 'DeFerran': (15, 15, 92),
    'MichaelAndretti': (38, 65, 88), 'Vasser': (65, 70, 87),
    'Stewart': (68, 55, 86), 'Junqueira': (75, 65, 83),
    'Luyendyk': (100, 55, 85), 'RobbyGordon': (85, 40, 82),
    'Hamilton': (165, 160, 82), 'Schroeder': (180, 170, 80),
    'Herb': (195, 195, 78), 'Witherill': (205, 200, 78),
}
# Explicit affinities only where 2001 IRL evidence exists. Mile Oval represents
# short-oval evidence pooled from Phoenix, PPIR, Richmond, Nashville, Gateway.
TRACK_OFFSETS = {
    'Hornish': {'mile_oval': -.0005, 'indianapolis': .0015},
    'Lazier': {'mile_oval': -.0010, 'indianapolis': .0015},
    'Sharpe': {'texas': -.0010, 'indianapolis': -.0005},
    'GregRay': {'indianapolis': -.0015, 'texas': .0005},
    'Cheever': {'texas': -.0005}, 'JaquesLazier': {'texas': -.0005},
    'Buhl': {'texas': -.0010}, 'Dismore': {'indianapolis': -.0010},
    'Castroneves': {'indianapolis': -.0020},
    'DeFerran': {'indianapolis': -.0018},
    'MichaelAndretti': {'indianapolis': -.0010},
    'Stewart': {'indianapolis': -.0005},
    'RobbyGordon': {'indianapolis': -.0010},
}
ALIASES = {
    'Hornish': 'Sam Hornish Jr.', 'Lazier': 'Buddy Lazier', 'Sharpe': 'Scott Sharp',
    'GregRay': 'Greg Ray', 'Cheever': 'Eddie Cheever Jr.', 'JaquesLazier': 'Jaques Lazier',
    'Buhl': 'Robbie Buhl', 'Giaffone': 'Felipe Giaffone', 'Salazar': 'Eliseo Salazar',
    'Boat': 'Billy Boat', 'Dismore': 'Mark Dismore', 'JeffWard': 'Jeff Ward',
    'Unser': 'Al Unser Jr.', 'Beechler': 'Donnie Beechler', 'Fisher': 'Sarah Fisher',
    'Dare': 'Airton Dar', 'Calkins': 'Buzz Calkins', 'McGehee': 'Robby McGehee',
    'Hattori': 'Shigeaki Hattori', 'Andre': 'Didier Andr', 'Castroneves': 'Helio Castroneves',
    'DeFerran': 'Gil de Ferran', 'MichaelAndretti': 'Michael Andretti', 'Vasser': 'Jimmy Vasser',
    'Stewart': 'Tony Stewart', 'Junqueira': 'Bruno Junqueira', 'Luyendyk': 'Arie Luyendyk',
    'RobbyGordon': 'Robby Gordon', 'Hamilton': 'Davey Hamilton', 'Schroeder': 'Jeret Schroeder',
    'Herb': 'Jon Herb', 'Witherill': 'Cory Witherill',
}
RATIONALE = {
    'Hornish': 'Season champion; ten podiums, three wins; strongest repeatable race baseline.',
    'Lazier': 'Four wins; close to Hornish on race pace, more variable weekend form.',
    'Sharpe': 'Third in points, one win and three poles; leading qualifier and race contender.',
    'GregRay': 'Four poles and a win; substantial leading mileage despite retirements; qualifying specialist.',
    'Castroneves': 'Indy winner; limited IRL sample, fourth in CART with three wins; competitive guest prior.',
    'DeFerran': 'Indy runner-up; limited IRL sample, CART champion; competitive guest prior.',
    'JaquesLazier': 'Chicagoland winner and two poles; recognise late-season Menard pace despite partial season.',
    'RobbyGordon': 'Led 22 laps at Indy; running finish alone understates competitiveness; limited sample.',
    'Dismore': 'Led 29 Indy laps; qualifying and leading evidence retained despite low season points.',
}
CART_SOURCE = 'https://speedcenter.com/archive/races01/01standings.html'


def compact(value):
    return ''.join(c.lower() for c in value if c.isascii() and c.isalnum())


def evidence_for(driver_id, evidence):
    races = []
    for event in evidence['events']:
        matches = [r for r in event['entries'] if compact(r['description']).startswith(compact(ALIASES[driver_id]))]
        assert len(matches) <= 1, driver_id
        if matches:
            row = matches[0]
            if compact(row['status']) == 'didnotstart':
                continue
            races.append(dict(round=event['round'], track=event['track'], start=row['start'],
                              finish=row['finish'], status=row['status'], led=row['led']))
    assert races, driver_id
    return dict(starts=len(races), wins=sum(r['finish'] == 1 for r in races),
                poles=sum(r['start'] == 1 for r in races), laps_led=sum(r['led'] for r in races),
                mean_start=round(sum(r['start'] for r in races)/len(races), 3),
                running_finishes=[r['finish'] for r in races if compact(r['status']) == 'running'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    path = ROOT / 'content/rosters/irl_2001/manifest.json'
    roster = json.loads(path.read_text(encoding='utf-8'))
    original = json.loads(json.dumps(roster))
    evidence = json.loads((path.parent/'season_evidence.json').read_text(encoding='utf-8'))
    assert len(evidence['events']) == 13
    assert {e['id'] for e in roster['entries']} == set(CALIBRATION) == set(QUALIFYING_MPH)
    # Preserve the previous field mean, avoiding a hidden overall difficulty change.
    old_total = sum(21.2 * 223.333 / speed for speed in QUALIFYING_MPH.values())
    anchor = old_total / sum(1+row[0]/10000 for row in CALIBRATION.values())
    roster['pace_calibration'] = dict(source=evidence['source'], supplementary_source=CART_SOURCE,
        event='2001 IRL season, all 13 rounds', anchor_target_s=round(anchor, 9),
        method='Authored season race gaps; separate qualifying gaps; preserve previous field mean.',
        notes='Results, running finishes, starts and laps led inform estimates. Retirements do not directly penalise speed. Limited-start guests use conservative competitive priors and Indy evidence. Grid order is not qualifying speed, particularly at Indy. Track affinities are estimates, not measured deficits.')
    roster['rating_calibration'] = dict(basis='season_gameplay_estimate',
        notes='Consistency authored independently of qualifying. Other ratings remain modest supporting estimates; not measured driver skills.')
    for entry in roster['entries']:
        identity = entry['id']
        race, qualifying, consistency = CALIBRATION[identity]
        entry['icr2_lap_s'] = round(anchor*(1+race/10000), 6)
        entry['icr2_performance'] = dict(weekend_range=.004, stint_trend_range=.003,
            tyre_curve_range=.0055,
            qualifying_offset=round((1+qualifying/10000)/(1+race/10000)-1, 9),
            track_offsets=TRACK_OFFSETS.get(identity, {}))
        centre = round(94-12*race/205)
        entry['ratings'] = dict(cornering=[centre-2, centre+2], braking=[centre-4, centre+2],
                               throttle=[centre-1, centre+3], consistency=[consistency-3, consistency+3])
        entry['pace_reference'] = dict(source=evidence['source'], basis='authored_season_estimate',
            race_gap_bp=race, qualifying_gap_bp=qualifying,
            rationale=RATIONALE.get(identity, 'Season starts, running finishes and leading evidence; conservative estimate for limited samples.'),
            season=evidence_for(identity, evidence), indy_qualifying_speed_mph=QUALIFYING_MPH[identity])
        print(f"{identity:18} race +{race:3d} bp, qualifying +{qualifying:3d} bp, {entry['icr2_lap_s']:.6f} s")
    if args.check:
        assert roster == original, 'Roster differs from generated calibration'
    else:
        path.write_text(json.dumps(roster, indent=2)+'\n', encoding='utf-8')


if __name__ == '__main__':
    main()
