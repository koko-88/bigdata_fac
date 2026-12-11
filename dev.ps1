param([string]$Action = 'run')

$ErrorActionPreference = 'Stop'

if ($Action -in @('help', '-h', '--help', '-?')) {
    Write-Host 'Usage: .\dev.ps1 [hdfs | hadoop | python | setup | doctor | run]'
    return
}
if ($Action -notin @('hdfs', 'hadoop', 'python', 'setup', 'doctor', 'run')) {
    throw "Unknown command '$Action'. Run .\dev.ps1 --help."
}
if ($PSVersionTable.PSVersion -lt [version]'7.2') {
    $candidates = @(
        (Get-Command pwsh.exe -CommandType Application -All -ErrorAction SilentlyContinue).Source
        (Join-Path $env:ProgramFiles 'PowerShell/7/pwsh.exe')
        (Join-Path $env:USERPROFILE '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')
    )
    foreach ($pwshPath in ($candidates | Select-Object -Unique)) {
        if (-not $pwshPath -or -not (Test-Path -LiteralPath $pwshPath -PathType Leaf)) { continue }
        $version = & $pwshPath -NoProfile -NonInteractive -Command '$PSVersionTable.PSVersion.ToString()' 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $version -or [version]$version -lt [version]'7.2') { continue }
        Write-Host "Continuing in PowerShell $version."
        & $pwshPath -NoProfile -File $PSCommandPath $Action
        exit $LASTEXITCODE
    }
    throw 'Install PowerShell 7.2 or later and run this command again.'
}
$PSNativeCommandUseErrorActionPreference = $false

if (-not $IsWindows -or [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'Use PowerShell 7 on Windows x64.'
}

$state = Join-Path $PSScriptRoot '.dev'
$venv = Join-Path $PSScriptRoot '.venv'
$python = Join-Path $venv 'Scripts/python.exe'
$scripts = Join-Path $PSScriptRoot 'scripts'
$hadoopVersion = '3.5.0'
$managed = -not $env:HADOOP_CONF_DIR -or $env:HADOOP_CONF_DIR -eq (Join-Path $state "hadoop-$hadoopVersion/etc/hadoop")
$packages = @(
    'pyspark[ml]==4.3.0', 'pandas==2.3.3', 'plotly==6.6.0', 'seaborn==0.13.2',
    'matplotlib==3.10.8', 'nbclient==0.11.0', 'ipykernel==7.4.0'
)
$services = [ordered]@{
    namenode = 'org.apache.hadoop.hdfs.server.namenode.NameNode'
    datanode = 'org.apache.hadoop.hdfs.server.datanode.DataNode'
    resourcemanager = 'org.apache.hadoop.yarn.server.resourcemanager.ResourceManager'
    nodemanager = 'org.apache.hadoop.yarn.server.nodemanager.NodeManager'
}
$logs = Join-Path $state 'logs'
$pidDir = Join-Path $state 'pids'

function Invoke-Checked([string]$program, [string[]]$arguments) {
    & $program @arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$(Split-Path -Leaf $program) $($arguments -join ' ') exited with code $LASTEXITCODE."
    }
}

function Get-Archive([string]$fileName, [string]$url, [string]$algorithm, [string]$digest) {
    $folder = (New-Item -ItemType Directory -Path (Join-Path $state 'downloads') -Force).FullName
    $archive = Join-Path $folder $fileName
    if (Test-Path -LiteralPath $archive) {
        if ((Get-FileHash -LiteralPath $archive -Algorithm $algorithm).Hash -eq $digest) { return $archive }
        throw "Checksum mismatch for $archive. Remove that download before retrying."
    }
    $partial = "$archive.partial"
    Write-Host "Downloading $fileName"
    Invoke-Checked curl.exe @('--fail', '--location', '--silent', '--show-error',
        '--connect-timeout', '20', '--max-time', '600', '--retry', '2', '--output', $partial, $url)
    if ((Get-FileHash -LiteralPath $partial -Algorithm $algorithm).Hash -ne $digest) {
        throw "Checksum mismatch for $partial."
    }
    Move-Item -LiteralPath $partial -Destination $archive
    return $archive
}

