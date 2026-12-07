# Flight delay analysis

Study BTS on-time flights for January through April 2024. Predict whether a flight arrives at least 15 minutes late.

The Ubuntu VM setup is in [tech_stack.md](tech_stack.md).

## Run the notebooks

Open each file from the project root with the Python 3.12 `.venv` kernel. Run the files in this order. Run the cells from top to bottom.

1. `01_data_ingestion.ipynb` downloads the BTS files and stores them on HDFS. It writes `results/run.json`.
2. `02_data_processing_eda.ipynb` cleans the flights, writes Parquet, aggregates January through March, and draws the charts.
3. `03_performance_benchmark.ipynb` times the same airport-and-hour counts in Pandas, Hadoop Streaming, Spark RDDs, and Spark DataFrames.
4. `04_machine_learning.ipynb` fits two MLlib classifiers and scores April.

Save `03_performance_benchmark.ipynb` before you run the timing cell if you changed the engine cell. That cell starts a new Python process from the saved notebook.

## Hadoop Streaming scripts

`mapper.py` reads one departure and emits `airport:hour`, one departure, and the delay flag. `reducer.py` sums both counts for each key. Hadoop Streaming uses `reducer.py` as the combiner and as the reducer.

## Last completed run

The pipeline last finished on this VM on 7 December 2026, from the single notebook that these four files replace.

- The January median was 4.09 seconds, in Pandas.
- The January through March median was 1.39 seconds, in Pandas.
- April macro-F1 for logistic regression was 0.9118, which is 0.0391 above the departure-delay baseline.
- Gradient-boosted trees were 0.0293 above that baseline.

Run the four notebooks to replace these figures and to store the new outputs in the notebooks.
