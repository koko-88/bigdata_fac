import sys
from itertools import groupby

# Sum both counts for one airport:hour key. The combiner uses this same script.

records = (line.rstrip("\n").split("\t") for line in sys.stdin)
write_csv = sys.argv[1:] == ["--csv"]
for key, group in groupby(records, key=lambda row: row[0]):
    departures = 0
    delayed = 0
    for _, departure_count, delay_count in group:
        departures += int(departure_count)
        delayed += int(delay_count)
    if write_csv:
        print(f"{key.replace(':', ',')}\t{departures},{delayed}")
    else:
        print(f"{key}\t{departures}\t{delayed}")
