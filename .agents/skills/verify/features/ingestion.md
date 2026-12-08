# Ingest BTS data

The first notebook downloads the four BTS 2024 monthly archives and the public airport lookup, then stages the original CSVs on HDFS.

## Sub-features

- Download January through April and record the archive checksums.
- Stage and verify all five CSVs against the source bytes.

## How to get to it (user POV)

Run `bash dev run` or run every cell in `01_data_ingestion.ipynb` from the root.

## Driving it with Bash and HDFS

Use the launch environment and set `run_dir` to the directory printed by the run. A manual notebook run uses `results` by default.

```bash
.venv/bin/python - "$run_dir" <<'PY'
import json
import sys
from pathlib import Path

from pipeline import hdfs_hash

record = json.loads((Path(sys.argv[1]) / "run.json").read_text())
sources = record["sources"]
assert set(sources) == {"2024-01", "2024-02", "2024-03", "2024-04", "airport_lookup"}
for name, source in sources.items():
    actual = hdfs_hash(source["hdfs_file"])
    assert actual == source["csv_sha256"], (name, actual)
    print(name, source["hdfs_file"], actual)
PY
```

Capture the command output with the archive URLs and checksums from the executed notebook.

## Gotchas

A BTS download failure or a changed header stops ingestion. Existing staged files must match the source checksums. Use a fresh verification root to prove an empty HDFS destination.
