# Tech stack and phase specifications

Use real US domestic flight records to explain when flight delays happen and compare models that flag a possible arrival delay at takeoff. Reuse the four notebooks, the local Windows setup, and HDFS. [Faculty project brief](BDAFinal_Project.pdf)

## Runtime and dependencies

| Component | Role |
| --- | --- |
| Windows x64, PowerShell 7.2+, Python 3.12 in `.venv`, OpenJDK 17 | Existing development and execution environment. |
| Hadoop 3.5.0 and HDFS | Store raw and cleaned data. Run Python Hadoop Streaming in Phase 3. |
| PySpark 4.3.0 | Use DataFrames and Spark SQL in Phase 2, RDDs and DataFrames in Phase 3, and MLlib in Phase 4. |
| Pandas 2.3.3 and Plotly 6.6.0 | Run the Pandas comparison and plot small aggregated results. |
| Jupyter and the existing project kernel | Execute notebooks and retain cell outputs. |
| Ruff 0.17.8 and pytest 9.2.0 | Check notebook and script formatting, lint, and Hadoop Streaming script behavior. |

Reuse `dev.ps1` and the runtime already installed under `.dev/`. The existing launcher supports local Spark and local Hadoop Streaming against HDFS. Record the actual execution mode in the Phase 3 timing results. The launcher and the first two notebooks use the local Kaggle 2018 inputs. The notebooks share `scripts/runtime.py` for project paths, HDFS commands, and the local Spark session. [Current setup](README.md)

## Phase 1 — Data source and ingestion

Reuse [the ingestion notebook](notebooks/01_data_ingestion.ipynb) and its HDFS manifest. Update the dataset handoff for the selected file.

- Source. Use only `2018.csv` from Kaggle's *Airline Delay and Cancellation Data, 2009–2018*. One row represents a scheduled domestic flight. Kaggle lists the annual file at 892,988,892 bytes. A header read from Kaggle returned 27 named fields plus the placeholder `Unnamed: 27`. A published read of the complete file reported 7,213,446 rows. Record the exact version, file checksum, and observed row count during ingestion. [Kaggle dataset](https://www.kaggle.com/datasets/yuanyuwendymu/airline-delay-and-cancellation-data-2009-2018?select=2018.csv) · [Published file profile](https://clean-df.readthedocs.io/en/latest/usage.html#importing-modules-and-dataset)
- Storage. Use `data/2018.csv` locally and `/user/<windows-user>/bigdata_fac/kaggle-flights-2018/raw/2018.csv` on HDFS. Store Phase 2 output beneath `clean/<run-id>/` under the same HDFS root. Use the existing `run.csv` handoff for the new run and record source and clean paths. Verify the raw HDFS copy against the local SHA-256 before publishing the manifest.
- Reference files. Stage the two official BTS code lookups from `data/L_AIRPORT.csv` and `data/L_UNIQUE_CARRIERS.csv` under the run's HDFS `reference/` directory. Verify each local-to-HDFS copy and record its source and path in `run.csv`. Both files use `Code,Description`. [BTS airport codes](https://www.transtats.bts.gov/Download_Lookup.asp?Y11x72=Y_NVecbeg) · [BTS carrier codes](https://www.transtats.bts.gov/Download_Lookup.asp?Y11x72=Y_haVdhR_PNeeVRef)
- Done when the new manifest identifies the verified Kaggle file and downstream notebooks read that manifest. The report names the source and URL, describes the HDFS layout and Five Vs, and uses the five Phase 2 questions.

## Phase 2 — Distributed cleaning and exploratory analysis

Work in [the existing Phase 2 notebook](notebooks/02_data_processing_eda.ipynb). Read the original Kaggle `2018.csv` from the HDFS path in `run.csv`. Use PySpark DataFrames for cleaning and Spark SQL for EDA. Use the full year for descriptive EDA. Use only training and validation data when an analysis informs a model choice.

### 1. Show duplicates and missing values

