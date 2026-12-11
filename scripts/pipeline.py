"""Shared runtime for the four notebooks and their benchmark processes."""

import argparse
import csv
import hashlib
import os
import subprocess
import sys
from datetime import datetime, timezone
from getpass import getuser
from pathlib import Path, PurePosixPath
from tempfile import NamedTemporaryFile
from uuid import uuid4


SCRIPTS_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPTS_DIR.parent


# Dataset and run state
AIRPORT_FILE = "L_AIrport_ID.csv"
MONTHS = (1, 2, 3, 4)
HEADER = """
Year Quarter Month DayofMonth DayOfWeek FlightDate Reporting_Airline DOT_ID_Reporting_Airline
IATA_CODE_Reporting_Airline Tail_Number Flight_Number_Reporting_Airline OriginAirportID OriginAirportSeqID
OriginCityMarketID Origin OriginCityName OriginState OriginStateFips OriginStateName OriginWac DestAirportID
DestAirportSeqID DestCityMarketID Dest DestCityName DestState DestStateFips DestStateName DestWac
CRSDepTime DepTime DepDelay DepDelayMinutes DepDel15 DepartureDelayGroups DepTimeBlk TaxiOut WheelsOff WheelsOn
TaxiIn CRSArrTime ArrTime ArrDelay ArrDelayMinutes ArrDel15 ArrivalDelayGroups ArrTimeBlk Cancelled CancellationCode
Diverted CRSElapsedTime ActualElapsedTime AirTime Flights Distance DistanceGroup CarrierDelay WeatherDelay NASDelay
SecurityDelay LateAircraftDelay FirstDepTime TotalAddGTime LongestAddGTime DivAirportLandings DivReachedDest
DivActualElapsedTime DivArrDelay DivDistance Div1Airport Div1AirportID Div1AirportSeqID Div1WheelsOn Div1TotalGTime
Div1LongestGTime Div1WheelsOff Div1TailNum Div2Airport Div2AirportID Div2AirportSeqID Div2WheelsOn Div2TotalGTime
Div2LongestGTime Div2WheelsOff Div2TailNum Div3Airport Div3AirportID Div3AirportSeqID Div3WheelsOn Div3TotalGTime
Div3LongestGTime Div3WheelsOff Div3TailNum Div4Airport Div4AirportID Div4AirportSeqID Div4WheelsOn Div4TotalGTime
Div4LongestGTime Div4WheelsOff Div4TailNum Div5Airport Div5AirportID Div5AirportSeqID Div5WheelsOn Div5TotalGTime
Div5LongestGTime Div5WheelsOff Div5TailNum
""".split() + [""]


def csv_name(month):
    return f"On_Time_Reporting_Carrier_On_Time_Performance_(1987_present)_2024_{month}.csv"


def new_run_id():
    return f"{datetime.now(timezone.utc):%Y%m%dT%H%M%S}-{uuid4().hex[:8]}"


def results_dir():
    return PROJECT_ROOT / os.environ.get("BIGDATA_RESULTS_DIR", "results")


def load_run():
    record = {"sources": {}}
    with (results_dir() / "run.csv").open(encoding="utf-8", newline="") as source:
        rows = csv.reader(source)
        next(rows)
        for kind, name, path, digest, departures, delayed in rows:
            if kind == "root":
                record.update(root=path, run_id=name)
            elif kind == "source":
                record["sources"][name] = {"hdfs_file": path, "csv_sha256": digest}
            elif kind == "clean":
                record["clean_path"] = path
            elif kind == "benchmark":
                record.setdefault("staged", {})[name] = (path, (int(departures), int(delayed)))
    return record


def save_run(record):
    directory = results_dir()
    directory.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(mode="w", encoding="utf-8", newline="", dir=directory, delete=False) as target:
        temporary = Path(target.name)
        writer = csv.writer(target)
        writer.writerow(("kind", "name", "path", "sha256", "departures", "delayed"))
        writer.writerow(("root", record["run_id"], record["root"], "", "", ""))
        for name, source in record["sources"].items():
            writer.writerow(("source", name, source["hdfs_file"], source["csv_sha256"], "", ""))
        if "clean_path" in record:
            writer.writerow(("clean", "", record["clean_path"], "", "", ""))
        for name, (path, totals) in record.get("staged", {}).items():
            writer.writerow(("benchmark", name, path, "", *totals))
    temporary.replace(directory / "run.csv")


# HDFS
DEFAULT_HADOOP_HOME = PROJECT_ROOT / ".dev/hadoop-3.5.0"


