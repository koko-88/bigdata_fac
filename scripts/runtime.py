"""Shared setup for the notebooks: project paths, HDFS helpers, and Spark."""

import csv
import hashlib
import os
import re
import subprocess
import sys
from datetime import UTC, datetime
from getpass import getuser
from pathlib import Path, PurePosixPath
from uuid import uuid4

PROJECT_ROOT = Path(__file__).resolve().parents[1]
RUN_DIR = Path(os.environ.get("BIGDATA_RUN_DIR", PROJECT_ROOT / "runtime_logs"))
RUNTIME_DIR = PROJECT_ROOT / "runtime_logs/runtime"
HADOOP_HOME = Path(os.environ.get("HADOOP_HOME", PROJECT_ROOT / ".dev/hadoop-3.5.0"))
JAVA_HOME = Path(os.environ.get("JAVA_HOME", PROJECT_ROOT / ".dev/jdk-17"))
HADOOP_CONF_DIR = Path(os.environ.get("HADOOP_CONF_DIR", HADOOP_HOME / "etc/hadoop"))
JAVA = JAVA_HOME / "bin/java.exe"

_CLASSPATH = [str(HADOOP_CONF_DIR)]
for _component in ("common", "hdfs", "yarn", "mapreduce"):
    _jars = HADOOP_HOME / "share/hadoop" / _component
    _CLASSPATH.extend(map(str, (_jars, _jars / "*", _jars / "lib/*")))


def hadoop_command(main, *arguments, extra_classpath=(), java_options=()):
    """Build the Java command line for a Hadoop class."""
    return [
        str(JAVA),
        "-Xmx512m",
        *java_options,
        f"-Dhadoop.home.dir={HADOOP_HOME}",
        "-Dhadoop.log.dir=" + str(RUNTIME_DIR),
        f"-Djava.library.path={HADOOP_HOME / 'bin'}",
        "-cp",
        os.pathsep.join([*_CLASSPATH, *extra_classpath]),
        main,
        *arguments,
    ]


def hdfs_command(*arguments):
    """Build the FsShell command line for hdfs dfs commands."""
    return hadoop_command("org.apache.hadoop.fs.FsShell", *arguments)


def hdfs_fsck_command(*arguments):
    """Build the DFSck command line for hdfs fsck."""
    return hadoop_command("org.apache.hadoop.hdfs.tools.DFSck", *arguments)


# Phase 1 ingestion helpers.
def hdfs_root():
    """Return the project HDFS root from fs.defaultFS and BIGDATA_HDFS_ROOT."""
    uri = subprocess.check_output(
        hadoop_command(
            "org.apache.hadoop.hdfs.tools.GetConf", "-confKey", "fs.defaultFS"
        ),
        text=True,
    ).strip()
    directory = PurePosixPath(
        os.environ.get(
            "BIGDATA_HDFS_ROOT", f"/user/{getuser()}/bigdata_fac/kaggle-flights-2018"
        )
    )
    if (
        not uri.startswith("hdfs://")
        or not directory.is_absolute()
        or ".." in directory.parts
        or directory == PurePosixPath("/")
    ):
        raise ValueError(
            "Expected an HDFS URI and a project directory below the HDFS root."
        )
    return f"{uri.rstrip('/')}{directory}"


def new_run_id():
    """Return a unique timestamped run id."""
    return f"{datetime.now(UTC):%Y%m%dT%H%M%S}-{uuid4().hex[:8]}"


def upload_file_to_hdfs(path, target):
    """Create the target folder and upload a local file with hdfs dfs -put -f."""
    folder = target.rsplit("/", 1)[0]
    subprocess.run(hdfs_command("-mkdir", "-p", folder), check=True)
    subprocess.run(hdfs_command("-put", "-f", Path(path).as_uri(), target), check=True)


def verify_hdfs_file(target):
    """Verify an HDFS file with checksum, fsck, and a checksum-verified read."""
    checksum = subprocess.check_output(
        hdfs_command("-checksum", target), text=True
    ).strip()
    _, algorithm, digest = checksum.split("\t")
    fsck = subprocess.run(
        hdfs_fsck_command(target, "-files", "-blocks"),
        check=False,
        capture_output=True,
        text=True,
    )
    corrupt_blocks = re.search(r"Corrupt blocks:\s+(\d+)", fsck.stdout)
    if (
        fsck.returncode
        or "Status: HEALTHY" not in fsck.stdout
        or not corrupt_blocks
        or corrupt_blocks.group(1) != "0"
    ):
        raise RuntimeError(
            f"HDFS fsck failed for {target}:\n{fsck.stdout}{fsck.stderr}"
        )
    subprocess.run(
        hdfs_command("-cat", target),
        stdout=subprocess.DEVNULL,
        check=True,
    )
    blocks = re.search(r"(\d+) block\(s\)", fsck.stdout).group(1)
    return {
        "hdfs_file": target,
        "blocks": int(blocks),
        "hdfs_checksum": f"{algorithm} {digest}",
        "fsck": "HEALTHY",
    }


def save_manifest(run_dir, run_id, root, sources):
    """Write run.csv atomically with the root and source HDFS paths."""
    run_dir = Path(run_dir)
    run_dir.mkdir(parents=True, exist_ok=True)
    manifest = run_dir / "run.csv"
    temporary = run_dir / f"run-{run_id}.tmp"
    with temporary.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("kind", "name", "path", "sha256", "schema"))
        writer.writerow(("root", run_id, root, "", ""))
        for name, target in sources.items():
            writer.writerow(("source", name, target, "", ""))
    temporary.replace(manifest)
    return manifest


# Phase 3 benchmark input parity checks.
def file_hash(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def hdfs_hash(path):
    with subprocess.Popen(
        hdfs_command("-cat", path), stdout=subprocess.PIPE
    ) as process:
        digest = hashlib.file_digest(process.stdout, "sha256").hexdigest()
        if process.wait():
            raise RuntimeError(f"Could not read {path} from HDFS")
    return digest


def start_spark(
    app_name, master="local[2]", memory="2g", shuffle_partitions=8, config=None
):
    """Point Spark at the local Hadoop install and return a SparkSession."""
    os.environ.setdefault("JAVA_HOME", str(JAVA_HOME))
    os.environ.setdefault("HADOOP_HOME", str(HADOOP_HOME))
    os.environ.setdefault("HADOOP_CONF_DIR", str(HADOOP_CONF_DIR))
    os.environ.setdefault("SPARK_LOCAL_IP", "127.0.0.1")
    os.environ.setdefault("SPARK_LOCAL_DIRS", str(RUNTIME_DIR / "spark-local"))
    os.environ["PYSPARK_PYTHON"] = sys.executable
    os.environ["PATH"] = os.pathsep.join(
        [
            str(HADOOP_HOME / "bin"),
            str(JAVA_HOME / "bin"),
            os.environ.get("PATH", ""),
        ]
    )

    from pyspark.sql import SparkSession

    builder = (
        SparkSession.builder.master(master)
        .appName(app_name)
        .config("spark.driver.memory", memory)
        .config("spark.sql.shuffle.partitions", str(shuffle_partitions))
        .config("spark.ui.enabled", "false")
        .config("spark.ui.showConsoleProgress", "false")
    )
    for key, value in (config or {}).items():
        builder = builder.config(key, value)
    return builder.getOrCreate()