- **Read the CSV.** Read the source file from the HDFS path in `run.csv` using its own header row, with every field kept as a string so a failed type conversion can be counted in the next section. Drop malformed (wrong-width) records in the reader and count them as file lines minus parsed rows before reporting duplicates. Row parsing happens in Phase 2. [Spark CSV options](https://spark.apache.org/docs/latest/sql-data-sources-csv.html)
- **Duplicates.** Count exact duplicates across the 27 named source fields, ignoring the extra export column. Show how many surplus copies are present and their percentage of parsed records. Keep one copy of each exact record. Keep non-identical rows that share a flight number or a candidate flight key.
- **Missing values.** After deduplication, show the missing count and percentage for each source column. Count blanks and nulls as missing. For `CANCELLATION_CODE`, show both the overall missing percentage and the missing count among cancelled flights. A blank code on a flight with `CANCELLED = 0` is expected. A missing `DEP_DELAY` stays null.
- **Column drop.** Drop `Unnamed: 27` and the five arrival-delay cause columns after the missingness table. The five are `CARRIER_DELAY`, `WEATHER_DELAY`, `NAS_DELAY`, `SECURITY_DELAY`, and `LATE_AIRCRAFT_DELAY`. The published 2018 profile shows about 81% missing in each cause column. They describe causes recorded after the flight and the approved questions do not need them. Keep `CANCELLED`, `DIVERTED` and `CANCELLATION_CODE`. List each dropped field and its reason. [Published missingness profile](https://clean-df.readthedocs.io/en/latest/usage.html#reporting)

### 2. Check types and inconsistent records

Use the DataFrame schema display to show each column's type. Use summary statistics to show the distribution of measures later. Check types explicitly and count parse failures separately from source blanks.

| Fields | Business rule and treatment |
| --- | --- |
| `FL_DATE`, `ORIGIN`, `DEST` | Require a valid date in 2018 and three-character alphanumeric airport codes. Trim whitespace and uppercase the airport codes. Reject rows with invalid dates or missing or malformed airport codes. Audit well-formed codes against the lookup below. |
| `OP_CARRIER`, `OP_CARRIER_FL_NUM` | Treat the carrier and flight number as identifiers. Trim and uppercase the carrier code. A flight number must be a positive integer when present. Count invalid or missing identifiers. Use only known carriers for carrier comparisons. |
| `CANCELLED`, `DIVERTED` | Accept integer values 0 and 1, including source text such as `0.0` and `1.0`. Keep a missing status as unknown and drop rows with an invalid status. Count conflicts without rewriting flight status from other columns. |
| `CANCELLATION_CODE` | Accept A (carrier), B (weather), C (national air system), and D (security). Fill a missing code with `diverted` when `DIVERTED = 1`, otherwise `completed`, so non-cancelled flights carry an explicit status. On a cancelled flight, count a missing or invalid code as an unknown reason. Count a non-cancelled non-diverted flight without `completed`, or a diverted flight without `diverted`, as inconsistent. |
| `CRS_DEP_TIME`, `CRS_ARR_TIME`, `DEP_TIME`, `ARR_TIME`, `WHEELS_OFF`, `WHEELS_ON` | Accept integral local clock values with valid hours and minutes. Keep midnight and missing optional times distinct. Count out-of-range values and drop those rows. An actual departure time on a cancelled flight is a review case. It can occur when a flight leaves the gate and later returns. |
| `DEP_DELAY`, `ARR_DELAY` | Accept finite signed minutes. Keep valid negative values. The source contains elapsed delay minutes, so use those directly across midnight and time zones. |
| `DISTANCE`, `CRS_ELAPSED_TIME` | Require positive finite values when present. Count invalid values and drop those rows. Use the route-distance review below for conflicting positive distances. |
| `TAXI_OUT`, `TAXI_IN`, `AIR_TIME`, `ACTUAL_ELAPSED_TIME` | Negative durations are invalid. On completed non-diverted flights with all four values, report discrepancies between actual elapsed time and the sum of taxi-out, airtime, and taxi-in. Keep the source measures and review mismatches. |

Write short cleaning cells and one summary table for type and rule failures. Use safe casts such as `try_cast`. Count source blanks, failed casts, and values that fail a business rule separately. For each rule show the column, affected count, and a few examples of the source and result. Keep the original value when it needs review. Drop the whole row when any field has a failed cast or an invalid value. Leave valid signed `DEP_DELAY` as reported.

**Airport and carrier codes.** The local `L_AIrport_ID.csv` maps numeric BTS airport IDs to descriptions. Kaggle uses airport and carrier codes. Use `L_AIRPORT.csv` for `ORIGIN` and `DEST` and `L_UNIQUE_CARRIERS.csv` for `OP_CARRIER`. Check that each normalized lookup key is unique before joining. Count unmatched codes and affected flights before and after trimming and uppercasing. Use left joins and check that they preserve the number of flights. Correct a code beyond those normalizations only when an official crosswalk identifies the same airport or carrier in 2018. Keep a well-formed unmatched code as the display label and report it. Add the matched names to EDA summaries. The clean CSV keeps the source codes.

**Distance in miles.** Use `DISTANCE` as the reported airport-to-airport distance in statute miles. Show observed min, median, P90, and max from this file. Group by `ORIGIN` and `DEST` and list routes with more than one positive distance. Use a BTS Master Coordinate export saved as `data/BTS_MASTER_COORDINATE.csv`. Select `AIRPORT`, `LATITUDE`, `LONGITUDE`, `AIRPORT_START_DATE`, and `AIRPORT_THRU_DATE`. For each observed mileage on a flagged route, compare the first recorded flight date against the great-circle estimate from the coordinates valid that day. Report missing or ambiguous matches separately. Use that comparison as evidence and keep the original positive distance while a discrepancy is unresolved. Leave missing or invalid distances null. [BTS mileage definition](https://www.bts.gov/sites/bts.dot.gov/files/docs/explore-topics-and-geography/topics/airlines-and-airports/219466/t100-guide-april-2007.pdf#page=36) · [BTS Master Coordinate](https://www.transtats.bts.gov/DL_SelectFields.aspx?QO_fu146_anzr=N8vn6v10+f722146+gnoyr5&gnoyr_VQ=FLL)

### 3. Create the fields used in the analysis

| Source | Output and rule |
| --- | --- |
| `FL_DATE` | `MONTH` is 1–12. `DAY_OF_WEEK` is 1–7 with Monday as 1. |
| `CRS_DEP_TIME` | Pad valid local times to four digits. Treat `2400` as `0000` for hour grouping and keep the original flight date. Derive `CRS_DEP_HOUR` as 0–23. A missing or invalid time has no scheduled hour. |
| `CRS_ARR_TIME`, `DEP_TIME`, `ARR_TIME`, `WHEELS_OFF`, `WHEELS_ON` | Store valid local clock values as four-digit text using the same midnight convention. |
| `DEP_DELAY`, `ARR_DELAY` | Derive `DEP_DEL15` and `ARR_DEL15`. Assign 1 for at least 15 minutes, 0 for a known value below 15, and null for a missing or invalid delay. |

### 4. Handle remaining missing values and show distributions

- **Handle cancellations first.** For `CANCELLED = 1`, fill missing `DEP_TIME`, `DEP_DELAY`, `TAXI_OUT`, `WHEELS_OFF`, `WHEELS_ON`, `TAXI_IN`, `ARR_TIME`, `ARR_DELAY`, `AIR_TIME`, and `ACTUAL_ELAPSED_TIME` with numeric zero, stored as `0000` in the time columns. Keep valid recorded values. Display the cancelled flight count and the number of values filled in each field. Treat these zeroes as cancellation placeholders. Keep `ARR_DEL15` null on cancelled flights and exclude cancellations from actual arrival, airtime, and wheels-on statistics.
- **Drop rows missing a required actual value.** After type and business checks, exclude non-cancelled rows and rows with unknown cancellation status when any of the ten actual fields (`DEP_TIME`, `DEP_DELAY`, `TAXI_OUT`, `WHEELS_OFF`, `WHEELS_ON`, `TAXI_IN`, `ARR_TIME`, `ARR_DELAY`, `AIR_TIME`, `ACTUAL_ELAPSED_TIME`) is still null. Count exclusions by field and count each excluded row once. Keep other optional nulls for analyses where that field is irrelevant. Capture the scheduled and cancelled counts from the full validated, deduplicated population before this drop. Use those counts for cancellation rates, so the denominator includes scheduled flights that are dropped for missing actual fields. Phase 3 and Phase 4 consume the retained CSV and report the effect of the input exclusions.
- **Describe the eight business measures.** For `DEP_DELAY`, `ARR_DELAY`, `TAXI_OUT`, `TAXI_IN`, `DISTANCE`, `CRS_ELAPSED_TIME`, `AIR_TIME`, and `ACTUAL_ELAPSED_TIME`, show a histogram of each measure with Spark's built-in `histogram_numeric`, then the summary statistics from `DataFrame.summary()` (count, mean, standard deviation, min, quartiles, max). Use the eligible population of each measure.
- **Use business rules for valid extremes.** The eight measures describe timing, delay, or distance. Keep valid extremes and use the distributions to explain them. Apply the checks in step 2 to invalid values. Use non-cancelled flights with a known measure for departure delay and taxi-out. Use completed non-diverted flights with a known measure for arrival delay, taxi-in, airtime and actual elapsed time. For every distribution, label the eligible population and unit.
- **Keep the visuals familiar.** Reuse the light Plotly theme for the histogram chart. Show the full eligible distribution with its valid extremes.

### 5. Publish the clean table

Write headered CSV to HDFS under `clean/<run-id>/MONTH=<1–12>/`. Read from the root path and use `MONTH` as an integer partition column. The CSV headers contain the other 26 fields. Use the explicit types below, ISO dates, and empty fields for nulls. Keep clock strings zero-padded on write and read. Publish the clean path and schema in `run.csv` and show the monthly row counts. Phases 3 and 4 use the schema published by Phase 2. [Spark CSV options](https://spark.apache.org/docs/latest/sql-data-sources-csv.html)

| Clean fields | Type |
| --- | --- |
| `FL_DATE` | Date |
| `OP_CARRIER`, `ORIGIN`, `DEST`, `CANCELLATION_CODE` | String |
| `CRS_DEP_TIME`, `CRS_ARR_TIME`, `DEP_TIME`, `ARR_TIME`, `WHEELS_OFF`, `WHEELS_ON` | Local time as four-digit `HHmm` text |
| `OP_CARRIER_FL_NUM`, `CANCELLED`, `DIVERTED` | Integer |
| `DEP_DELAY`, `ARR_DELAY`, `TAXI_OUT`, `TAXI_IN`, `CRS_ELAPSED_TIME`, `ACTUAL_ELAPSED_TIME`, `AIR_TIME`, `DISTANCE` | Double |
| `MONTH`, `DAY_OF_WEEK`, `CRS_DEP_HOUR`, `DEP_DEL15`, `ARR_DEL15` | Derived integer |

### 6. Answer the five questions with SQL and Plotly

Reuse the existing Spark SQL structure with a temporary view, grouped counts, and safe division. Join the monthly scheduled and cancellation counts captured before the actual-value row drop to monthly departure and arrival summaries on `MONTH`. Collaborating analyses by hour or carrier use the same pre-drop source for any displayed cancellation rate. Publish one row per month in the joined summary. Aggregate in Spark by month, scheduled hour, carrier, and origin. Bring the summaries and the selected airport drill-down results to Plotly.

| Question | What the notebook shows |
| --- | --- |
| How do departure and arrival delay rates change by month? | The existing monthly lines and departure and arrival donuts. Show the count behind each rate. |
| Which scheduled departure hours have the highest departure delay rates? | The existing hourly lines with the departure rate and count. Keep the existing peak marker tied to the highest delayed-flight count and label it accordingly. Explain the hour with the highest rate using its own count. |
| How do departure delay rates vary by carrier? | The existing grouped horizontal bars for departure and arrival. Use the departure rate for the question and show the eligible count in the hover text. |
| Which of the ten busiest origin airports have the highest departure delay rates? | Keep the existing two-panel drill-down. Select the ten by eligible departure count. Break volume ties by airport code. Show each airport's rate and count in the left panel. Highlight the highest-rate airport among the selected ten, breaking ties by eligible count then airport code. Show departure delay rates and counts by carrier for that airport in the right panel. Keep the longest-delay annotation. Use airport codes from Kaggle. |
| How often are scheduled flights cancelled, and what reasons are recorded? | Use the existing cancellation-rate series. Show counts and shares by code among cancelled flights, including unknown reasons, in a table. The published exploration of this Kaggle dataset reports 1.62% cancelled in 2018. [Kaggle annual comparison](https://www.kaggle.com/code/ekremkutukculer/airline-eda-00-explore) |

**Rate denominators.** Use non-cancelled departures with a known departure delay for the departure rate. Use completed non-diverted flights with a known arrival delay for the arrival rate. Use all validated, deduplicated scheduled flights before the actual-value row drop for the cancellation rate. Report unknown cancellation status separately and label the resulting cancellation rate as a lower bound if any status is unknown. Use all recorded cancellations for cancellation-reason shares, including the unknown category. Leave rates without an eligible denominator blank.

Keep the current Plotly layouts, color palette, series, font, hover, and annotations on the existing charts. Update data, period labels, and units where the metric changes. Preserve the distinction between counts, rates, and delay minutes.

### Definition of done

- The notebook shows the duplicate rate, missingness table, drop list, schema, consistency checks, derived fields, and statistical profiling in this order.
- Reconcile input records to malformed and parsed records. Reconcile parsed records to surplus exact duplicates, rejected date or airport rows, and the validated scheduled population. Reconcile that population to missing-actual exclusions plus clean CSV rows. Reconcile the placeholder counts to missing fields on confirmed cancellations. Show exclusions from each analysis separately. Verify that the monthly CSV counts add up to the published clean total and both downstream notebooks can read the published schema.
- The five answers include counts, rates, charts or supporting tables, and explanations tied to the results. The report includes five evidence-based insights and three practical recommendations.
- Save the executed notebook and terminal output. Stop Spark after the aggregates needed by Plotly are ready.

## Phase 3 — Distributed processing and performance comparison

Use the clean HDFS dataset for a supplementary four-engine comparison. The task, data, timing, and output checks are in [Phase 3 specifications](phase3_specs.md).

## Phase 4 — Predict arrival delay at takeoff

[The machine learning notebook](notebooks/04_machine_learning.ipynb) predicts whether a flight will arrive at least 15 minutes late. At takeoff, the departure delay, taxi-out time, and schedule fields are available. `ARR_DEL15` supplies the outcome label. Include completed, non-diverted flights with a known label and the required takeoff and schedule inputs. Report exclusions against the full cleaned year.

- Each month contributes training, validation, and test dates. A fixed hash order assigns whole flight dates to one split. Fit carrier encoding and both Spark MLlib classifiers on training dates. Select probability cutoffs for accuracy on validation dates, with late-arrival F1 as the first tiebreaker. Score the frozen models on the test dates.
- Compare Logistic Regression and Decision Tree with the training majority class and a departure-delay rule. Report test counts, accuracy, late-arrival precision, recall, F1, and confusion matrices. The accuracy target is at least 85%.

The comparison measures generalization to held-out dates within 2018. The executed notebook, metrics CSV, and terminal log record the result and Spark shutdown.

## References for implementation
Keep the notebooks at the level of the faculty code references and the Kaggle examples.
https://www.kaggle.com/datasets/yuanyuwendymu/airline-delay-and-cancellation-data-2009-2018/code
