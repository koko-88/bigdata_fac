---
name: verify
description: Run and verify the flight-delay project's Bash and Jupyter pipeline on the Ubuntu Hadoop and Spark VM. Use for ingestion, EDA, four-engine benchmark, or MLlib changes and for the final implementation audit.
---

# Verify the flight-delay pipeline

## Launch

Use the intended checkout on the Ubuntu project VM. Read `BDAFinal_Project.pdf` for acceptance criteria and `tech_stack.md` for Java and Hadoop configuration. Start from the repository root with a fresh HDFS root for each verification run.

```bash
source "${XDG_CONFIG_HOME:-$HOME/.config}/bigdata_fac/environment"
export BIGDATA_HDFS_ROOT="/user/$(id -un)/bigdata_fac/verify/$(date -u +%Y%m%dT%H%M%S)-$$/bts"
bash dev setup
bash dev doctor
bash dev run
```

The run is ready to drive when the doctor shows HDFS replication 1, one or more live DataNodes, and one or more running NodeManagers. The pipeline downloads the four production BTS archives and the airport lookup into the fresh HDFS root. It creates one local results directory per run. Give the benchmark exclusive use of the VM while it measures.

## Doctor

Run `bash dev doctor` if a run looks off. Check the pinned Python packages, HDFS URI, running YARN nodes, and the isolated project path. Record the checkout and revision with `git status --short --branch` and `git rev-parse HEAD`. During distributed work, confirm the Spark application IDs and the Hadoop Streaming job IDs in the logs.

## Drive

Run the ordered notebooks through `bash dev run` for the full journey. For interactive work, open the numbered notebooks from the repository root with the project Python 3.12 environment. Run Phase 1 before Phase 2 and Phase 2 before Phases 3 and 4. Read the [feature map](features/README.md) for commands and evidence for the intended feature.

## Evidence

Set `run_dir` to the exact results directory printed by the run. Preserve its `terminal.log`, `run.json`, executed notebooks, and per-engine logs under `benchmark/`. Use this directory for both the invocation and resulting state. Check notebook output cells and read the HDFS paths and counts that the run produced. A command exit, cached output, or an unexecuted notebook alone is insufficient.

## Cleanup

The run closes its own Jupyter kernels. Each distributed notebook or worker stops its Spark session. Keep the single-node Hadoop cluster available. After capturing evidence, remove just the verified HDFS directory under your own `bigdata_fac/verify/` prefix if this run created it, using `hdfs dfs -rm -r "$BIGDATA_HDFS_ROOT"`. Keep the local results directory and confirm its logs and executed notebooks remain readable.

## Helpers

Run `bash dev --help` for the three commands. `mapper.py` and `reducer.py` are the scripts used by the actual Streaming job. Keep the feature map current with `/maintain-verification-skill` when the workflow changes.
