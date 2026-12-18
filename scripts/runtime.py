"""Shared setup for the notebooks: project paths, Hadoop CLI helpers, and Spark."""

import hashlib
import os
import subprocess
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
RUN_DIR = Path(os.environ.get("BIGDATA_RUN_DIR", PROJECT_ROOT / "runtime_logs"))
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
    os.environ.setdefault(
        "SPARK_LOCAL_DIRS", str(PROJECT_ROOT / "runtime_logs/spark-local")
    )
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
