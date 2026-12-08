# Compare four engines

The third notebook compares equivalent airport-and-hour counts in Pandas, Hadoop Streaming, Spark RDDs, and Spark DataFrames on two input sizes.

## Sub-features

- Stage and hash the same TSV bytes before timing.
- Compare every materialized count pair and show the median and range.

## How to get to it (user POV)

Run the full pipeline or run `03_performance_benchmark.ipynb` after Phase 2.

## Driving it with Bash and HDFS

```bash
grep -E 'rows=.*bytes=.*sha256=|^\{.Input.' "$run_dir/terminal.log"
find "$run_dir/benchmark" -name run.log -print
```

Require 16 successful measurements covering both input sizes, both trials, and all four engines. Compare the `Groups`, `Rows`, and `Delayed` totals for every run within a size. Each logged measurement follows equality of every airport-and-hour key and the staged totals. Inspect the engine logs for the YARN IDs and use `hdfs dfs -ls` on a distributed `Output` path to confirm its result parts and `_SUCCESS` marker. Open the executed notebook's comparison table and median chart.

## Gotchas

Run one benchmark at a time per VM. The clock includes startup and successful shutdown for all engines. TSV staging, warm reads, and correctness checks sit outside the clock.
