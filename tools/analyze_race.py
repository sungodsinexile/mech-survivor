#!/usr/bin/env python3
"""Offline comparison of FRAMECROSS race telemetry. Standard library only."""
import argparse
import collections
import json
import math
from pathlib import Path


def ratio(n, d):
    return n / d if n is not None and d is not None and d > 0 else None


def delta(rows, key):
    if not rows or rows[0].get(key) is None or rows[-1].get(key) is None:
        return None
    return rows[-1][key] - rows[0][key]


def sum_col(rows, key):
    if not rows or not any(r.get(key) is not None for r in rows):
        return None
    return sum(r.get(key) or 0 for r in rows)


def progress(row, meta):
    """Mirror RacePack._distance for older exports; schema 11 records it directly."""
    if row.get("validated_progress_m") is not None:
        return row["validated_progress_m"]
    length, start = meta["length_m"], meta["start_s_m"]
    cp = row["next_checkpoint"]
    gates = meta["checkpoints_m"]
    d = row["station_m"] - start
    if meta["finish_s_m"] >= 0:
        limit = meta["finish_s_m"] - start
        if cp < len(gates):
            limit = min(limit, gates[cp] - start + (0 if "world_id" in meta else 80))
        return min(d, limit)
    d %= length
    if cp == 0 and d > length - 80:
        d -= length
    elif cp == len(gates) and d < 80:
        d += length
    if cp < len(gates):
        d = min(d, (gates[cp] - start) % length + 80)
    return row["laps_completed"] * length + d


def kmh(v):
    return None if v is None else v * 3.6


def interval_metrics(rows):
    if not rows:
        return {}
    # State intervals end at their sample timestamp. The GO row has zero duration.
    duration = sum_col(rows, "interval_s") or 0
    speed = sum((r.get("speed_mps") or 0) * (r.get("interval_s") or 0) for r in rows)
    minima = [r["min_speed_mps"] for r in rows if r.get("min_speed_mps") is not None]
    return {
        "duration_s": duration,
        "average_kmh": kmh(ratio(speed, duration)),
        "minimum_kmh": kmh(min(minima)) if minima else None,
        "drift_s": sum_col(rows, "drift_s"),
        "ground_brake_s": sum_col(rows, "ground_nondrift_brake_s"),
        "propulsion_active_s": sum_col(rows, "propulsion_active_s"),
        "energy_empty_s": sum_col(rows, "energy_empty_s"),
        "spinout_s": sum_col(rows, "spinout_s"),
        "destruction_recovery_s": sum_col(rows, "destruction_recovery_s"),
    }


def resource_metrics(rows):
    ignition = delta(rows, "side_spent")
    sustain = delta(rows, "hybrid_sustain_spent")
    paid = delta(rows, "boost_spent")
    armor = delta(rows, "armor_boost_spent")
    return {
        "ignitions_or_side_events": delta(rows, "side_count"),
        "ignition_or_side_cost": ignition,
        "hybrid_sustain_cost": sustain,
        "hybrid_ignition_fraction": ratio(ignition, ignition + sustain) if ignition is not None and sustain is not None else None,
        "propulsion_cost": paid,
        "armor_propulsion_cost": armor,
        "energy_propulsion_cost": paid - armor if paid is not None and armor is not None else None,
        "armor_propulsion_fraction": ratio(armor, paid),
        "impact_cost": delta(rows, "impact_spent"),
        "crashes": delta(rows, "crashes"), "scrapes": delta(rows, "scrapes"),
        "contacts": delta(rows, "contacts"), "resets": delta(rows, "resets"),
        "falls": delta(rows, "falls"), "drift_initiations": delta(rows, "drift_initiations"),
        "landing_speed_retained_cumulative_mps": delta(rows, "landing_speed_retained_mps"),
        "slide_speed_lost_cumulative_mps": delta(rows, "slide_speed_lost_mps"),
    }


def events_by_gate(report):
    """Record real validated checkpoint transition times; never invent skipped gates."""
    gates = collections.defaultdict(dict)
    previous = {}
    for e in report.get("events", []):
        if e.get("type") != "progress":
            continue
        rid = e["racer"]
        lap, cp, reset = e["laps_completed"], e["next_checkpoint"], e["resets"]
        old = previous.get(rid)
        previous[rid] = (lap, cp, reset)
        if old and lap == old[0] and cp == old[1] + 1 and reset == old[2]:
            gates[rid].setdefault((lap, cp), e)
    return gates


def lap_events(report):
    """Only observed lap transitions; no estimate for censored racers."""
    laps = collections.defaultdict(dict)
    previous = {}
    for e in report.get("events", []):
        if e.get("type") != "progress":
            continue
        rid, lap = e["racer"], e["laps_completed"]
        if rid in previous and lap == previous[rid] + 1:
            laps[rid].setdefault(lap, e["time_s"])
        previous[rid] = lap
    return laps


