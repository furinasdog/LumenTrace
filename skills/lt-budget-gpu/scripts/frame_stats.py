"""Summarize one uninterrupted frame trace. This does not establish a VRAM cap."""
import argparse
from bisect import bisect_right
import csv
import json
import math
from pathlib import Path
import sys


def read_trace(path):
    times = []
    previous = None
    with path.open(encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        if not {"frame", "frame_ms"}.issubset(reader.fieldnames or ()):
            raise ValueError("expected frame,frame_ms")
        for row in reader:
            frame, ms = int(row["frame"]), float(row["frame_ms"])
            if previous is not None and frame != previous + 1:
                raise ValueError(f"missing or duplicate frame at line {reader.line_num}")
            if not math.isfinite(ms) or ms <= 0:
                raise ValueError(f"invalid frame time at line {reader.line_num}")
            times.append(ms)
            previous = frame
    return times


def summarize(times, seconds=60):
    total = math.fsum(times)
    if seconds < 60 or total + 1e-6 < seconds * 1000:
        raise ValueError(f"require at least {max(60, seconds)} seconds of uninterrupted data")
    ordered = sorted(times)
    count = len(times)
    tail = math.ceil(count / 100)
    boundaries = [0.0]
    # Compensated sums keep exact 30 FPS near the inclusive window boundary.
    carry = 0.0
    for t in times:
        delta = t - carry
        point = boundaries[-1] + delta
        carry = (point - boundaries[-1]) - delta
        boundaries.append(point)

    def slowest(width):
        # (start, start + width], measured from each frame boundary.
        frames, at = count, 0
        for i, start in enumerate(boundaries):
            end = start + width * 1000
            if end > total + 1e-6:
                break
            n = bisect_right(boundaries, end + 1e-6) - 1 - i
            if n < frames:
                frames, at = n, start
        return {"fps": frames / width, "start_ms": at}

    result = {f"p{k}_ms": ordered[math.ceil(k * count / 100) - 1] for k in (50, 95, 99)}
    fps = count * 1000 / total
    minute = slowest(60)
    result.update(frames=count, seconds=total / 1000, fps=round(fps, 9),
                  one_percent_low=round(1000 * tail / math.fsum(ordered[-tail:]), 9),
                  slowest_1s=slowest(1), slowest_60s=minute,
                  timing_only_pass=fps + 1e-9 >= 30 and minute["fps"] >= 30)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--seconds", type=int, default=60)
    args = parser.parse_args()
    try:
        result = summarize(read_trace(args.csv), args.seconds)
    except (OSError, ValueError, TypeError, csv.Error, OverflowError) as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2, allow_nan=False))
    return int(not result["timing_only_pass"])


if __name__ == "__main__":
    sys.exit(main())
