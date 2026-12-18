import subprocess
import sys
from pathlib import Path

import pytest

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"


def run_script(name, records, *options):
    return subprocess.run(
        [sys.executable, str(SCRIPTS / name), *options],
        input=records,
        text=True,
        capture_output=True,
        check=True,
    ).stdout


@pytest.mark.parametrize(
    ("delay", "expected"),
    [("0", "LAX:0\t1\t0\t1\n"), ("1", "LAX:0\t1\t1\t0\n")],
)
def test_mapper_counts_both_delay_classes(delay, expected):
    assert run_script("mapper.py", f"LAX,0,{delay}\n") == expected


def test_combiner_and_final_reducer_preserve_counts():
    partitions = ["LAX,0,0\nJFK,23,1\nLAX,1,1\n", "LAX,0,1\n\nLAX,0,1\nJFK,23,0\n"]
    combined = []
    for partition in partitions:
        mapped = run_script("mapper.py", partition)
        combined.extend(
            run_script(
                "reducer.py", "".join(sorted(mapped.splitlines(keepends=True)))
            ).splitlines(keepends=True)
        )
    output = run_script("reducer.py", "".join(sorted(combined)), "--csv")
    assert output.splitlines() == ["JFK,23\t2,1,1", "LAX,0\t3,2,1", "LAX,1\t1,1,0"]
