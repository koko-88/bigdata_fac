import sys

# One departure row in, one count pair out. The key is airport:hour so two hours stay distinct.

for line in sys.stdin:
    airport_id, scheduled_hour, delayed = line.rstrip("\n").split("\t")
    # Hadoop Streaming takes the key from the first tab-delimited field.
    print(f"{airport_id}:{scheduled_hour}\t1\t{delayed}")
