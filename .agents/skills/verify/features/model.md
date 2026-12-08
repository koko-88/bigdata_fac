# Evaluate arrival-delay models

The fourth notebook trains logistic regression and gradient-boosted trees on January and February, selects cutoffs in March, and evaluates both and the baseline on the April holdout.

## Sub-features

- Inspect the temporal splits, class counts, and frozen March cutoffs.
- Read the baseline and both classifiers' April confusion counts, accuracy, macro-F1, and delayed precision and recall.

## How to get to it (user POV)

Run the full pipeline or run `04_machine_learning.ipynb` after Phase 2.

## Driving it with Bash and Jupyter

```bash
grep -E 'training|validation|March threshold|April holdout|April macro-F1' "$run_dir/terminal.log"
```

Read the executed notebook's April scores. For each of its three rows, compare the sum of true negatives and false positives with the April on-time count. Compare the sum of false negatives and true positives with the April delayed count. Record the cutoff lines, the three score rows, and the YARN application ID.

## Gotchas

The cohort contains completed, non-diverted flights with a known arrival flag. The encoders and medians learn from training only. For a missing departure delay, the baseline scores on-time and the models use the training median.