def proximity(series, meta, opening=5.0, vertical=7.0):
    """Only synchronous observations of active participants; no extrapolation after finish."""
    timeline = collections.defaultdict(dict)
    for rid, rows in series.items():
        for r in rows:
            timeline[r["time_s"]][rid] = r
    results = {rid: collections.Counter() for rid in series}
    gaps = collections.defaultdict(list)
    ranks = {}
    finished_at = {rid: rows[-1]["time_s"] for rid, rows in series.items()
                   if rows and rows[-1].get("finished")}
    for t, sample in sorted(timeline.items()):
        if t <= opening:
            continue
        order = sorted((rid for rid in sample if not sample[rid].get("finished")),
                       key=lambda rid: progress(sample[rid], meta), reverse=True)
        completed = sum(at <= t for at in finished_at.values())
        for rank, rid in enumerate(order, 1 + completed):
            row = sample[rid]
            if row.get("finished"):
                continue
            # Use only observed time in this window; no fictitious samples on a rival's finish tick.
            w = min(row.get("interval_s") or 0, max(0, t - opening))
            if w <= 0:
                continue
            peers = [p for oid, p in sample.items() if oid != rid and not p.get("finished")]
            if not peers:
                continue
            a = results[rid]
            a["observed_s"] += w
            physical, meaningful, longitudinal = [], [], []
            x, y, z = (row[k] for k in ("position_x", "position_y", "position_z"))
            s = progress(row, meta)
            for peer in peers:
                d = math.dist((x, y, z), (peer["position_x"], peer["position_y"], peer["position_z"]))
                ds = abs(s - progress(peer, meta))
                physical.append(d)
                longitudinal.append(ds)
                if abs(y - peer["position_y"]) <= vertical:
                    # Both route separation and world separation must be small.
                    meaningful.append(max(d, ds))
            near = min(meaningful, default=math.inf)
            for threshold in (20, 50, 100):
                if min(physical) <= threshold:
                    a[f"physical_within_{threshold}m_s"] += w
                if near <= threshold:
                    a[f"racing_within_{threshold}m_s"] += w
            if rank == 1 and near > 100:
                a["leading_uncontested_s"] += w
            if rid in ranks and ranks[rid] != rank:
                a["position_changes"] += 1
            ranks[rid] = rank
            gaps[rid].append((t, min(longitudinal), None if not math.isfinite(near) else near))
    return {rid: dict(c, **{
        key: c.get(key, 0) for key in ("leading_uncontested_s", "position_changes",
                                     *[f"{kind}_within_{n}m_s" for kind in ("physical", "racing") for n in (20, 50, 100)])
    }, nearest_gap_samples=gaps[rid]) for rid, c in results.items()}


def sector(rows, start, end, meta):
    """First forward traversal of a raw station sector; reject reset/rewind or incomplete passes."""
    for i in range(1, len(rows)):
        a, b = rows[i - 1], rows[i]
        if not (a["station_m"] < start <= b["station_m"] and a["laps_completed"] == b["laps_completed"]):
            continue
        initial = b["resets"]
        lap = b["laps_completed"]
        for j in range(i, len(rows)):
            r = rows[j]
            if r["laps_completed"] != lap or r["resets"] != initial or r["station_m"] < start - 5:
                break
            if r["station_m"] >= end:
                selection = rows[i:j + 1]
                metrics = interval_metrics(selection)
                entry = b["speed_mps"]
                exit_speed = r["speed_mps"]
                metrics.update({"elapsed_s": r["time_s"] - b["time_s"], "entry_kmh": kmh(entry),
                                "exit_kmh": kmh(exit_speed), "exit_over_entry": ratio(exit_speed, entry)})
                metrics.update(resource_metrics([a, *selection]))
                return metrics
    return None


