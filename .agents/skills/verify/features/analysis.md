# Clean and analyze flights

The second notebook validates and cleans all four months, then uses January through March to produce Spark SQL aggregates, charts, and answers.

## Sub-features

- Inspect malformed rows, duplicates, invalid fields, outliers, and join counts by month.
- Read the Parquet outputs and the charts for month, hour, airport, and carrier.
- Read the statistical answers and the three recommendations backed by counts.

## How to get to it (user POV)

After ingestion, run `bash dev run` or run every cell in `02_data_processing_eda.ipynb` with the project kernel.

## Driving it with Bash and HDFS

Use the `clean_path` from the run manifest and list the four partitions.

```bash
clean_path=$(.venv/bin/python -c 'import json,sys; print(json.load(open(sys.argv[1]))["clean_path"])' "$run_dir/run.json")
hdfs dfs -ls "$clean_path"
grep -E 'joined_rows|Highest:|largest number' "$run_dir/terminal.log"
```

Confirm the quality rows show equal `clean_rows` and `joined_rows` for each month. Open the executed notebook and inspect four charts and tables with denominators, the five analytical answers, and all three recommendations.

## Gotchas

The study period ends in March. April must still exist in Parquet for the holdout. Unknown delay flags stay null. Use the chart counts to interpret rates from small groups.
