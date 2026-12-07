# Tech Stack

Analyze flight delays and predict at takeoff whether a flight will arrive at least 15 minutes late. [Faculty project brief](./BDAFinal_Project.pdf)

## Execution environment

| Component | Version or configuration | Role |
| --- | --- | --- |
| Host | Windows with Oracle VirtualBox 7.2.6 | Run the Ubuntu virtual machine. |
| Guest | Ubuntu Desktop 24.04.4 LTS, AMD64, with 6 GiB RAM and 4 vCPUs | Run the project tools and distributed jobs. |
| Python | 3.12 in `.venv` | Run notebooks, Python scripts, and Spark workers. |
| OpenJDK | 17 LTS | Run Hadoop and Spark. |
| Apache Hadoop | 3.5.0 | Use HDFS for storage, YARN for scheduling, and Hadoop Streaming for Python MapReduce jobs. |
| Apache Spark | 4.3.0 through PySpark | Use Spark SQL and DataFrames for analysis, RDDs and DataFrames for benchmarking, and MLlib for classification. |

Run HDFS and YARN as a single-node cluster in Ubuntu with HDFS replication set to 1. Submit Spark jobs to YARN in client mode. Set `JAVA_HOME` to JDK 17 and `HADOOP_CONF_DIR` to the active Hadoop configuration directory. Use the virtual environment's Python for the Spark driver, executors, and Jupyter kernel.