def hadoop_command(main_class, *arguments):
    home = Path(os.environ.get("HADOOP_HOME") or DEFAULT_HADOOP_HOME)
    java = Path(os.environ.get("JAVA_HOME") or PROJECT_ROOT / ".dev/jdk-17") / "bin/java.exe"
    if not java.is_file():
        raise FileNotFoundError(f"Java is missing at {java}. Run .\\dev.ps1 setup or set JAVA_HOME.")

    classpath = os.environ.get("BIGDATA_HADOOP_CLASSPATH")
    if not classpath:
        conf = Path(os.environ.get("HADOOP_CONF_DIR") or home / "etc/hadoop")
        if not (conf / "core-site.xml").is_file():
            raise FileNotFoundError(f"Hadoop configuration is missing at {conf}. Run .\\dev.ps1 setup.")
        entries = [str(conf)]
        for component in ("common", "hdfs", "yarn", "mapreduce"):
            folder = home / "share/hadoop" / component
            entries.extend((str(folder), str(folder / "*"), str(folder / "lib/*")))
        classpath = os.pathsep.join(entries)

    return [
        str(java), "-Xmx512m", f"-Dhadoop.home.dir={home}",
        f"-Djava.library.path={home / 'bin'}", "-cp", classpath,
        main_class, *arguments,
    ]


def hdfs_command(*arguments):
    return hadoop_command("org.apache.hadoop.fs.FsShell", *arguments)


def streaming_command(*arguments):
    home = Path(os.environ.get("HADOOP_HOME") or DEFAULT_HADOOP_HOME)
    jar = home / "share/hadoop/tools/lib/hadoop-streaming-3.5.0.jar"
    return hadoop_command("org.apache.hadoop.util.RunJar", str(jar), *arguments)


def hdfs_root():
    command = hadoop_command("org.apache.hadoop.hdfs.tools.GetConf", "-confKey", "fs.defaultFS")
    uri = subprocess.check_output(command, text=True).strip()
    if not uri.startswith("hdfs://"):
        raise ValueError(f"Expected HDFS, found {uri}")
    directory = os.environ.get("BIGDATA_HDFS_ROOT", f"/user/{getuser()}/bigdata_fac/bts")
    path = PurePosixPath(directory)
    if not path.is_absolute() or ".." in path.parts or not directory.strip("/"):
        raise ValueError("BIGDATA_HDFS_ROOT must be an absolute HDFS directory below /")
    return f"{uri.rstrip('/')}/{str(path).lstrip('/')}"


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def hdfs_hash(path):
    with subprocess.Popen(hdfs_command("-cat", path), stdout=subprocess.PIPE) as process:
        digest = hashlib.file_digest(process.stdout, "sha256").hexdigest()
        if process.wait():
            raise RuntimeError(f"Could not read {path} from HDFS")
    return digest


# Project Python and Spark on YARN
CLEAN_FLIGHT_SCHEMA = """
OriginAirportID INT, FlightDate DATE, Reporting_Airline STRING, DestAirportID INT, FlightDay INT,
Cancelled INT, Diverted INT, DepDel15 INT, ArrDel15 INT, DepDelay DOUBLE, ArrDelay DOUBLE, TaxiOut DOUBLE,
Distance DOUBLE, CRSElapsedTime DOUBLE, CRSDepMinute INT, CRSArrMinute INT, CRSDepHour INT, CRSArrHour INT,
OriginDescription STRING
"""


def read_clean_flights(spark, path):
    from pyspark.sql.types import StringType, StructField, StructType

    reader = (
        spark.read.option("header", True).option("enforceSchema", False)
        .option("escape", '"').option("multiLine", True).option("mode", "FAILFAST")
    )
    # Month is a directory partition. Use the file header for the order of all other fields.
    columns = reader.csv(path).columns
    typed_fields = {field.name: field for field in StructType.fromDDL(CLEAN_FLIGHT_SCHEMA)}
    missing = typed_fields.keys() - set(columns)
    if missing:
        raise ValueError(f"Clean flight CSV is missing required columns: {', '.join(sorted(missing))}")
    extra_types = {field.name: field for field in StructType.fromDDL("Year INT, CRSDepTime INT, CRSArrTime INT")}
    typed_fields.update(extra_types)
    schema = StructType([
        typed_fields.get(name, StructField(name, StringType()))
        for name in columns if name != "Month"
    ])
    return reader.schema(schema).csv(path)


SPARK_SETTINGS = {
    "spark.submit.deployMode": "client",
    "spark.yarn.submit.file.replication": "1",
    "spark.yarn.am.memory": "512m",
    "spark.dynamicAllocation.enabled": "false",
    "spark.executor.instances": "1",
    "spark.executor.cores": "2",
    "spark.executor.memory": "1g",
    "spark.driver.memory": "768m",
    "spark.sql.shuffle.partitions": "12",
    "spark.ui.showConsoleProgress": "false",
}


def require_project_kernel():
    venv = (PROJECT_ROOT / ".venv").resolve()
    if sys.version_info[:2] != (3, 12) or Path(sys.prefix).resolve() != venv:
        raise RuntimeError("Use the project's Python 3.12 .venv kernel.")


