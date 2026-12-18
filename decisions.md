phase_1 specs:
Custom Header Validation	حذف
Custom File Size Validation	حذف
Custom Expected Row Count	حذف
Python SHA-256	حذف
HDFS Block Checksum Generation	استخدام آلية HDFS الأصلية
HDFS Read-time Checksum Verification	التحقق من الملفات بعد الرفع





# Phase 3 specifications — Distributed processing and performance comparison

Compare equivalent aggregations using Pandas, Hadoop Streaming MapReduce, PySpark RDDs, and PySpark DataFrames. Use [the data and schema in Tech stack](tech_stack.md#phase-2--distributed-cleaning-and-exploratory-analysis) and the [faculty brief](BDAFinal_Project.pdf).

## Input and analytical task

Read the cleaned Kaggle 2018 table through `clean_path` in the run manifest. Keep departures where `CANCELLED = 0`, `ORIGIN` is valid, `CRS_DEP_HOUR` is between 0 and 23, and `DEP_DEL15` is 0 or 1. A diverted flight can contribute when its departure delay is known.

Group by origin airport code and scheduled local departure hour. For each group, count total departures, departures delayed at least 15 minutes, and departures below that threshold. Stage one headerless CSV row per eligible flight with `origin_airport_code,scheduled_hour,delayed`. Produce one output row per group with `origin_airport_code,scheduled_hour,total_flights,delayed_flights,ontime_flights`.

Use 100,000, 500,000, and 1,000,000 eligible departures if available. If the eligible count falls between sizes, run the supported sizes and include the available population as the largest size. The full population is optional when the four engines can run it on the same host. Pick the same reproducible nested samples for every engine and log the method and its limitations. Keep separate eligible flights even when they have the same three benchmark fields.

## Implementations and timing

- Pandas reads a local staged CSV and uses `groupby`.
- Hadoop Streaming reads HDFS and uses `scripts/mapper.py` and `scripts/reducer.py`. Use the reducer as a combiner with the intermediate output format.
- PySpark RDDs read HDFS text input and use `reduceByKey`.
- PySpark DataFrames read HDFS CSV with an explicit schema and use `groupBy` and `agg`.

Verify equal row counts and SHA-256 for the HDFS inputs and their local copies. Stage inputs and warm up the Spark session before timing. Use a fresh output path per run. Measure one run per engine and size, starting at engine invocation and ending when output materializes. Record Spark master, MapReduce execution mode, input and output storage, and timer boundaries.

## Definition of done

For every measured size, compare the exact key set and all three counts per key across the four engines. Check uniqueness, verify that delayed plus on-time equals total for each key, and reconcile the sum of totals to the eligible staged row count.

Show the correctness results first in [the benchmark notebook](notebooks/03_performance_benchmark.ipynb). Follow with measured runtimes by engine and row count, one scalability chart, and a short explanation of the observed differences, sampling, and single-host limits. Keep the Hadoop Streaming diagnostics and stop Spark at the end. Use the new measured results for the performance section of the next report.
