"""Recompute the heavy scene and 1% Low from the published viewport ticks."""
import csv
from pathlib import Path
from statistics import mean
from math import ceil

directory=Path(__file__).resolve().parent
records=[]
for file in sorted(directory.glob("*.csv")):
    if file.name in ("summary.csv","results.csv"):continue
    with file.open(encoding="utf-8-sig") as f:
        rows=[(float(a[1]),float(a[2])) for a in list(csv.reader(f))[1:]]
    # Limit the comparison to the same fifty seconds in every trace.
    assert all(5 <= sec < 55 and dt > 0 for sec,dt in rows)
    # Order the longest intervals first to select slow frames directly.
    dt=sorted((val for sec,val in rows),reverse=True)
    rate=lambda ms:1000/mean(ms)
    # One extra sample covers a fractional frame at the cutoff.
    bad=ceil(len(dt)/100)
    # The five-second window uses the original scene clock.
    heavy=rate([ms for sec,ms in rows if 35 <= sec < 40])
    record=(file.stem,len(dt),round(rate(dt),1),round(rate(dt[:bad]),1),round(heavy,1))
    print(*record)
    records.append(record)
if not records:raise SystemExit('No frame traces')
summary=directory/'results.csv'
with summary.open('w',newline='',encoding='utf-8') as f:
    writer=csv.writer(f,lineterminator='\n')
    writer.writerow(['run','frames','avg_fps','low_1pct','heavy_35_40_fps'])
    writer.writerows(records)
