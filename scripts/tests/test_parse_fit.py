import sys
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import parse_fit


def message(name, values):
    return SimpleNamespace(name=name, fields=[SimpleNamespace(name=k, value=v) for k, v in values.items()])


def parse_records(records, **session):
    messages = [message('session', {'sport': 'cycling', **session})] + [message('record', r) for r in records]
    with patch.object(parse_fit.fitparse, 'FitFile') as fit, patch.object(parse_fit, 'get_hr_zone_boundaries', return_value=[140, 152, 164, 176]):
        fit.return_value.get_messages.return_value = messages
        return parse_fit.parse_fit('fixture.fit')


class ParseFitTests(unittest.TestCase):
    def test_ascent_uses_device_total_including_zero(self):
        records = [{'altitude': h} for h in [0, 10, 0, 10]]
        self.assertEqual(parse_records(records, total_ascent=42)['elev_gain_m'], 42)
        self.assertEqual(parse_records(records, total_ascent=0)['elev_gain_m'], 0)
        self.assertEqual(parse_records([{}], total_ascent=42)['elev_gain_m'], 42)

    def test_ascent_fallback_sums_each_climb_and_preserves_zero_altitude(self):
        records = [{'enhanced_altitude': h, 'altitude': 99} for h in [0, 10, 0, 10]]
        result = parse_records(records)
        self.assertEqual(result['elev_gain_m'], 20)
        self.assertEqual(result['min_alt_m'], 0)

    def test_sampling_preserves_endpoints_and_never_exceeds_500(self):
        records = [{'position_lat': i, 'position_long': 1} for i in range(999)]
        result = parse_records(records)
        points = result['track_points']
        self.assertEqual(len(points), 500)
        self.assertEqual(points[0][0], 0)
        self.assertEqual(points[-1][0], round(parse_fit.semicircles_to_deg(998), 6))
        self.assertEqual(result['end_lat'], round(parse_fit.semicircles_to_deg(998), 4))

    def test_missing_cadence_stays_missing_and_zero_is_recorded(self):
        records = [{'position_lat': 1, 'position_long': 1, 'cadence': c} for c in [None, 0, 80]]
        result = parse_records(records)
        self.assertEqual([p[5] for p in result['track_points']], [None, 0, 80])
        self.assertTrue(result['has_cadence'])

    def test_zero_enhanced_speed_does_not_fall_back_to_legacy_speed(self):
        result = parse_records([{'position_lat': 0, 'position_long': 1, 'enhanced_speed': 0, 'speed': 10}])
        self.assertEqual(result['track_points'][0][2], 0)


if __name__ == '__main__':
    unittest.main()
