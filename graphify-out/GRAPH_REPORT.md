# Graph Report - bigdata_fac  (2026-12-07)

## Corpus Check
- 6 files · ~3,914 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 6 file(s) not represented in the graph (top: .ipynb 4, (none) 2)

## Summary
- 102 nodes · 116 edges · 9 communities (8 shown, 1 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `bf6715f8`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- project.yml
- HDFS and Hadoop MapReduce
- Performance comparison
- Advanced Analytics Tracks
- Big Data Analytics Final Project
- Distributed Data Processing and Exploratory Data Analysis
- Problem Boundaries
- Tech Stack

## God Nodes (most connected - your core abstractions)
1. `Problem Boundaries` - 11 edges
2. `Tech Stack` - 8 edges
3. `Big Data Analytics Final Project` - 8 edges
4. `Distributed Data Processing and Exploratory Data Analysis` - 6 edges
5. `Final PDF report` - 6 edges
6. `Performance comparison` - 6 edges
7. `Analytical Insights and Recommendations` - 5 edges
8. `Problem Definition, Dataset Acquisition and Storage` - 5 edges
9. `University project guidelines` - 5 edges
10. `Flight delay analysis` - 4 edges

## Surprising Connections (you probably didn't know these)
- `Assignment-focused testing` --references--> `Big Data Analytics Final Project`  [EXTRACTED]
  AGENTS.md → BDAFinal_Project.pdf
- `Project instructions` --references--> `Big Data Analytics Final Project`  [EXTRACTED]
  AGENTS.md → BDAFinal_Project.pdf

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Advanced analytics requires exactly one of the two tracks** — bdafinal_project_advanced_analytics, bdafinal_project_machine_learning_using_mllib, bdafinal_project_real_time_analytics_using_structured_streaming [EXTRACTED 1.00]
- **Compare four engines on the same analytical workload** — bdafinal_project_same_analytical_task, bdafinal_project_pandas, bdafinal_project_hadoop_mapreduce, bdafinal_project_pyspark_rdds, bdafinal_project_pyspark_dataframes [EXTRACTED 1.00]

## Communities (9 total, 1 thin omitted)

### Community 0 - "project.yml"
Cohesion: 0.08
Nodes (25): activation_command, activation_command_timeout, added_modes, agent_interface, default_modes, encoding, excluded_apis, excluded_tools (+17 more)

### Community 1 - "HDFS and Hadoop MapReduce"
Cohesion: 0.33
Nodes (7): Combiner where appropriate, Executed Jupyter notebooks, Hadoop Streaming, Python mapper, Python reducer, Python scripts, Reproducible source code

### Community 2 - "Performance comparison"
Cohesion: 0.28
Nodes (9): Distributed Processing and Performance Evaluation, Five Vs of Big Data, Hadoop MapReduce, HDFS, Pandas, Performance comparison, Public large-scale dataset, PySpark RDDs (+1 more)

### Community 3 - "Advanced Analytics Tracks"
Cohesion: 0.29
Nodes (7): Advanced Analytics, Machine Learning using MLlib, MLlib algorithm comparison, Model evaluation metrics, Processing latency, Real-Time Analytics using Structured Streaming, Window-based analysis

### Community 4 - "Big Data Analytics Final Project"
Cohesion: 0.15
Nodes (13): Project instructions, University project guidelines, Analytical insights, Analytical Insights and Recommendations, Analytical questions, Big Data Analytics Final Project, Deliverables and Submission, Evidence-based answers (+5 more)

### Community 5 - "Distributed Data Processing and Exploratory Data Analysis"
Cohesion: 0.38
Nodes (7): Data cleaning and preprocessing, Distributed Data Processing and Exploratory Data Analysis, Exploratory data analysis, PySpark DataFrames, PySpark implementation, Python exploratory visualizations, Spark SQL

### Community 6 - "Problem Boundaries"
Cohesion: 0.18
Nodes (11): Benchmark fairness, Data leakage, Data quality, EDA interpretation, Hadoop Streaming keys, HDFS data consistency, ML evaluation, Problem Boundaries (+3 more)

### Community 7 - "Tech Stack"
Cohesion: 0.14
Nodes (12): Flight delay analysis, Hadoop Streaming scripts, Last completed run, Run the notebooks, Data ingestion and HDFS, Data processing and visualization, Execution environment, Machine learning with MLlib (+4 more)

## Knowledge Gaps
- **13 isolated node(s):** `Combiner where appropriate`, `Executed Jupyter notebooks`, `Pandas`, `PySpark RDDs`, `Python exploratory visualizations` (+8 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 61 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Big Data Analytics Final Project` connect `Big Data Analytics Final Project` to `Performance comparison`, `Advanced Analytics Tracks`, `Distributed Data Processing and Exploratory Data Analysis`?**
  _High betweenness centrality (0.090) - this node is a cross-community bridge._
- **What connects `Combiner where appropriate`, `Executed Jupyter notebooks`, `Pandas` to the rest of the system?**
  _13 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `project.yml` be split into smaller, more focused modules?**
  _Cohesion score 0.07692307692307693 - nodes in this community are weakly interconnected._
- **Why does `Distributed Data Processing and Exploratory Data Analysis` connect `Distributed Data Processing and Exploratory Data Analysis` to `HDFS and Hadoop MapReduce`, `Big Data Analytics Final Project`?**
  _High betweenness centrality (0.051) - this node is a cross-community bridge._
- **Should `Tech Stack` be split into smaller, more focused modules?**
  _Cohesion score 0.14285714285714285 - nodes in this community are weakly interconnected._
- **Why does `Advanced Analytics` connect `Advanced Analytics Tracks` to `Big Data Analytics Final Project`?**
  _High betweenness centrality (0.050) - this node is a cross-community bridge._