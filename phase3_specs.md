# Phase 3 Specifications: Distributed Processing and Performance Evaluation

## 1. Scope and file boundaries

Phase 3 updates only the files listed below. Phases 1, 2, and 4 stay untouched.

- Rewrite `notebooks/03_performance_benchmark.ipynb` so every engine implementation, table, chart, and interpretation is visible inside the notebook cells.
- Update `scripts/mapper.py` and `scripts/reducer.py` to output total, delayed, and on-time counts per airport and hour, and print both scripts inside `notebooks/03_performance_benchmark.ipynb` for the grader.
- Delete all Phase 3 benchmark code from `scripts/pipeline.py`: `BENCHMARK_KEYS`, `BENCHMARK_COLUMNS`, `pandas_counts`, `input_pair`, `spark_counts`, `streaming_command`, and the `benchmark` CLI subcommand.
- Build the corrected Page 10 for the deliverable report copy. Keep the original `Flight_Delay_Analysis_Report.pdf` unchanged and do not change pages 1 through 9 or pages 11 through 14 of that original.

## 2. Dataset source and 4 scalability sizes

`notebooks/03_performance_benchmark.ipynb` reads the cleaned dataset directly from `clean_path` in HDFS (`results/run.csv`) without relying on `staged` outputs from `notebooks/02_data_processing_eda.ipynb`.

- **Full Dataset**: All 4 cleaned months (`Month=1` through `Month=4`, `2,207,898` rows). Phase 3 runs an aggregation benchmark with no model training, so using all 4 months introduces no data leakage.
- **Progressive input sizes**:
	1. `100K` (`100,000` rows)
	2. `500K` (`500,000` rows)
	3. `1M` (`1,000,000` rows)
	4. `Full Dataset` (`2,207,898` rows)
- Stage each size once in HDFS for `Hadoop MapReduce`, `PySpark RDDs`, and `PySpark DataFrames`, and export an identical local CSV copy for `Pandas` verified by SHA-256 digest and row count.
- Document the subset sampling method and its limitations in a dedicated markdown cell as required by `BDAFinal_Project.pdf`.

## 3. Unified analytical task and data boundaries

All 4 engines execute the exact same aggregation query on `(airport_id, scheduled_hour)` derived from `OriginAirportID` and `CRSDepHour`:

- **Grouping key**: `(airport_id, scheduled_hour)` for every airport and scheduled local departure hour (`0` through `23`).
- **Aggregated metrics per group**:
	- `total_flights`: Total non-cancelled departures in that airport and hour.
	- `delayed_flights`: Departures with `DepDel15 == 1` (at or above the 15-minute BTS delay boundary, `DepDelay >= 15`).
	- `ontime_flights`: Departures with `DepDel15 == 0` (strictly below the 15-minute boundary, `DepDelay < 15`, including early departures).
- **Boundary invariants**:
	- Input rows satisfy `Cancelled == 0`, `airport_id > 0`, `0 <= scheduled_hour <= 23`, and `delayed` in `{0, 1}`.
	- Output groups satisfy `total_flights == delayed_flights + ontime_flights` with zero duplicate `(airport_id, scheduled_hour)` keys.

## 4. Visible implementations and fair timing protocol

Each engine runs **1 clean measured pass per input size** (4 sizes multiplied by 4 engines, 16 runs total) with all implementation code shown directly in `notebooks/03_performance_benchmark.ipynb`:

1. **Pandas**: Read local staged CSV and aggregate with `DataFrame.groupby(["airport_id", "scheduled_hour"])`.
2. **Hadoop MapReduce**: Run Hadoop Streaming on HDFS with `scripts/mapper.py` as Mapper, `scripts/reducer.py` as Combiner, and `scripts/reducer.py` as Reducer. Save execution logs for submission evidence.
3. **PySpark RDDs**: Read HDFS text input with `sc.textFile`, map lines to `((airport_id, scheduled_hour), (1, delayed, ontime))`, and aggregate with `reduceByKey`.
4. **PySpark DataFrames**: Read HDFS CSV with explicit schema and aggregate with `groupBy("airport_id", "scheduled_hour").agg(...)` under Catalyst and Tungsten.

