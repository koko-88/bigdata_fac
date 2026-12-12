# Tech Stack

Analyze flight delays and predict at takeoff whether a flight will arrive at least 15 minutes late. [Faculty project brief](./BDAFinal_Project.pdf)

## Execution environment

| Component | Version or configuration | Role |
| --- | --- | --- |
| Host | Windows x64 with PowerShell 7.2+ | Start the project tools and run local MapReduce and Spark jobs as Windows processes. |
| Python | 3.12 in `.venv` | Run notebooks, Python scripts, and Spark workers. |
| OpenJDK | 17 LTS | Run Hadoop and Spark. |
| Apache Hadoop | 3.5.0 | Use HDFS for storage and Hadoop Streaming for Python MapReduce jobs. |
| Apache Spark | 4.3.0 through PySpark | Use Spark SQL and DataFrames for analysis, RDDs and DataFrames for benchmarking, and MLlib for classification. |

Run HDFS on one host with replication set to 1. Notebooks 02 and 03 submit Spark jobs to YARN when YARN has an active NodeManager; notebook 04 always runs Spark locally. When no NodeManager is active, notebooks 02 and 03 detect zero active nodes and run MapReduce and Spark locally against HDFS. The driver, workers, and notebooks use the project’s Python environment.

The Windows process running NodeManager needs the `Create symbolic links` user right to prepare job files. Local jobs do not need that right. [Hadoop on Windows](https://github.com/apache/hadoop/blob/rel/release-3.5.0/BUILDING.txt#L598)

`dev.ps1` keeps installation and runtime state under `.dev/`. The launcher uses the Apache Hadoop 3.5.0 archive with a version-matched Windows native build. It checks the archives against pinned checksums. The launcher generates `core-site.xml`, `hdfs-site.xml`, and `yarn-site.xml`. The benchmark uses YARN when an active NodeManager exists; otherwise it passes `-D mapreduce.framework.name=local` to Hadoop Streaming and runs Spark on `local[2]`. The launcher can also connect to an existing cluster through `HADOOP_HOME` and `HADOOP_CONF_DIR`. [Apache Hadoop release](https://hadoop.apache.org/release/3.5.0.html) · [Hadoop Windows native build](https://github.com/zehelh/winutils/releases/tag/hadoop-3.5.0)

[Hadoop single-node setup](https://hadoop.apache.org/docs/r3.5.0/hadoop-project-dist/hadoop-common/SingleCluster.html) · [Spark master URLs](https://spark.apache.org/docs/4.3.0/submitting-applications.html#master-urls)

## Python dependencies

| Package | Version | Use |
| --- | --- | --- |
| `pyspark[ml]` | 4.3.0 | Spark APIs and MLlib dependencies. |
| `pandas` | 2.3.3 | Single-machine benchmark and aggregated data for charts. |
| `plotly` | 6.6.0 | Primary visualization library. Build interactive charts with Plotly Express. [PyPI](https://pypi.org/project/plotly/6.6.0/) |
| `seaborn` | 0.13.2 | Additional statistical charts. |
| `matplotlib` | 3.10.8 | Charts and model evaluation plots. |
| `scikit-learn` | 1.10.0 | Classification metrics, confusion matrix, and ROC curve displays. |
| `xgboost` | 3.4.1 | `SparkXGBClassifier` gradient-boosted trees on PySpark DataFrames. |
| `lightgbm` | 4.7.0 | `LGBMClassifier` gradient-boosted trees for comparison. |

Use `.\dev.ps1 setup` to prepare Hadoop and Python. Use `.\dev.ps1 doctor` to check the setup. The [project README](README.md) lists the commands.

Use Python's standard library in the Hadoop Streaming scripts.

## Data ingestion and HDFS

Use the January–April 2024 monthly CSVs from BTS Reporting Carrier On-Time Performance. Use January–March for exploratory analysis. Use all four months for the aggregation benchmark. Reserve April as the model holdout; the benchmark uses April only as aggregation input and never trains on it. [BTS dataset](https://www.transtats.bts.gov/TableInfo.asp?QO_fu146_anzr=b0-gvzr&gnoyr_VQ=FGJ) · [Monthly archives](https://www.transtats.bts.gov/PREZIP/) · [Field dictionary and airport lookup](https://transtats.bts.gov/DL_SelectFields.aspx?QO_fu146_anzr=b0-gvzr&gnoyr_VQ=FGJ)

Store the dataset under `/user/<windows-user>/bigdata_fac/bts/` in HDFS.

Ingestion reads the four monthly CSVs and `L_AIrport_ID.csv` from `data/` in the checkout. It records their HDFS paths and local SHA-256 hashes in `run.csv`. The airport lookup is saved as UTF-8. [Flight data mirror](https://huggingface.co/datasets/rwcitek/bts) · [Airport lookup mirror](https://github.com/mhammadhasan123s/bts-flight-delay-analysis/blob/main/data/lookup/L_AIRPORT_ID.csv)

| Subdirectory | Format and purpose |
| --- | --- |
| `raw/2024/<month>/` | Original extracted BTS CSV for each month. |
| `reference/` | BTS airport lookup CSV keyed by airport ID. |
| `clean/` | CSVs with headers, partitioned by month and read with a fixed Spark schema. |
| `benchmark/input/` | Headerless CSV files shared by the four benchmark implementations. |
| `benchmark/output/` | Aggregates from Hadoop and Spark jobs. |

## Data processing and visualization

1. Read the monthly CSVs with a PySpark DataFrame and an explicit schema. Check duplicate records, missing keys and labels, schedule times, delay flags, and extreme values.
2. Derive the local scheduled departure and arrival hours from `CRSDepTime` and `CRSArrTime`. Map `2400` to hour zero. Keep cancellation and diversion flags for analysis.
3. Join the airport lookup on origin and destination IDs. Drop columns with more than 50% missing values in every month. Review ten measures using IQR fences, retain valid extreme observations and write 24 fields to monthly CSV partitions.
4. Run the same Spark SQL query by month, local departure hour, airport, and carrier. Plot the rates with Plotly and show the flight counts used to interpret them.

## Performance benchmark

Use one task for all four implementations. Group eligible departures by origin airport ID and local scheduled departure hour. Compute the total departures and the number with `DepDel15 = 1`. Export one CSV row per non-cancelled departure with a valid airport ID, scheduled hour, and delay flag.

| Engine | Implementation |
| --- | --- |
| Pandas | Read a byte-identical local copy of the CSV and aggregate with `groupby`. |
| Hadoop Streaming MapReduce | Read the CSV from HDFS. Use `scripts/mapper.py` to emit total, delayed and on-time counts and `scripts/reducer.py` to sum them by key. Use the same addition for the combiner. |
| PySpark RDDs | Read the CSV from HDFS and aggregate pairs with `reduceByKey`. |
| PySpark DataFrames | Read the CSV from HDFS and aggregate with `groupBy` and `agg`. Use Spark SQL for an equivalent query if needed. |

All four engines write headerless CSV rows in the same order of fields: airport ID, scheduled hour, departures, delayed departures, on-time departures.

Time 100K, 500K, 1M, and the full clean input once each: four sizes and four engines, 16 runs. Verify the local and HDFS input hashes before timing. The timer starts immediately before the engine runs and ends when its output is written. Compare all three counts per airport and hour across all four engines and all four sizes before reporting the times. [Hadoop Streaming](https://hadoop.apache.org/docs/r3.5.0/hadoop-streaming/HadoopStreaming.html)

## Machine learning with MLlib

1. Define `ArrDel15` as the binary label for completed, non-diverted flights with a valid arrival label. Predict at wheels-off using features available by that point.
2. Use carrier, airport IDs, weekday, scheduled times, distance, scheduled elapsed time, `DepDelay`, and `TaxiOut`. Build the feature pipeline with `StringIndexer`, `OneHotEncoder`, `StandardScaler`, and `VectorAssembler`.
3. Compare PySpark MLlib's `LogisticRegression` and `GBTClassifier` (Spark GBT) with `SparkXGBClassifier` (XGBoost), and `LGBMClassifier` (LightGBM) with light parameter tuning: `TrainValidationSplit` for logistic regression and XGBoost, `GridSearchCV` for LightGBM, and fixed 10 iterations at depth 4 for Spark GBT, all with unweighted default class settings.
4. Fit preprocessing and models on January–March data and evaluate on the April holdout using accuracy, delayed-class precision, recall, F1, macro-F1, ROC-AUC, confusion matrices, and ROC curves.
5. Call `spark.stop()` after Spark work is complete.

[Spark MLlib classification guide](https://spark.apache.org/docs/4.3.0/ml-classification-regression.html)

## Problem Boundaries

### Data leakage

Allow only features known at wheels-off, including `DepDelay` and `TaxiOut`. Keep `ArrDel15`, actual arrival fields, and post-flight delay causes out of the feature vector. Use cancellation and diversion flags for analysis and cohort selection. Fit encoders and other learned transforms on training rows only. [BTS field definitions](https://transtats.bts.gov/Fields.asp?gnoyr_VQ=FGJ) · [BTS glossary](https://transtats.bts.gov/printglossary.asp) · [Data leakage guidance](https://scikit-learn.org/stable/common_pitfalls.html#data-leakage)

### Temporal split

Keep training and holdout months disjoint and record each split's row count. Train and tune hyperparameters on January through March 2024 (`Month` 1, 2, 3), and score the April holdout (`Month` 4) after freezing the preprocessing pipeline and tuned estimators. [Time-ordered validation](https://scikit-learn.org/stable/modules/generated/sklearn.model_selection.TimeSeriesSplit.html)

### Data quality

Check each CSV header against the schema and validate binary flag values. Count malformed rows, duplicates, and missing fields by month. Keep null delay flags distinct from zero. Review extreme delays and preserve valid negative `DepDelay` values. Validate local `HHMM` times and map `2400` to hour zero. Check for unique lookup keys, report unmatched origins, and confirm the airport join preserves the flight count. [Spark CSV options](https://spark.apache.org/docs/4.3.0/sql-data-sources-csv.html) · [BTS field definitions](https://transtats.bts.gov/Fields.asp?gnoyr_VQ=FGJ)

### EDA interpretation

Use scheduled flights as the denominator for cancellation rates and eligible flights with known delays for delay rates. Show group sizes so rates based on few flights are visible. Link each insight and recommendation to its supporting aggregate and state the period it covers. [Faculty project brief](./BDAFinal_Project.pdf)

### Hadoop Streaming keys

Verify that two hours at the same airport produce two distinct keys. Streaming splits mapper output at the first tab by default. The combiner sums all three counts and preserves that format. The reducer and Hadoop's output separator produce five comma-separated fields in the final file. [Hadoop Streaming](https://hadoop.apache.org/docs/r3.5.0/hadoop-streaming/HadoopStreaming.html)

### Resource constraints

Hadoop, Spark, and Python share the Windows host's memory. Check free disk for staged CSV and shuffle files. Start with a small input and bring only small aggregates into Python for charts. If Pandas needs a sample, run all four engines on that same sample. [Spark memory settings](https://spark.apache.org/docs/4.3.0/configuration.html#application-properties) · [PySpark `toPandas`](https://spark.apache.org/docs/4.3.0/api/python/reference/pyspark.sql/api/pyspark.sql.DataFrame.toPandas.html)

### Reproducibility

Use `.\dev.ps1 doctor` for the runtime versions and cluster health. Each run keeps the HDFS paths and BTS checksums in `run.csv`. Each notebook gets a fresh kernel and saves its results below the code that produced them. `terminal.log` records the steps and summaries. The notebook `.log` files and the benchmark `hadoop_streaming.log` files retain the engine diagnostics. [Spark configuration](https://spark.apache.org/docs/4.3.0/configuration.html) · [Faculty project brief](./BDAFinal_Project.pdf)

### HDFS data consistency

Confirm the HDFS URI and the job success marker for each benchmark run. Check staged file names and row counts by month. Compute SHA-256 on the bytes from `hdfs dfs -cat` and match it to the local benchmark CSV. Use a fresh output path per run and read it after the job succeeds. [Hadoop filesystem shell](https://hadoop.apache.org/docs/r3.5.0/hadoop-project-dist/hadoop-common/FileSystemShell.html) · [Hadoop output paths](https://hadoop.apache.org/docs/current/api/org/apache/hadoop/mapreduce/lib/output/FileOutputFormat.html)

### ML evaluation

Handle unseen carriers and airports with an unknown category (`handleInvalid="keep"`). Verify that all four models score every eligible April flight (`576,915` rows). Report class counts, accuracy, delayed-flight precision, recall, F1, macro-F1, ROC-AUC, confusion matrices, and ROC curves. [Spark category handling](https://spark.apache.org/docs/4.3.0/api/python/reference/api/pyspark.ml.feature.StringIndexer.html)
