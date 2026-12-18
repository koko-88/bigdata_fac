import sys
from itertools import groupby

write_csv = sys.argv[1:] == ["--csv"]
records = (
    raw_line.rstrip("\r\n").split("\t") for raw_line in sys.stdin if raw_line.strip()
)

for key, group in groupby(records, key=lambda fields: fields[0]):
    total_flights = 0
    delayed_flights = 0
    ontime_flights = 0
    for _, total_text, delayed_text, ontime_text in group:
        total_flights += int(total_text)
        delayed_flights += int(delayed_text)
        ontime_flights += int(ontime_text)
    if write_csv:
        airport_id, scheduled_hour = key.split(":")
        print(
            f"{airport_id},{scheduled_hour}\t{total_flights},{delayed_flights},{ontime_flights}"
        )
    else:
        print(f"{key}\t{total_flights}\t{delayed_flights}\t{ontime_flights}")