function Remove-StagingDirectory([string]$path) {
    $resolved = (Resolve-Path -LiteralPath $path).ProviderPath
    $parent = (Resolve-Path -LiteralPath $state).ProviderPath
    if ((Split-Path -Parent $resolved) -ne $parent -or (Split-Path -Leaf $resolved) -notlike 'install-*') {
        throw "Unexpected staging directory $resolved."
    }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

function Test-Jdk([string]$homePath) {
    if (-not $homePath -or -not (Test-Path -LiteralPath (Join-Path $homePath 'bin/javac.exe') -PathType Leaf)) {
        return $false
    }
    $version = & (Join-Path $homePath 'bin/java.exe') -version 2>&1
    return $LASTEXITCODE -eq 0 -and ($version -join "`n") -match 'version "17[."]'
}

function Set-ProjectJava([bool]$install) {
    $managedJdk = Join-Path $state 'jdk-17'
    if (Test-Jdk $env:JAVA_HOME) { return }
    if (-not (Test-Jdk $managedJdk) -and $install) {
        $url = 'https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_x64_windows_hotspot_17.0.21.1_2.zip'
        $archive = Get-Archive 'jdk-17.zip' $url SHA256 'eafba0944f777abdc74d5aad16049c9b5a1275b6ce99e2939ba9f7f3e6f08c87'
        $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
        try {
            Invoke-Checked tar.exe @('-xf', $archive, '--strip-components', '1', '-C', $stage)
            if (-not (Test-Jdk $stage)) { throw 'Invalid JDK 17 archive.' }
            Move-Item -LiteralPath $stage -Destination $managedJdk
        } finally {
            if (Test-Path -LiteralPath $stage) { Remove-StagingDirectory $stage }
        }
    }
    if (-not (Test-Jdk $managedJdk)) { throw 'JDK 17 is missing. Run .\dev.ps1 setup.' }
    $env:JAVA_HOME = $managedJdk
}

function Test-HadoopFiles([string]$folder) {
    foreach ($file in @('bin/winutils.exe', 'bin/hadoop.dll', 'share/hadoop/common/hadoop-common-3.5.0.jar', 'share/hadoop/tools/lib/hadoop-streaming-3.5.0.jar')) {
        if (-not (Test-Path -LiteralPath (Join-Path $folder $file) -PathType Leaf)) { return $false }
    }
    return $true
}

function Install-Hadoop([string]$destination) {
    if (Test-Path -LiteralPath $destination) { throw "Incomplete Hadoop installation at $destination." }
    $release = Get-Archive "hadoop-$hadoopVersion.tar.gz" `
        "https://dlcdn.apache.org/hadoop/common/hadoop-$hadoopVersion/hadoop-$hadoopVersion.tar.gz" SHA512 `
        '04ab94496cc00c8b7a28d03f6308eff8d2a4e7f37a9da5e8e086e4d6fc990e7a94d661908f6a6136039536efb362614b8aecdef185b5fb8ed588f0b152c7aa16'
    $native = Get-Archive "hadoop-$hadoopVersion-win64.zip" `
        'https://github.com/zehelh/winutils/releases/download/hadoop-3.5.0/hadoop-3.5.0.zip' SHA256 `
        '8b1bbfd09568aa3a52449671486a131e06162433444f84f38c3ded221484a741'
    $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
    try {
        $distribution = (New-Item -ItemType Directory -Path (Join-Path $stage 'hadoop')).FullName
        $overlay = (New-Item -ItemType Directory -Path (Join-Path $stage 'native')).FullName
        $prefix = "hadoop-$hadoopVersion"
        Invoke-Checked tar.exe @('-xf', $release, '--strip-components', '1', '-C', $distribution,
            "$prefix/bin", "$prefix/libexec", "$prefix/etc", "$prefix/share/hadoop")
        Invoke-Checked tar.exe @('-xf', $native, '-C', $overlay)
        $winutils = @(Get-ChildItem -LiteralPath $overlay -Filter 'winutils.exe' -File -Recurse)
        if ($winutils.Count -ne 1) { throw 'Invalid Hadoop native archive.' }
        Get-ChildItem -LiteralPath $winutils[0].DirectoryName -File | Where-Object Extension -in '.dll', '.exe' | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $distribution 'bin')
        }
        if (-not (Test-HadoopFiles $distribution)) { throw 'Incomplete Hadoop distribution.' }
        Move-Item -LiteralPath $distribution -Destination $destination
    } finally {
        Remove-StagingDirectory $stage
    }
}