def analyze(report, sectors=(), cp_sectors=(), opening=5.0):
    meta = report["metadata"]
    columns = report["columns"]
    series = {e["racer"]["id"]: [dict(zip(columns, row)) for row in e["samples"]] for e in report["racers"]}
    gate_events = events_by_gate(report)
    lap_times = lap_events(report)
    proximity_metrics = proximity(series, meta, opening)
    out = {"metadata": meta, "truncated": report.get("truncated", False),
           "recorded_duration_s": report.get("recorded_duration_s"), "racers": []}
    for e in report["racers"]:
        info = e["racer"]
        rid = info["id"]
        rows = series[rid]
        if not rows:
            continue
        m = interval_metrics(rows)
        m.update(resource_metrics(rows))
        distance = progress(rows[-1], meta) - progress(rows[0], meta)
        m["validated_progress_gain_m"] = distance
        m["progress_per_propulsion_unit_m"] = ratio(distance, m["propulsion_cost"])
        m["progress_per_armor_unit_m"] = ratio(distance, m["armor_propulsion_cost"])
        m["ignitions_per_validated_km"] = ratio(m["ignitions_or_side_events"], distance / 1000)
        m["propulsion_cost_per_validated_km"] = ratio(m["propulsion_cost"], distance / 1000)
        m["lap_times"] = [{"lap": lap, "elapsed_s": t,
                           "lap_time_s": t - lap_times[rid].get(lap - 1, 0) if lap == 1 or lap - 1 in lap_times[rid] else None,
                           "gap_to_P1_s": t - lap_times["P1"][lap] if lap in lap_times["P1"] else None}
                          for lap, t in sorted(lap_times[rid].items())]
        m["finished"] = rows[-1].get("finished", False)
        m["last_sample_s"] = rows[-1]["time_s"]
        m["laps_completed"] = rows[-1]["laps_completed"]
        m["next_checkpoint"] = rows[-1]["next_checkpoint"]
        m.update(proximity_metrics.get(rid, {}))
        m["station_sectors"] = {f"{a:g}:{b:g}": sector(rows, a, b, meta) for a, b in sectors}
        m["checkpoint_times"] = []
        for (lap, cp), ev in sorted(gate_events[rid].items()):
            p = gate_events["P1"].get((lap, cp))
            m["checkpoint_times"].append({"lap": lap + 1, "cp": cp, "time_s": ev["time_s"],
                 "gap_to_P1_s": ev["time_s"] - p["time_s"] if p else None, "speed_kmh": kmh(ev.get("speed_mps"))})
        m["checkpoint_sectors"] = {}
        for a, b in cp_sectors:
            ea, eb = gate_events[rid].get((0, a)), gate_events[rid].get((0, b))
            if not ea or not eb or eb["time_s"] <= ea["time_s"] or ea["resets"] != eb["resets"]:
                m["checkpoint_sectors"][f"{a}:{b}"] = None
                continue
            window = [r for r in rows if ea["time_s"] < r["time_s"] <= eb["time_s"]]
            stats = interval_metrics(window)
            stats["elapsed_s"] = eb["time_s"] - ea["time_s"]
            stats["entry_kmh"] = kmh(ea.get("speed_mps"))
            stats["exit_kmh"] = kmh(eb.get("speed_mps"))
            m["checkpoint_sectors"][f"{a}:{b}"] = stats
        out["racers"].append({"racer": info, **m})
    return out


def pair(value, convert=float):
    a, b = map(convert, value.split(":"))
    if not 0 <= a < b:
        raise ValueError("sector requires 0 <= start < end")
    return a, b


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("files", type=Path, nargs="+")
    p.add_argument("--sector", action="append", default=[], help="raw station metres START:END (first clean traversal)")
    p.add_argument("--checkpoint-sector", action="append", default=[], help="first-lap validated checkpoint numbers START:END")
    p.add_argument("--opening", type=float, default=5)
    p.add_argument("--json", action="store_true", help="detailed JSON including nearest-rival time series")
    args = p.parse_args()
    sectors = [pair(v) for v in args.sector]
    cps = [pair(v, int) for v in args.checkpoint_sector]
    summaries = [analyze(json.loads(f.read_text()), sectors, cps, args.opening) for f in args.files]
    if args.json:
        print(json.dumps(summaries, indent=2, allow_nan=False))
        return
    def fmt(v):
        return "-" if v is None else f"{v:.1f}" if isinstance(v, float) else str(v)
    for r in summaries:
        meta = r["metadata"]
        print(f"\n{meta['course_title']} | {meta['ai_policy_requested']} | {r['recorded_duration_s']}s | schema {meta['schema_version']}")
        print("Racer   Frame    km/h  Progress_m  Ignitions  ArmorCost  Drift_s  Resets  Near100_s")
        for x in r["racers"]:
            info = x["racer"]
            print(f"{info['id']:7} {info['frame']:7}", " ".join(f"{fmt(x.get(k)):>10}" for k in (
                "average_kmh", "validated_progress_gain_m", "ignitions_or_side_events", "armor_propulsion_cost",
                "drift_s", "resets", "racing_within_100m_s")))
            for k, stats in x["station_sectors"].items():
                print(f"  station {k}: " + (", ".join(f"{name}={fmt(stats.get(name))}" for name in
                    ("elapsed_s", "entry_kmh", "minimum_kmh", "exit_kmh", "drift_s", "ignitions_or_side_events")) if stats else "not completed cleanly"))
            for k, stats in x["checkpoint_sectors"].items():
                print(f"  checkpoints {k}: " + (", ".join(f"{name}={fmt(stats.get(name))}" for name in
                    ("elapsed_s", "average_kmh", "minimum_kmh", "exit_kmh")) if stats else "not completed cleanly"))


if __name__ == "__main__":
    main()
