"""Extract the official 13-round box scores; requires pypdf, PDF path argument.

Output is factual evidence, not an automatic conversion of finishes into speed.
"""
import json
import re
import sys
from pathlib import Path
from pypdf import PdfReader

TRACKS = ['phoenix', 'homestead', 'atlanta', 'indianapolis', 'texas',
          'pikes_peak', 'richmond', 'kansas', 'nashville', 'kentucky',
          'gateway', 'chicagoland', 'texas']


def extract(path):
    events = []
    for index, page in enumerate(PdfReader(path).pages):
        text = page.extract_text(extraction_mode='layout', layout_mode_strip_rotated=False)
        # The final page is rotated and its layout extraction collapses columns.
        if index == 12:
            text = page.extract_text().replace('67 3 Al', '6 7 3 Al').replace('71 2 8 8 Airton', '7 12 88 Airton')
        rows = []
        for line in text.splitlines():
            match = re.match(r'\s*(\d+)\s+(\d+)\s+(\d+)\s+(?:[RW]\s+)?(.+?)\s+([DG]/[OI]/F)\s*(\d+)\s+(.+?)\s+(\d+)\s+', line)
            if not match:
                continue
            finish, start, number, description, _, laps, status, _ = match.groups()
            # Names are resolved against roster aliases during calibration;
            # preserve the name/sponsor text rather than silently guessing.
            rows.append(dict(finish=int(finish), start=int(start), number=number,
                             description=description.strip(), laps=int(laps), status=status.strip()))
        assert len(rows) >= 20, (index, len(rows))
        assert sorted(row['finish'] for row in rows) == list(range(1, len(rows)+1)), index
        # Both columns of lap-leader intervals are collected. The summary and
        # caution columns contain no '#car Driver' intervals of this form.
        leaders = {}
        columns = next(line for line in text.splitlines() if 'Times' in line and 'Total' in line and 'Laps' in line)
        cutoff = columns.rfind('Laps')
        section = text.split('Lap Leaders:')[-1]
        for line in section.splitlines():
            line = line[:cutoff] if index != 12 else re.split(r'\s\d+-\d+\s+#\d+\s+\w+,', line)[0]
            for match in re.finditer(r'(?:^|\s)(\d+)(?:-(\d+))?\s+#(\d+)\s+[A-Za-z]', line):
                first, last, number = match.groups()
                leaders[number] = leaders.get(number, 0) + int(last or first)-int(first)+1
        scheduled = rows[0]['laps']
        if index == 12:
            # Manually transcribed lap-leader summary on the rotated finale;
            # plain text interleaves its caution and interval columns.
            leaders = {'4': 115, '24': 31, '8': 22, '2': 18, '21': 13, '91': 1}
        assert sum(leaders.values()) == scheduled, (index, leaders, scheduled)
        for row in rows:
            row['led'] = leaders.get(row['number'], 0)
        events.append(dict(round=index+1, track=TRACKS[index], scheduled_laps=scheduled, entries=rows))
    return dict(source='https://doctorindy.com/wp-content/uploads/2026/04/2001_IRL_OfficialBoxScores.pdf', events=events)


if __name__ == '__main__':
    result = extract(sys.argv[1])
    destination = Path('content/rosters/irl_2001/season_evidence.json')
    destination.write_text(json.dumps(result, indent=2)+'\n', encoding='utf-8')
    print([(e['round'], len(e['entries']), sum(r['led'] for r in e['entries'])) for e in result['events']])
