# Graph Report - bigdata_fac  (2026-12-07)

## Corpus Check
- 3 files · ~3,017 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 2 file(s) not represented in the graph (top: (none) 2)

## Summary
- 92 nodes · 107 edges · 8 communities
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `bf6715f8`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- project.yml
- HDFS and Hadoop MapReduce
- PySpark and Performance Comparison
- Advanced Analytics Tracks
- Analytical Questions and Insights
- University Project Guidelines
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
10. `Distributed Processing and Performance Evaluation` - 4 edges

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

## Communities (8 total, 0 thin omitted)

### Community 0 - "project.yml"
Cohesion: 0.08
Nodes (25): activation_command, activation_command_timeout, added_modes, agent_interface, default_modes, encoding, excluded_apis, excluded_tools (+17 more)

### Community 1 - "HDFS and Hadoop MapReduce"
Cohesion: 0.25
Nodes (9): Combiner where appropriate, Deliverables and Submission, Executed Jupyter notebooks, Hadoop Streaming, Python mapper, Python reducer, Python scripts, Reproducible source code (+1 more)

### Community 2 - "PySpark and Performance Comparison"
Cohesion: 0.19
Nodes (15): Data cleaning and preprocessing, Distributed Data Processing and Exploratory Data Analysis, Distributed Processing and Performance Evaluation, Exploratory data analysis, Final PDF report, Hadoop MapReduce, HDFS, Pandas (+7 more)

### Community 3 - "Advanced Analytics Tracks"
Cohesion: 0.29
Nodes (7): Advanced Analytics, Machine Learning using MLlib, MLlib algorithm comparison, Model evaluation metrics, Processing latency, Real-Time Analytics using Structured Streaming, Window-based analysis

### Community 4 - "Analytical Questions and Insights"
Cohesion: 0.22
Nodes (9): Analytical insights, Analytical Insights and Recommendations, Analytical questions, Evidence-based answers, Five Vs of Big Data, Practical recommendations, Problem Definition, Dataset Acquisition and Storage, Public large-scale dataset (+1 more)

### Community 5 - "University Project Guidelines"
Cohesion: 0.38
Nodes (3): Project instructions, University project guidelines, Big Data Analytics Final Project

### Community 6 - "Problem Boundaries"
Cohesion: 0.18
Nodes (11): Benchmark fairness, Data leakage, Data quality, EDA interpretation, Hadoop Streaming keys, HDFS data consistency, ML evaluation, Problem Boundaries (+3 more)

### Community 7 - "Tech Stack"
Cohesion: 0.25
Nodes (7): Data ingestion and HDFS, Data processing and visualization, Execution environment, Machine learning with MLlib, Performance benchmark, Python dependencies, Tech Stack

## Knowledge Gaps
- **13 isolated node(s):** `Executed Jupyter notebooks`, `Python exploratory visualizations`, `Combiner where appropriate`, `Five Vs of Big Data`, `Pandas` (+8 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 57 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Big Data Analytics Final Project` connect `University Project Guidelines` to `HDFS and Hadoop MapReduce`, `PySpark and Performance Comparison`, `Advanced Analytics Tracks`, `Analytical Questions and Insights`?**
  _High betweenness centrality (0.111) - this node is a cross-community bridge._
- **What connects `Executed Jupyter notebooks`, `Python exploratory visualizations`, `Combiner where appropriate` to the rest of the system?**
  _13 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `project.yml` be split into smaller, more focused modules?**
  _Cohesion score 0.07692307692307693 - nodes in this community are weakly interconnected._
- **Why does `Distributed Data Processing and Exploratory Data Analysis` connect `PySpark and Performance Comparison` to `HDFS and Hadoop MapReduce`, `University Project Guidelines`?**
  _High betweenness centrality (0.063) - this node is a cross-community bridge._
- **Why does `Advanced Analytics` connect `Advanced Analytics Tracks` to `PySpark and Performance Comparison`, `University Project Guidelines`?**
  _High betweenness centrality (0.061) - this node is a cross-community bridge._