[Hadoop single-node setup](https://hadoop.apache.org/docs/r3.5.0/hadoop-project-dist/hadoop-common/SingleCluster.html) · [Spark on YARN](https://spark.apache.org/docs/4.3.0/running-on-yarn.html)

## Python dependencies

| Package | Version | Use |
| --- | --- | --- |
| `pyspark[ml]` | 4.3.0 | Spark APIs and MLlib dependencies. |
| `pandas` | 2.3.3 | Single-machine benchmark and aggregated data for charts. |
| `plotly` | 6.6.0 | Primary visualization library. Build interactive charts with Plotly Express. [PyPI](https://pypi.org/project/plotly/6.6.0/) |
| `seaborn` | 0.13.2 | Additional statistical charts. |
| `matplotlib` | 3.10.8 | Seaborn dependency. |
| `jupyterlab` | 4.6.7 | Notebook execution. |
| `ipykernel` | 7.2.0 | Jupyter kernel for the project environment. |

Run the Python setup inside Ubuntu.

```bash
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install 'pyspark[ml]==4.3.0' 'pandas==2.3.3' \
    'plotly==6.6.0' 'seaborn==0.13.2' 'matplotlib==3.10.8' \
    'jupyterlab==4.6.7' 'ipykernel==7.2.0'
python -m ipykernel install --user --name bigdata_fac --display-name 'Python (bigdata_fac)'
```

Use Python's standard library in the Hadoop Streaming scripts.

## Data ingestion and HDFS

Use the January–April 2024 monthly CSVs from BTS Reporting Carrier On-Time Performance. Use January–March for exploratory analysis and benchmark input. Reserve April for model evaluation. [BTS dataset](https://www.transtats.bts.gov/TableInfo.asp?QO_fu146_anzr=b0-gvzr&gnoyr_VQ=FGJ) · [Monthly archives](https://www.transtats.bts.gov/PREZIP/) · [Field dictionary and airport lookup](https://transtats.bts.gov/DL_SelectFields.aspx?QO_fu146_anzr=b0-gvzr&gnoyr_VQ=FGJ)

Store the dataset under `/user/<ubuntu-user>/bigdata_fac/bts/` in HDFS.

| Subdirectory | Format and purpose |
| --- | --- |
| `raw/2024/<month>/` | Original extracted BTS CSV for each month. |
| `reference/` | BTS airport lookup CSV keyed by airport ID. |
| `clean/` | Typed Parquet for analysis and modeling. |
| `benchmark/input/` | Headerless TSV files shared by the four benchmark implementations. |
| `benchmark/output/` | Aggregates from Hadoop and Spark jobs. |

## Data processing and visualization

1. Read the monthly CSVs with a PySpark DataFrame and an explicit schema. Check duplicate records, missing keys and labels, schedule times, delay flags, and extreme values.
2. Derive the local scheduled departure and arrival hours from `CRSDepTime` and `CRSArrTime`. Map `2400` to hour zero. Keep cancellation and diversion flags for analysis.
3. Left-join the airport lookup on `OriginAirportID`. Write the cleaned data to Parquet.
4. Use Spark SQL to aggregate delay and cancellation data by month, local departure hour, airport, and carrier. Visualize the aggregates with Plotly Express.

## Performance benchmark

Use one task for all four implementations. Group eligible departures by origin airport ID and local scheduled departure hour. Compute the total departures and the number with `DepDel15 = 1`. Export one TSV row per non-cancelled departure with a valid airport ID, scheduled hour, and delay flag.

| Engine | Implementation |
| --- | --- |
| Pandas | Read a byte-identical local copy of the TSV and aggregate with `groupby`. |
| Hadoop Streaming MapReduce | Read the TSV from HDFS. Use `mapper.py` to emit count pairs and `reducer.py` to sum them by key. Use the same addition for the combiner. |
| PySpark RDDs | Read the TSV from HDFS and aggregate pairs with `reduceByKey`. |
| PySpark DataFrames | Read the TSV from HDFS and aggregate with `groupBy` and `agg`. Use Spark SQL for an equivalent query if needed. |

Stage the input files before timing. Check that every engine produces the same counts for every key. Measure complete runs through materialized output on the same VM and repeat with fixed input sizes where feasible. [Hadoop Streaming](https://hadoop.apache.org/docs/r3.5.0/hadoop-streaming/HadoopStreaming.html)

## Machine learning with MLlib

1. Define `ArrDel15` as the binary label for completed, non-diverted flights with a valid arrival label. Predict at wheels-off using features available by that point.
2. Use carrier, airport IDs, flight day, scheduled times, distance, scheduled elapsed time, `DepDelay`, and `TaxiOut`. Build the feature pipeline with `StringIndexer`, `OneHotEncoder`, and `VectorAssembler`.
3. Compare MLlib's `LogisticRegression` and `GBTClassifier`. Use `DepDelay >= 15` as the baseline.
4. Fit preprocessing and models on January–February data. Use March for validation and threshold selection. Evaluate on the April holdout. Use accuracy, macro-F1, delayed-class precision and recall, and a confusion matrix. Compute macro-F1 from the per-class F1 scores.
5. Use the project Jupyter kernel and call `spark.stop()` after Spark work is complete.

[Spark MLlib classification guide](https://spark.apache.org/docs/4.3.0/ml-classification-regression.html)

## Problem Boundaries

### Data leakage

Allow only features known at wheels-off, including `DepDelay` and `TaxiOut`. Keep `ArrDel15`, actual arrival fields, and post-flight delay causes out of the feature vector. Use cancellation and diversion flags for analysis and cohort selection. Fit encoders and other learned transforms on training rows only. [BTS field definitions](https://transtats.bts.gov/Fields.asp?gnoyr_VQ=FGJ) · [BTS glossary](https://transtats.bts.gov/printglossary.asp) · [Data leakage guidance](https://scikit-learn.org/stable/common_pitfalls.html#data-leakage)

### Temporal split

Check that the `FlightDate` ranges do not overlap and record each split's row count. Train on January and February 2024, validate and choose thresholds in March, and score April after freezing the pipeline and thresholds. [Time-ordered validation](https://scikit-learn.org/stable/modules/generated/sklearn.model_selection.TimeSeriesSplit.html)

### Data quality

Check each CSV header against the schema and validate binary flag values. Count malformed rows, duplicates, and missing fields by month. Keep null delay flags distinct from zero. Review extreme delays and preserve valid negative `DepDelay` values. Validate local `HHMM` times and map `2400` to hour zero. Check for unique lookup keys, report unmatched origins, and confirm the airport join preserves the flight count. [Spark CSV options](https://spark.apache.org/docs/4.3.0/sql-data-sources-csv.html) · [BTS field definitions](https://transtats.bts.gov/Fields.asp?gnoyr_VQ=FGJ)

### EDA interpretation

Use scheduled flights as the denominator for cancellation rates and eligible flights with known delays for delay rates. Show group sizes so rates based on few flights are visible. Link each insight and recommendation to its supporting aggregate and state the period it covers. [Faculty project brief](./BDAFinal_Project.pdf)

### Benchmark fairness

Match departure and delay counts for every airport and hour across all four engines before comparing times. Time each run from launch after input staging until the output is written. Repeat under the same VM and cache conditions. Document the input sizes, any shared samples, and where each engine reads and writes. [Faculty project brief](./BDAFinal_Project.pdf) · [Spark lazy execution](https://spark.apache.org/docs/4.3.0/rdd-programming-guide.html#rdd-operations)

### Hadoop Streaming keys

Verify that two hours at the same airport produce two distinct keys. Streaming splits mapper output at the first tab by default. Make the combiner sum both counts and preserve the mapper's output format. [Hadoop Streaming](https://hadoop.apache.org/docs/r3.5.0/hadoop-streaming/HadoopStreaming.html)

### Resource constraints

Share the VM's 6 GiB between Ubuntu, Hadoop, and the Spark JVM and Python processes. Check free disk for staging, Parquet, and shuffle files. Start with a small input and bring only small aggregates into Python for charts. If Pandas needs a sample, run all four engines on that same sample. [Spark memory settings](https://spark.apache.org/docs/4.3.0/configuration.html#application-properties) · [PySpark `toPandas`](https://spark.apache.org/docs/4.3.0/api/python/reference/pyspark.sql/api/pyspark.sql.DataFrame.toPandas.html)

### Reproducibility

Record the BTS archive names and checksums, software versions, Spark and Hadoop settings, and any random seeds. Verify the notebook, Spark driver, and workers use the project Python environment. Run the notebooks from a clean kernel and keep the cell outputs and terminal logs. [Spark on YARN](https://spark.apache.org/docs/4.3.0/running-on-yarn.html) · [Faculty project brief](./BDAFinal_Project.pdf)

### HDFS data consistency

Confirm the HDFS URI and YARN application for each distributed run. Check staged file names and row counts by month. Compute SHA-256 on the bytes from `hdfs dfs -cat` and match it to the local benchmark TSV. Use a fresh output path per run and read it after the job succeeds. [Hadoop filesystem shell](https://hadoop.apache.org/docs/r3.5.0/hadoop-project-dist/hadoop-common/FileSystemShell.html) · [Hadoop output paths](https://hadoop.apache.org/docs/current/api/org/apache/hadoop/mapreduce/lib/output/FileOutputFormat.html)

### ML evaluation

Handle unseen carriers and airports with an unknown category. Verify that both models and the baseline score every eligible April flight exactly once. Report class counts, accuracy, delayed-flight precision and recall, and the confusion matrix. Compute macro-F1 as the mean of the two class F1 scores. Spark's `f1` weights classes by their frequency. [Spark category handling](https://spark.apache.org/docs/4.3.0/api/python/reference/api/pyspark.ml.feature.StringIndexer.html) · [Spark F1 implementation](https://raw.githubusercontent.com/apache/spark/master/mllib/src/main/scala/org/apache/spark/ml/evaluation/MulticlassClassificationEvaluator.scala)