def spark_session(name):
    from pyspark.sql import SparkSession

    os.environ["PYSPARK_PYTHON"] = sys.executable
    spark = (
        SparkSession.builder.master("yarn").appName(name)
        .config(map={
            **SPARK_SETTINGS,
            "spark.pyspark.python": sys.executable,
            "spark.executorEnv.PYTHONPATH": str(SCRIPTS_DIR),
        })
        .getOrCreate()
    )
    if not spark.sparkContext.applicationId.startswith("application_"):
        spark.stop()
        raise RuntimeError("Spark did not start a YARN application")
    return spark


# Benchmark subprocesses
BENCHMARK_KEYS = ["airport_id", "scheduled_hour"]
BENCHMARK_COLUMNS = [*BENCHMARK_KEYS, "departures", "delayed"]


def pandas_counts(source, output):
    import pandas as pd

    rows = pd.read_csv(
        source, header=None, names=[*BENCHMARK_KEYS, "delayed"],
        dtype={"airport_id": "int32", "scheduled_hour": "int8", "delayed": "int8"},
    )
    counts = rows.groupby(BENCHMARK_KEYS, as_index=False).agg(
        departures=("delayed", "size"), delayed=("delayed", "sum"),
    )
    counts.to_csv(output, index=False, header=False)


def input_pair(line):
    airport, hour, delayed = map(int, line.split(","))
    return (airport, hour), (1, delayed)


def spark_counts(engine, source, output):
    from pyspark.sql import functions as F

    spark = spark_session(f"bigdata_fac-{engine}")
    try:
        print("YARN", spark.sparkContext.applicationId, flush=True)
        if engine == "Spark RDD":
            pairs = spark.sparkContext.textFile(source).map(input_pair)
            counts = pairs.reduceByKey(lambda left, right: (left[0] + right[0], left[1] + right[1]))
            counts.map(lambda row: ",".join(map(str, row[0] + row[1]))).saveAsTextFile(output)
        else:
            departures = (
                spark.read.schema("airport_id INT, scheduled_hour INT, delayed INT")
                .option("mode", "FAILFAST").csv(source)
            )
            counts = departures.groupBy(*BENCHMARK_KEYS).agg(
                F.count("*").alias("departures"), F.sum("delayed").alias("delayed"),
            )
            counts.select(*BENCHMARK_COLUMNS).write.csv(output)
    finally:
        spark.stop()


# Notebook execution
NOTEBOOKS = (
    "01_data_ingestion.ipynb",
    "02_data_processing_eda.ipynb",
    "03_performance_benchmark.ipynb",
    "04_machine_learning.ipynb",
)


def run_notebooks(notebook_names=NOTEBOOKS):
    import nbformat
    from jupyter_client import KernelManager
    from jupyter_client.kernelspec import KernelSpecManager
    from nbclient import NotebookClient

    directory = results_dir()
    directory.mkdir(parents=True, exist_ok=True)
    print(f"Results folder: {directory}", flush=True)
    kernel_specs = KernelSpecManager(kernel_dirs=[str(Path(sys.prefix) / "share/jupyter/kernels")])
    for name in notebook_names:
        print(f"\nRunning {name}", flush=True)
        notebook = nbformat.read(PROJECT_ROOT / "notebooks" / name, as_version=4)
        for cell in notebook.cells:
            if cell.cell_type == "code":
                cell.outputs = []
                cell.execution_count = None
        diagnostics = directory / name.replace(".ipynb", ".log")

        def log_cell(cell, **_):
            if cell.cell_type == "markdown" and cell.source.startswith("## "):
                heading = cell.source.splitlines()[0].removeprefix("## ")
                print(f"  {heading}", flush=True)

        def log_outputs(cell, **_):
            for output in cell.get("outputs", []):
                if output.output_type == "stream" and output.name == "stdout":
                    print(output.text, end="", flush=True)

        kernel = KernelManager(kernel_name="bigdata-fac", kernel_spec_manager=kernel_specs)
        client = NotebookClient(
            notebook, km=kernel, timeout=3600, on_cell_start=log_cell, on_cell_executed=log_outputs,
        )
        try:
            client.execute(cwd=str(PROJECT_ROOT), cleanup_kc=True)
        finally:
            with diagnostics.open("w", encoding="utf-8") as log:
                for cell in notebook.cells:
                    if cell.cell_type != "code":
                        continue
                    for output in cell.outputs[:]:
                        if output.output_type == "stream" and output.name == "stderr":
                            log.write(output.text)
                            cell.outputs.remove(output)
            nbformat.write(notebook, directory / name)
        print(f"Saved {name}", flush=True)
    print(f"Completed {len(notebook_names)} notebooks.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("notebooks")
    benchmark = commands.add_parser("benchmark")
    benchmark.add_argument("engine", choices=("Pandas", "Spark RDD", "Spark DataFrame"))
    benchmark.add_argument("source")
    benchmark.add_argument("output")
    args = parser.parse_args()
    require_project_kernel()
    if args.command == "notebooks":
        run_notebooks()
    elif args.engine == "Pandas":
        pandas_counts(args.source, args.output)
    else:
        spark_counts(args.engine, args.source, args.output)
