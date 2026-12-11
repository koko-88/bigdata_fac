import sys

for raw_line in sys.stdin:
    line = raw_line.strip()
    if not line:
        continue
    airport_id, scheduled_hour, delayed_text = line.split(",")
    delayed = int(delayed_text)
    ontime = 1 - delayed
    print(f"{airport_id}:{scheduled_hour}\t1\t{delayed}\t{ontime}")
