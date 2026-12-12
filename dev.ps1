param([string]$Action = 'setup')

$ErrorActionPreference = 'Stop'

if ($Action -in @('help', '-h', '--help', '-?')) {
    Write-Host 'Usage: .\dev.ps1 [hdfs | hadoop | python | setup | doctor | run]'
    return
}
if ($Action -notin @('hdfs', 'hadoop', 'python', 'setup', 'doctor', 'run')) {
    throw "Unknown command '$Action'. Run .\dev.ps1 --help."
}
if ($env:OS -ne 'Windows_NT' -or
    ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -and $env:PROCESSOR_ARCHITEW6432 -ne 'AMD64')) {
    throw 'This project launcher requires Windows x64.'
}
$state = Join-Path $PSScriptRoot '.dev'
if ((Test-Path -LiteralPath $state) -and
    ((Get-Item -LiteralPath $state -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw '.dev must be a directory inside the checkout.'
}
$PSNativeCommandUseErrorActionPreference = $false

function Invoke-Checked([string]$program, [string[]]$arguments) {
    & $program @arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$(Split-Path -Leaf $program) $($arguments -join ' ') exited with code $LASTEXITCODE."
    }
}

function Get-Archive([string]$fileName, [string]$url, [string]$algorithm, [string]$digest, [switch]$resume) {
    $folder = (New-Item -ItemType Directory -Path (Join-Path $state 'downloads') -Force).FullName
    $archive = Join-Path $folder $fileName
    if (Test-Path -LiteralPath $archive) {
        if ((Get-FileHash -LiteralPath $archive -Algorithm $algorithm).Hash -eq $digest) { return $archive }
        throw "Checksum mismatch for $archive. Remove that download before retrying."
    }
    $partial = "$archive.partial"
    Write-Host "Downloading $fileName"
    $transfer = @('--fail', '--location', '--silent', '--show-error', '--connect-timeout', '20', '--output', $partial)
    if ($resume) {
        for ($attempt = 1; $attempt -le 16; $attempt++) {
            $before = (Get-Item -LiteralPath $partial -ErrorAction SilentlyContinue).Length
            & curl.exe @transfer --max-time 120 --continue-at - $url
            if ($LASTEXITCODE -eq 0) { break }
            $after = (Get-Item -LiteralPath $partial -ErrorAction SilentlyContinue).Length
            if ($attempt -eq 16 -or $after -le $before) {
                if ($after -and (Get-FileHash -LiteralPath $partial -Algorithm $algorithm).Hash -eq $digest) { break }
                throw "Could not finish downloading $fileName. Run setup again to resume."
            }
            Write-Host "Resuming $fileName from $after bytes."
        }
    } else {
        Invoke-Checked curl.exe ($transfer + @('--max-time', '600', '--retry', '2', $url))
    }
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

function Install-PortableTool([string]$folder, [string]$archiveName, [string]$url, [string]$digest,
                              [string]$exe, [int]$strip = 0) {
    $executable = Join-Path $folder $exe
    if (Test-Path -LiteralPath $executable -PathType Leaf) { return $executable }
    if (Test-Path -LiteralPath $folder) { throw "Incomplete installation at $folder." }
    $archive = Get-Archive $archiveName $url SHA256 $digest
    $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
    try {
        $arguments = @('-xf', $archive, '-C', $stage)
        if ($strip) { $arguments += @('--strip-components', [string]$strip) }
        Invoke-Checked tar.exe $arguments
        if (-not (Test-Path -LiteralPath (Join-Path $stage $exe) -PathType Leaf)) {
            throw "$archiveName does not contain $exe."
        }
        Move-Item -LiteralPath $stage -Destination $folder
    } finally {
        if (Test-Path -LiteralPath $stage) { Remove-StagingDirectory $stage }
    }
    return $executable
}

if ($PSVersionTable.PSVersion -lt [version]'7.2') {
    $portablePowerShell = Join-Path $state 'powershell-7.6.10'
    $candidates = @(
        (Join-Path $portablePowerShell 'pwsh.exe')
        (Get-Command pwsh.exe -CommandType Application -All -ErrorAction SilentlyContinue).Source
        (Join-Path $env:ProgramFiles 'PowerShell/7/pwsh.exe')
        (Join-Path $env:USERPROFILE '.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe')
    )
    foreach ($pwshPath in ($candidates | Select-Object -Unique)) {
        if (-not $pwshPath -or -not (Test-Path -LiteralPath $pwshPath -PathType Leaf)) { continue }
        $version = & $pwshPath -NoProfile -NonInteractive -Command '$PSVersionTable.PSVersion.ToString()' 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $version -or [version]$version -lt [version]'7.2') { continue }
        Write-Host "Continuing in PowerShell $version."
        & $pwshPath -NoProfile -ExecutionPolicy RemoteSigned -File $PSCommandPath $Action
        exit $LASTEXITCODE
    }
    New-Item -ItemType Directory -Path $state -Force | Out-Null
    $bootstrap = [IO.File]::Open((Join-Path $state 'powershell.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $pwshPath = Install-PortableTool $portablePowerShell 'powershell-7.6.10-win-x64.zip' `
            'https://github.com/PowerShell/PowerShell/releases/download/v7.6.10/PowerShell-7.6.10-win-x64.zip' `
            '7d871531806eb1646264e4bbabd9f0c30c23355591bc756bb9909448c29ae166' 'pwsh.exe'
    } finally {
        $bootstrap.Dispose()
    }
    Write-Host 'Continuing in the project PowerShell 7.'
    & $pwshPath -NoProfile -ExecutionPolicy RemoteSigned -File $PSCommandPath $Action
    exit $LASTEXITCODE
}

$venv = Join-Path $PSScriptRoot '.venv'
$python = Join-Path $venv 'Scripts/python.exe'
$scripts = Join-Path $PSScriptRoot 'scripts'
$hadoopVersion = '3.5.0'
$pysparkVersion = '4.3.0'
$managed = -not $env:HADOOP_CONF_DIR -or $env:HADOOP_CONF_DIR -eq (Join-Path $state "hadoop-$hadoopVersion/etc/hadoop")
$packages = @(
    "pyspark[ml]==$pysparkVersion", 'pandas==2.3.3', 'plotly==6.6.0', 'seaborn==0.13.2',
    'matplotlib==3.10.8', 'nbclient==0.11.0', 'ipykernel==7.4.0', 'pyarrow==23.0.1',
    'scikit-learn==1.10.0', 'xgboost==3.4.1', 'lightgbm==4.7.0'
)
$services = [ordered]@{
    namenode = 'org.apache.hadoop.hdfs.server.namenode.NameNode'
    datanode = 'org.apache.hadoop.hdfs.server.datanode.DataNode'
    resourcemanager = 'org.apache.hadoop.yarn.server.resourcemanager.ResourceManager'
    nodemanager = 'org.apache.hadoop.yarn.server.nodemanager.NodeManager'
}
$logs = Join-Path $state 'logs'
$pidDir = Join-Path $state 'pids'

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
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', ('"' + $PSCommandPath + '"'), 'hadoop')
    $process = Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -Verb RunAs -ArgumentList $arguments `
        -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru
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
    return (Install-PortableTool (Join-Path $state 'python-3.12.15') 'python-3.12.15-win-x64.tar.gz' `
        'https://github.com/astral-sh/python-build-standalone/releases/download/20261013/cpython-3.12.15%2B20261013-x86_64-pc-windows-msvc-install_only_stripped.tar.gz' `
        '7a2aef48e5ee569e310b29b32681debbc5d888e92790d85331a47736c6b06aad' 'python.exe' 1)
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
scripts = ascii(os.environ["BIGDATA_SCRIPTS_DIR"])
site.joinpath("bigdata_fac.pth").write_text(f"import sys; sys.path.append({scripts})\n", encoding="ascii")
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
        $requirements = $packages.Clone()
        & $python -c 'from importlib.metadata import version; import sys; sys.exit(version("pyspark") != sys.argv[1])' $pysparkVersion 2>$null
        if ($LASTEXITCODE -ne 0) {
            $sparkArchive = Get-Archive "pyspark-$pysparkVersion.tar.gz" `
                'https://files.pythonhosted.org/packages/46/b2/4e28aaffe28db4745ac5df3ee9115719c1b5da5cce4106bee99c82d1eb2c/pyspark-4.3.0.tar.gz' SHA256 `
                'e8c517948eff7088a7aa07449aa8eafa4a15a8d50319de2525a6fd26622476c6' -resume
            $requirements[0] = "pyspark[ml] @ $(([uri]$sparkArchive).AbsoluteUri)"
        }
        Invoke-Checked $python (@('-m', 'pip', '--disable-pip-version-check', 'install') + $requirements)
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

function Install-ProjectData {
    $data = (New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot 'data') -Force).FullName
    $snapshot = 'https://huggingface.co/datasets/rwcitek/bts/resolve/dbf1bb7767a240dd8b8306200abea09abe1d3b46'
    $inputs = @(
        @{
            Name = '4cf1d186-3fdc-44fd-8021-ea877f7ef27c'
            Archive = '04a0bc38ed8c079ea71b815f991e22047798365bf1e5a49bb1d50cfa81ee0886'
            Csv = 'c15f7a34d472cac9aa0b8f3cba4f3d27f63e0d4c84c265f8fdfd676fad3e2609'
        }
        @{
            Name = '3606b560-643b-4ab1-9e38-c4e07e2d1a0a'
            Archive = '25fa0f892507093fcc239106a832a315c0725f23b6464e6ac5d06d5166dfe210'
            Csv = '5775ed2911209e67fe663d813c58edd4f03b769161a914ef579691223524df72'
        }
        @{
            Name = '31c6c55f-01bb-4ee1-a86d-9b9986049a90'
            Archive = '715efceab6de3560434756bf398e95faedd44628ff3b2bdca33bfdae20d30d0b'
            Csv = '2e0336e0fdfa54c873c8d05223a9ff517e06d6d8ec626864182992434034df95'
        }
        @{
            Name = '1528ef3c-060c-4aa4-ac4b-19920a261b0b'
            Archive = 'c9092d538ef99f24f5fc22a8736a70dfef7f321233be7db35b4910ca45930e1a'
            Csv = '34b5a23739a4961a127f50bf388f1bc753c31f4bcf2974ffb46f32809d88a37b'
        }
    )
    for ($month = 1; $month -le $inputs.Count; $month++) {
        $monthInput = $inputs[$month - 1]
        $csvName = "On_Time_Reporting_Carrier_On_Time_Performance_(1987_present)_2024_${month}.csv"
        $destination = Join-Path $data $csvName
        if (Test-Path -LiteralPath $destination -PathType Leaf) { continue }
        $archiveName = 'bts-2024-{0:00}.parquet' -f $month
        $archive = Get-Archive $archiveName "$snapshot/BTS/Year=2024/Month=$month/$($monthInput.Name).parquet" SHA256 $monthInput.Archive
        $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
        try {
            $stagedCsv = Join-Path $stage $csvName
            Write-Host "Preparing $csvName"
            Invoke-Checked $python @('-c', @'
from pathlib import Path
import sys

from pyarrow.parquet import ParquetFile
from pipeline import HEADER

source, output, month = sys.argv[1:]
with Path(output).open("w", encoding="utf-8", newline="") as target:
    for index, batch in enumerate(ParquetFile(source).iter_batches(batch_size=65536)):
        rows = batch.to_pandas(integer_object_nulls=True).rename(columns={"column109": ""})
        rows.insert(0, "Year", 2024)
        rows.insert(2, "Month", int(month))
        rows.loc[:, HEADER].to_csv(target, index=False, header=index == 0, lineterminator="\n")
'@, $archive, $stagedCsv, [string]$month)
            if ((Get-FileHash -LiteralPath $stagedCsv -Algorithm SHA256).Hash -ne $monthInput.Csv) {
                throw "The prepared CSV differs from the verified snapshot: $csvName."
            }
            [IO.File]::Move($stagedCsv, $destination)
        } finally {
            Remove-StagingDirectory $stage
        }
    }

    $lookup = Join-Path $data 'L_AIrport_ID.csv'
    if (-not (Test-Path -LiteralPath $lookup -PathType Leaf)) {
        $url = 'https://raw.githubusercontent.com/mhammadhasan123s/bts-flight-delay-analysis/079839eb26a6737c55bbc38119c12f11c1d7e5ca/data/lookup/L_AIRPORT_ID.csv'
        $archive = Get-Archive 'BTS-L_Airport_ID.csv' $url SHA256 'd97ddaba4373992933eed9b6b8b0def077095d91629f1fd0cf85f546d45ed443'
        $stage = (New-Item -ItemType Directory -Path (Join-Path $state "install-$([guid]::NewGuid())")).FullName
        try {
            $utf8Lookup = Join-Path $stage 'L_AIrport_ID.csv'
            [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance)
            $content = [IO.File]::ReadAllText($archive, [Text.Encoding]::GetEncoding(1252))
            [IO.File]::WriteAllText($utf8Lookup, $content.Replace("`r`n", "`n"), [Text.UTF8Encoding]::new($false))
            if ((Get-FileHash -LiteralPath $utf8Lookup -Algorithm SHA256).Hash -ne
                'f9d54965c76b7dd07baa46a58f90d0fc618eab6f72a0d03fe9216e3b83859885') {
                throw 'The prepared airport lookup differs from the verified snapshot.'
            }
            [IO.File]::Move($utf8Lookup, $lookup)
        } finally {
            Remove-StagingDirectory $stage
        }
    }
    Write-Host 'Local BTS inputs are ready.'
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
        if ($Action -in @('setup', 'run')) { Install-ProjectData }
        if ($Action -ne 'python') { Start-ProjectCluster ($Action -eq 'hdfs') }
    } finally {
        $lock.Dispose()
    }

    if ($Action -eq 'setup') {
        Write-Host 'Setup complete. Open notebook 1 and select the Python 3.12 (bigdata_fac) kernel.'
    } elseif ($Action -eq 'run') {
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