function Write-HadoopSite([string]$name, [System.Collections.IDictionary]$settings) {
    $path = Join-Path $env:HADOOP_CONF_DIR $name
    $writerSettings = [System.Xml.XmlWriterSettings]::new()
    $writerSettings.Indent = $true
    $writerSettings.Encoding = [System.Text.UTF8Encoding]::new($false)
    $writer = [System.Xml.XmlWriter]::Create("$path.new", $writerSettings)
    try {
        $writer.WriteStartElement('configuration')
        foreach ($entry in $settings.GetEnumerator()) {
            $writer.WriteStartElement('property')
            $writer.WriteElementString('name', $entry.Key)
            $writer.WriteElementString('value', $entry.Value)
            $writer.WriteEndElement()
        }
        $writer.WriteEndElement()
    } finally {
        $writer.Dispose()
    }
    [IO.File]::Move("$path.new", $path, $true)
}

function Write-ProjectHadoopConfig {
    $data = Join-Path $state 'data'
    Write-HadoopSite 'core-site.xml' ([ordered]@{
        'fs.defaultFS' = 'hdfs://127.0.0.1:19000'
        'hadoop.tmp.dir' = $data.Replace('\', '/')
    })
    Write-HadoopSite 'hdfs-site.xml' ([ordered]@{
        'dfs.replication' = '1'
        'dfs.namenode.name.dir' = ([uri](Join-Path $data 'dfs/name')).AbsoluteUri
        'dfs.datanode.data.dir' = ([uri](Join-Path $data 'dfs/data')).AbsoluteUri
        'dfs.namenode.http-address' = '127.0.0.1:19870'
        'dfs.datanode.hostname' = '127.0.0.1'
        'dfs.datanode.address' = '127.0.0.1:19866'
        'dfs.datanode.http.address' = '127.0.0.1:19864'
        'dfs.datanode.ipc.address' = '127.0.0.1:19867'
    })
    Write-HadoopSite 'yarn-site.xml' ([ordered]@{
        'yarn.resourcemanager.hostname' = '127.0.0.1'
        'yarn.nodemanager.hostname' = '127.0.0.1'
        'yarn.nodemanager.bind-host' = '127.0.0.1'
        'yarn.nodemanager.resource.memory-mb' = '4096'
        'yarn.nodemanager.aux-services' = 'mapreduce_shuffle'
        'yarn.nodemanager.env-whitelist' = 'JAVA_HOME,HADOOP_COMMON_HOME,HADOOP_HDFS_HOME,HADOOP_CONF_DIR,CLASSPATH_PREPEND_DISTCACHE,HADOOP_YARN_HOME,HADOOP_HOME,PATH,LANG,TZ,HADOOP_MAPRED_HOME,SystemRoot,ComSpec,TEMP,TMP'
    })
}

function Set-ProjectHadoop([bool]$install) {
    if ($managed) {
        $env:HADOOP_HOME = Join-Path $state "hadoop-$hadoopVersion"
        $env:HADOOP_CONF_DIR = Join-Path $env:HADOOP_HOME 'etc/hadoop'
        if ($install -and -not (Test-HadoopFiles $env:HADOOP_HOME)) { Install-Hadoop $env:HADOOP_HOME }
        if ($install) { Write-ProjectHadoopConfig }
    }
    if (-not $env:HADOOP_HOME -or -not (Test-HadoopFiles $env:HADOOP_HOME)) {
        throw 'Hadoop 3.5.0 for Windows is missing. Run .\dev.ps1 setup or set HADOOP_HOME.'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $env:HADOOP_CONF_DIR 'core-site.xml') -PathType Leaf)) {
        throw 'Hadoop configuration is missing. Run .\dev.ps1 setup.'
    }
    $env:HADOOP_LOG_DIR = $logs
    $env:YARN_LOG_DIR = $logs
    $env:HADOOP_COMMON_HOME = $env:HADOOP_HOME
    $env:HADOOP_HDFS_HOME = $env:HADOOP_HOME
    $env:HADOOP_YARN_HOME = $env:HADOOP_HOME
    $env:HADOOP_MAPRED_HOME = $env:HADOOP_HOME
    $classpath = @($env:HADOOP_CONF_DIR)
    foreach ($component in @('common', 'hdfs', 'yarn', 'mapreduce')) {
        $componentPath = Join-Path $env:HADOOP_HOME "share/hadoop/$component"
        $classpath += @($componentPath, (Join-Path $componentPath '*'), (Join-Path $componentPath 'lib/*'))
    }
    $env:BIGDATA_HADOOP_CLASSPATH = $classpath -join ';'
    $folders = @((Join-Path $env:HADOOP_HOME 'bin'), (Join-Path $env:JAVA_HOME 'bin')) + ($env:Path -split ';')
    $env:Path = ($folders | Select-Object -Unique) -join ';'
}

