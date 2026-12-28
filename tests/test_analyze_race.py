"""Run python -m unittest discover -s tests -p test_analyze_race.py."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("analyze_race", Path(__file__).resolve().parents[1] / "tools/analyze_race.py")
ar = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ar)

META = {"length_m": 1000, "start_s_m": 0, "finish_s_m": -1, "checkpoints_m": [100, 500, 900]}


def row(t, s, *, lap=0, cp=0, y=0, x=0, reset=0, finished=False):
    return dict(time_s=t, interval_s=0 if t==0 else 0.1, station_m=s, laps_completed=lap,
                next_checkpoint=cp, position_x=x, position_y=y, position_z=0,
                resets=reset, finished=finished, speed_mps=40, min_speed_mps=35)


class MetricsTests(unittest.TestCase):
    def test_seam_and_clamp(self):
        self.assertEqual(ar.progress(row(0, 990), META), -10)
        self.assertEqual(ar.progress(row(1, 10, lap=1), META), 1010)
        self.assertEqual(ar.progress(row(1, 450), META), 180)
        self.assertEqual(ar.progress(dict(row(1, 450), validated_progress_m=123), META), 123)

    def test_proximity_excludes_other_lap_and_height(self):
        a = row(6, 150, cp=1)
        b = row(6, 155, cp=1, y=15)
        c = row(6, 155, cp=1, lap=1)
        out = ar.proximity({"P1":[a],"AI01":[b],"AI02":[c]}, META)
        self.assertAlmostEqual(out["P1"]["physical_within_20m_s"], 0.1)
        self.assertEqual(out["P1"]["racing_within_100m_s"], 0)

    def test_missing_peers_not_extrapolated(self):
        a = [row(6, 150, cp=1), row(6.1, 154, cp=1)]
        b = [row(6, 155, cp=1)]
        out = ar.proximity({"P1":a,"AI01":b}, META)
        self.assertAlmostEqual(out["P1"]["observed_s"], 0.1)
        self.assertAlmostEqual(out["P1"]["racing_within_20m_s"], 0.1)

    def test_sector_reset_not_valid(self):
        rows = [row(1, 90),row(1.1, 101),row(1.2, 110,reset=1),row(1.3, 200,reset=1)]
        self.assertIsNone(ar.sector(rows, 100, 200, META))
        rows = [row(1, 90),row(1.1, 101),row(1.2, 110),row(1.3, 200)]
        self.assertEqual(ar.sector(rows, 100, 200, META)["exit_kmh"], 144)

    def test_old_schema_missing_metrics(self):
        rows = [dict(row(0, 0), side_count=0, side_spent=0, hybrid_sustain_spent=0, boost_spent=0, armor_boost_spent=0),
                dict(row(1, 30), side_count=2, side_spent=3, hybrid_sustain_spent=1, boost_spent=4, armor_boost_spent=1)]
        m = ar.resource_metrics(rows)
        self.assertEqual(m["hybrid_ignition_fraction"], 0.75)
        self.assertEqual(m["energy_propulsion_cost"], 3)
        self.assertIsNone(m["drift_initiations"])

    def test_lap_events_require_observed_transition(self):
        events = [dict(type="progress", racer="P1", laps_completed=lap, time_s=t)
                  for lap, t in [(0, 0), (1, 30), (1, 31), (3, 90)]]
        self.assertEqual(ar.lap_events({"events": events})["P1"], {1: 30})

    def test_event_gate_jumps_not_invented(self):
        def event(t, cp, reset=0):
            return dict(type="progress", racer="P1", time_s=t, laps_completed=0, next_checkpoint=cp, resets=reset)
        e = ar.events_by_gate({"events":[event(0,0),event(1,1),event(2,3),event(3,4,1)]})
        self.assertEqual(list(e["P1"]), [(0,1)])


if __name__ == "__main__":
    unittest.main()
