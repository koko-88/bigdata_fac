# Graph Report - bigdata_fac  (2026-12-07)

## Corpus Check
- Corpus is ~80 words - fits in a single context window. You may not need a graph.

## Summary
- 47 nodes · 64 edges · 6 communities (5 shown, 1 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: host-agent usage unavailable. No external extraction backend was called.

## Community Hubs (Navigation)
- Project Phases and Deliverables
- HDFS and Hadoop MapReduce
- PySpark and Performance Comparison
- Advanced Analytics Tracks
- Analytical Questions and Insights
- University Project Guidelines

## God Nodes (most connected - your core abstractions)
1. `Big Data Analytics Final Project` - 8 edges
2. `Distributed Data Processing and Exploratory Data Analysis` - 6 edges
3. `Performance comparison` - 6 edges
4. `Final PDF report` - 6 edges
5. `Problem Definition, Dataset Acquisition and Storage` - 5 edges
6. `Analytical Insights and Recommendations` - 5 edges
7. `University project guidelines` - 5 edges
8. `PySpark DataFrames` - 4 edges
9. `Distributed Processing and Performance Evaluation` - 4 edges
10. `Same analytical task` - 4 edges

## Surprising Connections (you probably didn't know these)
- `Assignment-focused testing` --references--> `Big Data Analytics Final Project`  [EXTRACTED]
  AGENTS.md → BDAFinal_Project.pdf
- `Project instructions` --references--> `Big Data Analytics Final Project`  [EXTRACTED]
  AGENTS.md → BDAFinal_Project.pdf

## Hyperedges (group relationships)
- **Advanced analytics requires exactly one of the two tracks** — bdafinal_project_advanced_analytics, bdafinal_project_machine_learning_using_mllib, bdafinal_project_real_time_analytics_using_structured_streaming [EXTRACTED 1.00]
- **Compare four engines on the same analytical workload** — bdafinal_project_same_analytical_task, bdafinal_project_pandas, bdafinal_project_hadoop_mapreduce, bdafinal_project_pyspark_rdds, bdafinal_project_pyspark_dataframes [EXTRACTED 1.00]

## Communities (6 total, 1 thin omitted)

### Community 0 - "Project Phases and Deliverables"
Cohesion: 0.31
Nodes (9): Big Data Analytics Final Project, Deliverables and Submission, Distributed Data Processing and Exploratory Data Analysis, Distributed Processing and Performance Evaluation, Executed Jupyter notebooks, Final PDF report, Python exploratory visualizations, Reproducible source code (+1 more)

### Community 1 - "HDFS and Hadoop MapReduce"
Cohesion: 0.25
Nodes (9): Combiner where appropriate, Five Vs of Big Data, Hadoop MapReduce, Hadoop Streaming, HDFS, Public large-scale dataset, Python mapper, Python reducer (+1 more)

### Community 2 - "PySpark and Performance Comparison"
Cohesion: 0.28
Nodes (9): Data cleaning and preprocessing, Exploratory data analysis, Pandas, Performance comparison, PySpark DataFrames, PySpark implementation, PySpark RDDs, Same analytical task (+1 more)

### Community 3 - "Advanced Analytics Tracks"
Cohesion: 0.29
Nodes (7): Advanced Analytics, Machine Learning using MLlib, MLlib algorithm comparison, Model evaluation metrics, Processing latency, Real-Time Analytics using Structured Streaming, Window-based analysis

### Community 4 - "Analytical Questions and Insights"
Cohesion: 0.29
Nodes (7): Analytical insights, Analytical Insights and Recommendations, Analytical questions, Evidence-based answers, Practical recommendations, Problem Definition, Dataset Acquisition and Storage, Real-world problem

## Knowledge Gaps
- **13 isolated node(s):** `Real-world problem`, `Five Vs of Big Data`, `Python exploratory visualizations`, `Combiner where appropriate`, `Pandas` (+8 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 15 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Big Data Analytics Final Project` connect `Project Phases and Deliverables` to `Advanced Analytics Tracks`, `Analytical Questions and Insights`, `University Project Guidelines`?**
  _High betweenness centrality (0.438) - this node is a cross-community bridge._
- **What connects `Real-world problem`, `Five Vs of Big Data`, `Python exploratory visualizations` to the rest of the system?**
  _13 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Why does `Distributed Data Processing and Exploratory Data Analysis` connect `Project Phases and Deliverables` to `PySpark and Performance Comparison`?**
  _High betweenness centrality (0.249) - this node is a cross-community bridge._
- **Why does `Advanced Analytics` connect `Advanced Analytics Tracks` to `Project Phases and Deliverables`?**
  _High betweenness centrality (0.242) - this node is a cross-community bridge._