function Get-HadoopArguments([string]$main, [string[]]$arguments) {
    $bin = Join-Path $env:HADOOP_HOME 'bin'
    $classpath = $env:BIGDATA_HADOOP_CLASSPATH
    if ($main -in @($services.resourcemanager, $services.nodemanager)) {
        $timeline = Join-Path $env:HADOOP_HOME 'share/hadoop/yarn/timelineservice'
        $classpath = @((Join-Path $timeline 'lib/*'), $classpath, (Join-Path $timeline '*')) -join ';'
    }
    @('-Xmx512m', "-Dhadoop.home.dir=$env:HADOOP_HOME", "-Djava.library.path=$bin",
        "-Dhadoop.log.dir=$logs", "-Dyarn.log.dir=$logs", '-cp', $classpath, $main) + $arguments
}

function Invoke-Hadoop([string]$main, [string[]]$arguments, [int]$timeout = 0) {
    $java = Join-Path $env:JAVA_HOME 'bin/java.exe'
    $javaArguments = Get-HadoopArguments $main $arguments
    if (-not $timeout) {
        Invoke-Checked $java $javaArguments
        return
    }
    $start = [Diagnostics.ProcessStartInfo]::new($java)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $javaArguments) { $start.ArgumentList.Add($argument) }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $diagnostics = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($timeout * 1000)) {
            $process.Kill($true)
            throw "Hadoop $($arguments -join ' ') timed out."
        }
        if ($process.ExitCode -ne 0) {
            throw "Hadoop $($arguments -join ' ') exited with code $($process.ExitCode). $($diagnostics.Result.Trim())"
        }
        $output.Result -split '\r?\n'
    } finally {
        $process.Dispose()
    }
}

function Test-HadoopDaemon([string]$name) {
    $record = Join-Path $pidDir "$name.json"
    if (-not (Test-Path -LiteralPath $record -PathType Leaf)) { return $false }
    $saved = Get-Content -LiteralPath $record -Raw | ConvertFrom-Json
    $process = Get-Process -Id $saved.id -ErrorAction SilentlyContinue
    return ($process -and $process.ProcessName -eq 'java' -and
        $process.StartTime.ToUniversalTime().Ticks -eq [long]$saved.started)
}

