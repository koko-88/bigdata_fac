#!/usr/bin/env bash
set -e -o pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

usage() {
    cat <<'EOF'
Usage: bash dev [hadoop | python | setup | doctor | run]

Run in Ubuntu 24.04. The first setup may request sudo for missing Ubuntu packages.

  hadoop  Install and start the local HDFS and YARN cluster.
  python  Create the Python 3.12 environment and install project packages.
  setup   Prepare Hadoop and Python.
  doctor  Check the environment and the running cluster without changing them.
  run     Set up and run all four notebooks. This is the default.

Each run preserves executed notebooks and terminal logs in a new results folder.
EOF
}

case "${1:-run}" in
    -h|--help) usage; exit 0 ;;
    hadoop|python|setup|doctor|run) action=${1:-run} ;;
    *) usage >&2; exit 2 ;;
esac
if (( $# > 1 )); then usage >&2; exit 2; fi

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

environment="${XDG_CONFIG_HOME:-$HOME/.config}/bigdata_fac/environment"
if [[ -r "$environment" ]]; then
    source "$environment"
fi
set -u
[[ "$(uname -s)" == Linux ]] || fail "Run bash dev in an Ubuntu terminal."
state="$PWD/.dev"
hadoop_version=3.5.0
managed_hadoop=0
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-$(dpkg --print-architecture)}"
if [[ -z "${HADOOP_CONF_DIR:-}" ]]; then
    managed_hadoop=1
    export HADOOP_HOME="$state/hadoop-$hadoop_version"
    export HADOOP_CONF_DIR="$HADOOP_HOME/etc/hadoop"
    export HADOOP_MAPRED_HOME="$HADOOP_HOME"
    export BIGDATA_DEV_STATE="$state"
    export HADOOP_PID_DIR="$state/pids" YARN_PID_DIR="$state/pids"
    export HADOOP_LOG_DIR="$state/logs" YARN_LOG_DIR="$state/logs"
    export HADOOP_HEAPSIZE_MAX=512m
fi
if [[ -n "${HADOOP_HOME:-}" ]]; then
    export PATH="$HADOOP_HOME/bin:$HADOOP_HOME/sbin:$PATH"
fi
export PYTHONDONTWRITEBYTECODE=1
export PATH="$PWD/.venv/bin:$JAVA_HOME/bin:$PATH"
export PYTHONPATH="$PWD/scripts${PYTHONPATH:+:$PYTHONPATH}"
python="$PWD/.venv/bin/python"
packages=(
    'pyspark[ml]==4.3.0' 'pandas==2.3.3' 'plotly==6.6.0'
    'seaborn==0.13.2' 'matplotlib==3.10.8' 'nbclient==0.11.0' 'ipykernel==7.4.0'
)

install_ubuntu_packages() {
    (( $# )) || return 0
    local -a apt=(apt-get)
    if (( EUID != 0 )); then
        command -v sudo >/dev/null || fail "Install missing Ubuntu packages: $*"
        apt=(sudo apt-get)
    fi
    "${apt[@]}" update
    "${apt[@]}" install -y "$@"
}

prepare_prerequisites() {
    local -a missing=()
    if [[ "$action" != python && ! -x "$JAVA_HOME/bin/java" ]]; then
        missing+=(openjdk-17-jdk)
    fi
    if [[ "$action" != hadoop ]] && ! python3.12 -c 'import ensurepip' 2>/dev/null; then
        missing+=(python3.12 python3.12-venv)
    fi
    if [[ "$action" != python && "$managed_hadoop" == 1 && ! -x "$HADOOP_HOME/bin/hadoop" ]]; then
        command -v curl >/dev/null || missing+=(curl)
        if [[ "$action" == hadoop ]] && ! command -v python3.12 >/dev/null; then
            missing+=(python3.12)
        fi
    fi
    install_ubuntu_packages "${missing[@]}"
}

write_hadoop_config() {
    python3.12 - "$1" <<'PY'
import sys
from pathlib import Path
from xml.etree.ElementTree import Element, ElementTree, SubElement, indent

settings = {
    "core-site.xml": {
        "fs.defaultFS": "hdfs://127.0.0.1:19000",
        "hadoop.tmp.dir": "${env.BIGDATA_DEV_STATE}/data",
    },
    "hdfs-site.xml": {
        "dfs.replication": "1",
        "dfs.namenode.name.dir": "file://${hadoop.tmp.dir}/dfs/name",
        "dfs.datanode.data.dir": "file://${hadoop.tmp.dir}/dfs/data",
        "dfs.namenode.http-address": "127.0.0.1:19870",
        "dfs.datanode.hostname": "127.0.0.1",
        "dfs.datanode.address": "127.0.0.1:19866",
        "dfs.datanode.http.address": "127.0.0.1:19864",
        "dfs.datanode.ipc.address": "127.0.0.1:19867",
    },
    "mapred-site.xml": {
        "mapreduce.framework.name": "yarn",
        "mapreduce.application.classpath": (
            "$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/*:"
            "$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/lib/*"
        ),
    },
    "yarn-site.xml": {
        "yarn.resourcemanager.hostname": "127.0.0.1",
        "yarn.resourcemanager.scheduler.address": "127.0.0.1:18030",
        "yarn.resourcemanager.resource-tracker.address": "127.0.0.1:18031",
        "yarn.resourcemanager.address": "127.0.0.1:18032",
        "yarn.resourcemanager.admin.address": "127.0.0.1:18033",
        "yarn.resourcemanager.webapp.address": "127.0.0.1:18088",
        "yarn.nodemanager.hostname": "127.0.0.1",
        "yarn.nodemanager.bind-host": "127.0.0.1",
        "yarn.nodemanager.localizer.address": "127.0.0.1:18040",
        "yarn.nodemanager.webapp.address": "127.0.0.1:18042",
        "yarn.nodemanager.resource.memory-mb": "4096",
        "yarn.nodemanager.aux-services": "mapreduce_shuffle",
        "mapreduce.shuffle.port": "19562",
        "yarn.nodemanager.env-whitelist": (
            "JAVA_HOME,HADOOP_COMMON_HOME,HADOOP_HDFS_HOME,HADOOP_CONF_DIR,"
            "CLASSPATH_PREPEND_DISTCACHE,HADOOP_YARN_HOME,HADOOP_HOME,PATH,"
            "LANG,TZ,HADOOP_MAPRED_HOME,BIGDATA_DEV_STATE"
        ),
    },
}
for name, properties in settings.items():
    configuration = Element("configuration")
    for name_of_property, value in properties.items():
        prop = SubElement(configuration, "property")
        SubElement(prop, "name").text = name_of_property
        SubElement(prop, "value").text = value
    indent(configuration)
    ElementTree(configuration).write(Path(sys.argv[1]) / name, encoding="utf-8", xml_declaration=True)
PY
}

install_hadoop() (
    local artifact="hadoop-$hadoop_version" digest download
    case "$(uname -m)" in
        x86_64) digest=04ab94496cc00c8b7a28d03f6308eff8d2a4e7f37a9da5e8e086e4d6fc990e7a94d661908f6a6136039536efb362614b8aecdef185b5fb8ed588f0b152c7aa16 ;;
        aarch64) artifact+=-aarch64
                 digest=feaa20fea4709050ee993aae23b05720383a0d65aeda97c68d042e52564e8e77a83196a5a6973abdc690a1e600a73308ade56ccf9baeec231d1cf0810703430f ;;
        *) fail "Hadoop bootstrap supports x86_64 and aarch64 Ubuntu." ;;
    esac
    [[ ! -e "$HADOOP_HOME" ]] || fail "Incomplete Hadoop installation at $HADOOP_HOME."
    download=$(mktemp -d "$state/hadoop.XXXXXXXX")
    [[ "$download" == "$state"/hadoop.* ]] || fail "Invalid Hadoop download directory."
    trap 'rm -rf -- "$download"' EXIT
    curl -fL --retry 3 -o "$download/hadoop.tar.gz" \
        "https://archive.apache.org/dist/hadoop/common/hadoop-$hadoop_version/$artifact.tar.gz"
    printf '%s  %s\n' "$digest" "$download/hadoop.tar.gz" | sha512sum --check --status ||
        fail "Hadoop download failed SHA-512 verification."
    mkdir "$download/install"
    tar -xzf "$download/hadoop.tar.gz" --strip-components=1 -C "$download/install"
    [[ -x "$download/install/bin/hadoop" ]] || fail "The Hadoop archive is incomplete."
    write_hadoop_config "$download/install/etc/hadoop"
    mv -T -- "$download/install" "$HADOOP_HOME"
)