**Timing boundary**:

- Start `SparkSession` once and run a lightweight warmup action before the benchmark loop so JVM startup and session warmup are excluded from query execution times.
- Stage all HDFS and local input files before timing starts.
- Start `perf_counter()` immediately before each engine runs on its staged input and stop `perf_counter()` immediately after the engine writes and materializes its output.
- Shut down Spark cleanly at the end of the notebook with `spark.stop()`.

## 5. Required outputs in `notebooks/03_performance_benchmark.ipynb`

Present the outputs in this exact order:

### A. Correctness verification table

Show a comparison table across `100K`, `500K`, `1M`, and `Full Dataset` confirming that `Pandas`, `Hadoop MapReduce`, `PySpark RDDs`, and `PySpark DataFrames` produce identical values for:

- Number of `(airport_id, scheduled_hour)` groups
- Sum of `total_flights`
- Sum of `delayed_flights`
- Sum of `ontime_flights`
- Exact key-by-key match status (`PASS`)

### B. Full Dataset performance summary table

Fill this table from the measured `Full Dataset` run (`2,207,898` rows):

| Approach | Execution Time (sec) | Throughput (Rows/sec) | Speedup (vs. Hadoop) | Execution Architecture |
| :--- | :--- | :--- | :--- | :--- |
| Pandas | `<measured> s` | `<Full_Rows / Time>` | `<Hadoop_Time / Time>x` | Single-node (In-Memory, Single-Core) |
| Hadoop MapReduce | `<measured> s` | `<Full_Rows / Time>` | `1.0x (Baseline)` | Local Streaming (HDFS Disk I/O) |
| PySpark RDDs | `<measured> s` | `<Full_Rows / Time>` | `<Hadoop_Time / Time>x` | Local Spark (In-Memory + Python Serialization) |
| PySpark DataFrames | `<measured> s` | `<Full_Rows / Time>` | `<Hadoop_Time / Time>x` | Local Spark (Catalyst Optimizer + Tungsten) |

### C. Scalability line chart

Render a clean multi-line chart (and export a high-resolution PNG for the PDF report):

- **X-axis**: Dataset sizes in order (`100K`, `500K`, `1M`, `Full Dataset`).
- **Y-axis**: `Execution Time (sec)`.
- **Series**: 4 distinct colored lines with markers, one line per engine (`Pandas`, `Hadoop MapReduce`, `PySpark RDDs`, `PySpark DataFrames`).

### D. Interpretation and sampling notes

Include a concise analysis explaining:

- Why `Pandas` is fast on small in-memory inputs on a single machine while bounded by single-node RAM and single-core execution.
- Why `Hadoop MapReduce` has the highest latency due to job setup, HDFS disk I/O, shuffle spill, and Python streaming pipes, and how the Combiner reduces shuffle volume.
- Why `PySpark DataFrames` outperforms `PySpark RDDs` (JVM execution via Catalyst and Tungsten vs Python worker serialization overhead).
- Limitations of single-node pseudo-distributed benchmarking and prefix/subset sampling for `100K`, `500K`, and `1M`.

## 6. Report update (`Flight_Delay_Analysis_Report.pdf`, Page 10)

Build the corrected **Page 10 (`10 / PERFORMANCE EVALUATION`)** for the deliverable report copy. Keep the original `C:\Users\kerol\Desktop\fac_projects\bigdata_fac\Flight_Delay_Analysis_Report.pdf` unchanged:

1. State the unified analytical query (`OriginAirportID` and `CRSDepHour` grouping with `Delayed >= 15 min` vs `On-Time < 15 min` counts) and note verified 4-engine correctness across all 4 sizes.
2. Place the filled **Full Dataset Performance Summary Table**.
3. Embed the **Scalability Line Chart** (`100K`, `500K`, `1M`, `Full Dataset`).
4. Add a short, readable interpretation matching the report's visual style, then assemble it into the corrected deliverable copy.