function Test-SymbolicLinkPrivilege {
    return [bool](whoami.exe /priv | Select-String 'SeCreateSymbolicLinkPrivilege')
}

function Start-HadoopAsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'This administrator account lacks the Windows Create symbolic links user right required by YARN NodeManager.'
    }

    Write-Host 'YARN NodeManager needs the Windows Create symbolic links user right. Approve the Windows prompt to start Hadoop.'
    $arguments = @('-NoProfile', '-File', ('"' + $PSCommandPath + '"'), 'hadoop')
    $process = Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -Verb RunAs -ArgumentList $arguments `
        -WorkingDirectory $PSScriptRoot -PassThru
    try {
        $process.WaitForExit()
        if ($process.ExitCode -ne 0) { throw "Administrator Hadoop startup exited with code $($process.ExitCode). Check $logs." }
    } finally {
        $process.Dispose()
    }
    Write-Host 'HDFS and YARN are ready.'
}

function Start-HadoopDaemon([string]$name, [string]$main) {
    if (Test-HadoopDaemon $name) { return }
    if ($name -eq 'nodemanager' -and -not (Test-SymbolicLinkPrivilege)) {
        throw 'YARN NodeManager cannot start without the Windows Create symbolic links user right.'
    }
    $record = Join-Path $pidDir "$name.json"
    $arguments = (Get-HadoopArguments $main @()) | ForEach-Object { '"' + $_ + '"' }
    $process = Start-Process -FilePath (Join-Path $env:JAVA_HOME 'bin/java.exe') -ArgumentList $arguments `
        -WorkingDirectory (Split-Path -Parent $state) -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $logs "$name.log") -RedirectStandardError (Join-Path $logs "$name.err.log")
    $status = @{ id = $process.Id; started = [string]$process.StartTime.ToUniversalTime().Ticks }
    $status | ConvertTo-Json -Compress | Set-Content -LiteralPath "$record.new" -Encoding utf8
    [IO.File]::Move("$record.new", $record, $true)
}

function Get-ClusterStatus([bool]$hdfsOnly = $false) {
    $admin = 'org.apache.hadoop.hdfs.tools.DFSAdmin'
    $safeMode = Invoke-Hadoop $admin @('-safemode', 'get') 20 | Select-String 'Safe mode is OFF'
    $dataNodes = Invoke-Hadoop $admin @('-report', '-live') 20 | Select-String 'Live datanodes \([1-9][0-9]*\)'
    if (-not ($safeMode -and $dataNodes)) { throw 'HDFS is not ready. It needs safe mode OFF and a live DataNode.' }
    if (-not $hdfsOnly) {
        $nodes = Invoke-Hadoop 'org.apache.hadoop.yarn.client.cli.NodeCLI' @('-list', '-states', 'RUNNING') 20 |
            Select-String 'Total Nodes:\s*[1-9][0-9]*'
        if (-not $nodes) { throw 'YARN is not ready.' }
    }
    $safeMode.Line
    $dataNodes.Line
    if (-not $hdfsOnly) { $nodes.Line }
}

function Start-ProjectCluster([bool]$hdfsOnly) {
    if ($managed) {
        New-Item -ItemType Directory -Path $logs, $pidDir -Force | Out-Null
        $metadata = Join-Path $state 'data/dfs/name/current/VERSION'
        if (-not (Test-Path -LiteralPath $metadata)) {
            if (Test-Path -LiteralPath (Join-Path $state 'data/dfs/data/current')) {
                throw 'DataNode blocks exist without NameNode metadata. Restore the metadata before starting HDFS.'
            }
            $formatLog = Join-Path $logs 'namenode-format.log'
            try { Invoke-Hadoop $services.namenode @('-format', '-nonInteractive') *> $formatLog }
            catch { throw "NameNode initialization failed. See $formatLog." }
        }
        Start-HadoopDaemon 'namenode' $services.namenode
        Start-HadoopDaemon 'datanode' $services.datanode
        if (-not $hdfsOnly) {
            Start-HadoopDaemon 'resourcemanager' $services.resourcemanager
            Start-HadoopDaemon 'nodemanager' $services.nodemanager
        }
    }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        try { Get-ClusterStatus $hdfsOnly; return } catch { $failure = $_ }
        Start-Sleep -Seconds 3
    } while ($managed -and $timer.Elapsed.TotalSeconds -lt 120)
    throw "Cluster unavailable. $failure Check $logs."
}