check_hadoop() {
    [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/java" ]] ||
        fail "OpenJDK 17 is missing. Run bash dev setup or set JAVA_HOME."
    "$JAVA_HOME/bin/java" -version 2>&1 | grep -E '^openjdk version "17[."]' ||
        fail "Expected OpenJDK 17."
    [[ -n "${HADOOP_CONF_DIR:-}" && -f "$HADOOP_CONF_DIR/core-site.xml" ]] ||
        fail "Hadoop configuration is missing. Run bash dev hadoop."
    for tool in hadoop hdfs yarn mapred; do
        command -v "$tool" >/dev/null || fail "$tool is missing from PATH."
    done
    local version
    version=$(hadoop version) || fail "Could not run Hadoop."
    [[ "${version%%$'\n'*}" == "Hadoop $hadoop_version" ]] || fail "Expected Hadoop $hadoop_version."
    printf '%s\n' "${version%%$'\n'*}"
    local uri
    uri=$(hdfs getconf -confKey fs.defaultFS)
    [[ "$uri" == hdfs://* ]] || fail "Expected an HDFS cluster, found $uri."
    [[ "$(hdfs getconf -confKey dfs.replication)" == 1 ]] || fail "Expected HDFS replication factor 1."
    printf 'HDFS %s, replication 1\n' "$uri"
}

check_python() {
    [[ -x "$python" ]] || fail "Missing project environment. Run bash dev setup."
    "$python" -c 'from pipeline import require_project_kernel; require_project_kernel()'
    "$python" --version
}

check_packages() {
    "$python" - "${packages[@]}" <<'PY'
import sys
from importlib.metadata import version

for requirement in sys.argv[1:]:
    distribution, expected = requirement.split("==")
    name = distribution.split("[")[0]
    actual = version(name)
    if actual != expected:
        sys.exit(f"Expected {name} {expected}, found {actual}. Run bash dev setup.")
    print(f"{name} {actual}")
PY
    "$python" -m pip check
}

cluster_status() {
    local safe_mode nodes datanodes
    safe_mode=$(timeout 12 hdfs dfsadmin -safemode get 2>&1) || return 1
    [[ "$safe_mode" == *"Safe mode is OFF"* ]] || return 1
    datanodes=$(timeout 12 hdfs dfsadmin -report -live 2>&1) || return 1
    [[ "$datanodes" =~ Live\ datanodes\ \([1-9][0-9]*\) ]] || return 1
    nodes=$(timeout 12 yarn node -list -states RUNNING 2>&1) || return 1
    [[ "$nodes" =~ Total\ Nodes:[[:space:]]*[1-9] ]] || return 1
    printf '%s\n' "$safe_mode"
    printf '%s\n' "$datanodes" | grep 'Live datanodes'
    printf '%s\n' "$nodes" | grep 'Total Nodes:'
}

daemon_running() {
    local status
    # Hadoop 3.5.0 can return zero when a daemon is stopped.
    status=$("$1" --daemon status "$2" 9>&-) && [[ "$status" == "$2 is running as process "* ]]
}

setup_python() {
    if [[ ! -x "$python" || ! -f .venv/pyvenv.cfg ]]; then
        python3.12 -m venv .venv
    fi
    check_python
    if ! check_packages >/dev/null 2>&1; then
        "$python" -m pip --version >/dev/null 2>&1 || "$python" -m ensurepip --upgrade
        "$python" -m pip install --disable-pip-version-check "${packages[@]}"
        check_packages
    fi
    "$python" -m ipykernel install --sys-prefix --name bigdata-fac \
        --display-name 'Python 3.12 (bigdata_fac)' --env PYTHONPATH "$PWD/scripts" \
        --env JAVA_HOME "$JAVA_HOME" --env HADOOP_CONF_DIR "$HADOOP_CONF_DIR" \
        --env BIGDATA_DEV_STATE "${BIGDATA_DEV_STATE:-}" --env PATH "$PATH"
}

setup_hadoop() {
    if [[ "$managed_hadoop" == 1 ]]; then
        [[ -x "$HADOOP_HOME/bin/hadoop" ]] || install_hadoop
        mkdir -p "$HADOOP_PID_DIR" "$HADOOP_LOG_DIR"
    fi
    check_hadoop
    if [[ "$managed_hadoop" == 1 && ! -f "$state/data/dfs/name/current/VERSION" ]]; then
        [[ "$(hdfs getconf -confKey dfs.namenode.name.dir)" == "file://$state/data/dfs/name" ]] ||
            fail "Refusing to initialize HDFS outside the project state directory."
        [[ ! -e "$state/data/dfs/data/current" ]] ||
            fail "HDFS DataNode data exists without NameNode metadata. Restore the NameNode metadata."
        hdfs namenode -format -nonInteractive
    fi
    daemon_running hdfs namenode || hdfs --daemon start namenode 9>&-
    daemon_running hdfs datanode || hdfs --daemon start datanode 9>&-
    daemon_running yarn resourcemanager || yarn --daemon start resourcemanager 9>&-
    daemon_running yarn nodemanager || yarn --daemon start nodemanager 9>&-
    local deadline=$((SECONDS + 120))
    until cluster_status; do
        (( SECONDS < deadline )) || fail "HDFS or YARN is still unavailable. Check ${HADOOP_LOG_DIR:-the Hadoop logs}."
        sleep 3
    done
    if [[ "$managed_hadoop" == 1 ]]; then
        daemon_running hdfs namenode && daemon_running hdfs datanode &&
        daemon_running yarn resourcemanager && daemon_running yarn nodemanager ||
            fail "A project Hadoop daemon exited. Check $HADOOP_LOG_DIR and the local Hadoop ports."
    fi
}

if [[ "$action" == doctor ]]; then
    check_hadoop
    check_python
    check_packages
    cluster_status || fail "HDFS or YARN is unavailable. Run bash dev setup or check the daemon logs."
    "$python" -c 'from pipeline import hdfs_root; print(f"Project input root {hdfs_root()}")'
    exit 0
fi

[[ ! -L "$state" ]] || fail "Project state must be a directory inside this checkout."
mkdir -p "$state"
exec 9>"$state/setup.lock"
flock 9
prepare_prerequisites
case "$action" in
    hadoop) setup_hadoop ;;
    python) setup_python ;;
    setup|run) setup_hadoop; setup_python ;;
esac
[[ "$action" == run ]] || exit 0
mkdir -p results
BIGDATA_RESULTS_DIR=$(mktemp -d "$PWD/results/$(date -u +%Y%m%dT%H%M%S)-XXXXXXXX")
export BIGDATA_RESULTS_DIR
"$python" -u -m pipeline notebooks 2>&1 | tee "$BIGDATA_RESULTS_DIR/terminal.log"
