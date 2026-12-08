# Flight-delay verification map

Start with the [verification skill](../SKILL.md). Set `run_dir` to the directory printed by `bash dev run`. Use the run's manifest and log as the source of HDFS paths and results.

- [Ingest BTS data](ingestion.md) covers the monthly archives, airport lookup, and HDFS checksums.
- [Clean and analyze flights](analysis.md) covers Parquet, the data quality table, and the EDA charts.
- [Compare four engines](benchmark.md) covers the shared input, matching output, and materialized timings.
- [Evaluate arrival-delay models](model.md) covers the temporal split and the April score table.