function Find-Python312 {
    $launcher = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($launcher) {
        $path = & $launcher.Source -3.12 -c 'import sys; print(sys.executable)' 2>$null
        if ($LASTEXITCODE -eq 0) { return $path }
    }
    $uv = Get-Command uv.exe -ErrorAction SilentlyContinue
    if ($uv) {
        $path = & $uv.Source --no-cache python find --no-project --no-python-downloads 3.12 2>$null
        if ($LASTEXITCODE -eq 0) { return $path }
    }
    throw 'Install Python 3.12 x64 with the Python launcher or uv, then run .\dev.ps1 python.'
}

function Test-ProjectPackages {
    & $python -c 'from importlib.metadata import version; import sys; sys.exit(any(version(p.split("[")[0]) != v for p, v in (item.split("==") for item in sys.argv[1:])))' @packages 2>$null
    return $LASTEXITCODE -eq 0
}

function Register-ProjectScripts {
    $previous = $env:BIGDATA_SCRIPTS_DIR
    try {
        $env:BIGDATA_SCRIPTS_DIR = $scripts
        Invoke-Checked $python @('-c', @'
import os, sysconfig
from pathlib import Path
site = Path(sysconfig.get_path("purelib"))
site.joinpath("bigdata_fac.pth").write_text(os.environ["BIGDATA_SCRIPTS_DIR"] + "\n", encoding="ascii")
site.joinpath("pipeline.py").write_text(
    "import importlib.util, sys\n"
    "from pathlib import Path\n"
    "_source = Path(__file__).resolve().parents[3] / \"scripts\" / \"pipeline.py\"\n"
    "if not _source.is_file():\n"
    "    raise ModuleNotFoundError(f\"No module named 'pipeline' ({_source})\")\n"
    "_spec = importlib.util.spec_from_file_location(__name__, _source)\n"
    "if _spec is None or _spec.loader is None:\n"
    "    raise ModuleNotFoundError(f\"No module named 'pipeline' ({_source})\")\n"
    "_module = importlib.util.module_from_spec(_spec)\n"
    "sys.modules[__name__] = _module\n"
    "_spec.loader.exec_module(_module)\n",
    encoding="ascii",
)
'@)
    } finally {
        if ($null -eq $previous) { Remove-Item Env:BIGDATA_SCRIPTS_DIR } else { $env:BIGDATA_SCRIPTS_DIR = $previous }
    }
}

function Check-ProjectPython {
    if (-not (Test-Path -LiteralPath $python -PathType Leaf)) { throw 'Run .\dev.ps1 python first.' }
    Invoke-Checked $python @('-c', 'from pipeline import require_project_kernel; require_project_kernel()')
    Invoke-Checked $python @('--version')
}

function Install-ProjectPython {
    if (-not (Test-Path -LiteralPath $python -PathType Leaf)) {
        Invoke-Checked (Find-Python312) @('-m', 'venv', $venv)
    }
    Register-ProjectScripts
    Check-ProjectPython
    if (-not (Test-ProjectPackages)) {
        Invoke-Checked $python (@('-m', 'pip', '--disable-pip-version-check', 'install') + $packages)
    }
    Invoke-Checked $python @('-m', 'pip', 'check')
    $kernel = @('-m', 'ipykernel', 'install', '--sys-prefix', '--name', 'bigdata-fac', '--display-name', 'Python 3.12 (bigdata_fac)')
    foreach ($name in @('PYTHONPATH', 'PYTHONUTF8', 'IPYTHONDIR', 'JAVA_HOME', 'HADOOP_HOME', 'HADOOP_CONF_DIR', 'HADOOP_COMMON_HOME',
            'HADOOP_HDFS_HOME', 'HADOOP_YARN_HOME', 'HADOOP_MAPRED_HOME', 'BIGDATA_HADOOP_CLASSPATH', 'PATH')) {
        $value = [Environment]::GetEnvironmentVariable($name)
        if ($value) { $kernel += @('--env', $name, $value) }
    }
    Invoke-Checked $python $kernel
}

Push-Location -LiteralPath $PSScriptRoot
try {
    $env:PYTHONPATH = $scripts
    $env:PYTHONUTF8 = '1'
    $env:IPYTHONDIR = Join-Path $state 'ipython'
    if ($Action -eq 'doctor') {
        Set-ProjectJava $false
        Set-ProjectHadoop $false
        Check-ProjectPython
        if (-not (Test-ProjectPackages)) { throw 'Unexpected package versions. Run .\dev.ps1 setup.' }
        Invoke-Checked $python @('-m', 'pip', 'check')
        Invoke-Checked (Join-Path $env:JAVA_HOME 'bin/java.exe') @('-version')
        $version = Invoke-Hadoop 'org.apache.hadoop.util.VersionInfo' @() | Select-Object -First 1
        if ($version -ne "Hadoop $hadoopVersion") { throw "Expected Hadoop $hadoopVersion. Found $version." }
        $version
        $config = 'org.apache.hadoop.hdfs.tools.GetConf'
        $uri = Invoke-Hadoop $config @('-confKey', 'fs.defaultFS')
        $replicas = Invoke-Hadoop $config @('-confKey', 'dfs.replication')
        if ($uri -notlike 'hdfs://*' -or $replicas -ne '1') { throw 'Expected HDFS with one replica.' }
        Write-Host "HDFS $uri, replication $replicas"
        Get-ClusterStatus
        Invoke-Checked $python @('-c', 'from pipeline import hdfs_root; print(f"Project input root {hdfs_root()}")')
        return
    }

    if ($managed -and $Action -in @('hadoop', 'setup', 'run') -and
        -not (Test-HadoopDaemon 'nodemanager') -and -not (Test-SymbolicLinkPrivilege)) {
        Start-HadoopAsAdministrator
        if ($Action -eq 'hadoop') { return }
    }

    New-Item -ItemType Directory -Path $state -Force | Out-Null
    if ((Get-Item -LiteralPath $state).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw '.dev must be a directory inside the checkout.'
    }
    $lock = [IO.File]::Open((Join-Path $state 'setup.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        if ($Action -ne 'python') {
            Set-ProjectJava $true
            Set-ProjectHadoop $true
        } elseif ($env:HADOOP_CONF_DIR -or (Test-Path -LiteralPath (Join-Path $state "hadoop-$hadoopVersion/etc/hadoop/core-site.xml"))) {
            Set-ProjectJava $false
            Set-ProjectHadoop $false
        }
        if ($Action -notin @('hdfs', 'hadoop')) { Install-ProjectPython }
        if ($Action -ne 'python') { Start-ProjectCluster ($Action -eq 'hdfs') }
    } finally {
        $lock.Dispose()
    }

    if ($Action -eq 'run') {
        $runId = [DateTime]::UtcNow.ToString("yyyyMMdd'T'HHmmss") + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        $resultPath = (New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot "results/$runId") -Force).FullName
        $oldResults = $env:BIGDATA_RESULTS_DIR
        try {
            $env:BIGDATA_RESULTS_DIR = $resultPath
            & $python -u -m pipeline notebooks 2>&1 | Tee-Object -FilePath (Join-Path $resultPath 'terminal.log')
            if ($LASTEXITCODE -ne 0) { throw "Notebook run failed. See $resultPath." }
        } finally {
            $env:BIGDATA_RESULTS_DIR = $oldResults
        }
    }
} finally {
    Pop-Location
}
